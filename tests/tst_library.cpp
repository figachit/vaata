#include <QDataStream>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QImage>
#include <QSignalSpy>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>
#include <QUrl>
#include <array>
#include <functional>
#include <memory>

#include "FakeTmdb.h"
#include "core/AppSettings.h"
#include "core/Database.h"
#include "core/FileHash.h"
#include "core/Library.h"
#include "core/LibraryInternal.h"
#include "core/MatchScore.h"

// Watch state follows files that move, and stays while a drive is away.
namespace {
void write(const QString &root, const QString &rel, char fill)
{
    const QString path = QDir(root).filePath(rel);
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    QVERIFY(f.open(QIODevice::WriteOnly));
    f.write(QByteArray(300 * 1024, fill));
}

void move(const QString &root, const QString &from, const QString &to)
{
    const QString dst = QDir(root).filePath(to);
    QDir().mkpath(QFileInfo(dst).absolutePath());
    QVERIFY(QDir().rename(QDir(root).filePath(from), dst));
}

// The row names its TMDB picture, as a match does. Through the library's own connection: a second Database object
// would close it when it goes out of scope.
void namePoster(int id, const QString &path)
{
    QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
    q.prepare(QStringLiteral("UPDATE items SET poster_path=? WHERE id=?"));
    q.addBindValue(path);
    q.addBindValue(id);
    QVERIFY(q.exec());
}

void scan(Library &lib)
{
    QSignalSpy spy(&lib, &Library::scanningChanged);
    lib.rescan();
    QVERIFY(spy.wait(10000));
    if (lib.scanning())
        QVERIFY(spy.wait(10000));
}

void writeText(const QString &root, const QString &rel, const QByteArray &text)
{
    const QString path = QDir(root).filePath(rel);
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    QVERIFY(f.open(QIODevice::WriteOnly));
    f.write(text);
}

QVariantMap card(Library &lib, const QString &title)
{
    for (const QVariant &v : lib.browse("all", "title"))
        if (v.toMap().value("title").toString() == title)
            return v.toMap();
    return {};
}

// A "film" of so many minutes: silence at 8 samples a second (FFmpeg looks at the content, not the name).
void writeFilm(const QString &root, const QString &rel, int minutes)
{
    const quint32 rate = 8, bytes = rate * 60 * quint32(minutes);
    auto le = [](quint32 v, int size) {
        QByteArray b;
        for (int i = 0; i < size; ++i)
            b.append(char(v >> (8 * i)));
        return b;
    };
    writeText(root, rel,
              "RIFF" + le(36 + bytes, 4) + "WAVEfmt " + le(16, 4) + le(1, 2) + le(1, 2) + le(rate, 4) + le(rate, 4) + le(1, 2)
                  + le(8, 2) + "data" + le(bytes, 4) + QByteArray(bytes, char(0x80)));
}

using Films = QList<std::array<int, 3>>;

// A folder of films, the TMDB above and a library over both, opened anew by each scan (the database is one shared connection).
class LengthCase {
public:
    FakeTmdb tmdb;
    AppSettings settings;
    QTemporaryDir data, media;

    LengthCase()
    {
        settings.setRoots({});
        settings.setExcludedPaths({});
        settings.setTmdbKey(QStringLiteral("0123456789abcdef0123456789abcdef"));
        settings.addRoot(media.path(), "auto");
    }
    ~LengthCase() { settings.setTmdbKey({}); }
    // Search results in TMDB's order, all called `name`: {id, year, minutes}.
    void films(const QByteArray &name, const Films &list)
    {
        QByteArray results;
        for (const auto &[id, year, minutes] : list) {
            const QByteArray n = QByteArray::number(id), date = QByteArray::number(year) + "-01-01";
            const QByteArray film = R"({"id":)" + n + R"(,"title":")" + name + R"(","release_date":")" + date + R"(","runtime":)"
                + QByteArray::number(minutes) + "}";
            results += (results.isEmpty() ? "" : ",") + film;
            tmdb.found.insert("/3/movie/" + n, film);
        }
        tmdb.found.insert("/3/search/movie", R"({"results":[)" + results + "]}");
    }
    QVariant sql(const QString &query)
    {
        Database db;
        if (!db.open(data.path() + "/data/library.sqlite"))
            return {};
        if (query.startsWith(QLatin1String("SELECT")))
            return db.scalar(query);
        db.write(query);
        return {};
    }
    // Scans, waits for the lookups, and gives the first card. `then` runs before the library closes; with `heldPath`, while
    // TMDB's answer for that path is held back.
    QVariantMap run(const std::function<void(Library &)> &then = {}, const QByteArray &heldPath = {})
    {
        tmdb.hold = heldPath;
        qputenv("VAATA_TMDB_BASE", tmdb.base());
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        qunsetenv("VAATA_TMDB_BASE");
        [&]() { QTRY_COMPARE_WITH_TIMEOUT(lib.tmdbKeyStatus(), QStringLiteral("valid"), 5000); }();
        scan(lib);
        if (heldPath.isEmpty())
            settle(lib);
        else
            [&]() { QTRY_COMPARE_WITH_TIMEOUT(tmdb.asks(QString::fromUtf8(heldPath)), 1, 5000); }();
        if (then)
            then(lib);
        tmdb.hold.clear();
        tmdb.release();
        settle(lib);
        return lib.browse("all", "title").value(0).toMap();
    }

private:
    // Quiet for a while: no status line, and nothing new asked of TMDB.
    void settle(Library &lib)
    {
        for (qsizetype before = -1, quiet = 0; quiet < 4;) {
            QTest::qWait(60);
            quiet = before == tmdb.asked.size() && lib.status().isEmpty() ? quiet + 1 : 0;
            before = tmdb.asked.size();
        }
    }
};
} // namespace

class TstLibrary : public QObject {
    Q_OBJECT
    QTemporaryDir m_images; // the fake TMDB image server's files

private slots:
    void initTestCase()
    {
        QStandardPaths::setTestModeEnabled(true);
        // TMDB images come from a folder here (the network manager reads file:// URLs), before anything builds an image URL.
        QVERIFY(m_images.isValid());
        writeText(m_images.path(), "w342/p.jpg", "POSTER");
        qputenv("VAATA_TMDB_IMAGE_BASE", QUrl::fromLocalFile(m_images.path()).toString().toUtf8());
    }

    void artUrlNamesTheRowAndThePicture()
    {
        QCOMPARE(Library::artUrl("items", 12, "poster", "/abc.jpg", "w342"),
                 QStringLiteral("image://art/items/12/poster/w342/abc.jpg"));
        QVERIFY(Library::artUrl("items", 12, "poster", "", "w342").isEmpty());
    }

    // A picture is downloaded only when asked, and its file goes in the row quietly: no list rebuilds for it.
    void fetchArtWritesColumnQuietly()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int id = card(lib, "Heat").value("id").toInt();
        QVERIFY(id > 0);
        QTest::qWait(600); // the scan's own refresh
        namePoster(id, "/p.jpg");
        const int revision = lib.revision();
        QString got;
        bool called = false;
        lib.fetchArt(QStringLiteral("items/%1/poster/w342/p.jpg").arg(id), true, [&](const QString &p) {
            got = p;
            called = true;
        });
        QTRY_VERIFY(called);
        QVERIFY2(got.endsWith(QLatin1String("w342_p.jpg")), qPrintable(got));
        Database db;
        QVERIFY(db.open(data.path() + "/data/library.sqlite"));
        QCOMPARE(db.scalar("SELECT poster FROM items WHERE id=?", {id}).toString(), got);
        QTest::qWait(500); // past the refresh delay
        QCOMPARE(lib.revision(), revision);

        // Missing on the server: an empty answer, nothing written.
        called = false;
        lib.fetchArt(QStringLiteral("items/%1/fanart/w1280/none.jpg").arg(id), true, [&](const QString &p) {
            got = p;
            called = true;
        });
        QTRY_VERIFY(called);
        QVERIFY(got.isEmpty());
        QVERIFY(db.scalar("SELECT fanart FROM items WHERE id=?", {id}).toString().isEmpty());
    }

    // A picture already on disk at another size than the row names (from before a dock, or another Covers per row).
    void fetchArtFollowsTheFileOnDisk()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        int id = 0;
        QString onDisk;
        const auto fetch = [&](Library &lib, const QString &size) {
            QString got;
            bool called = false;
            lib.fetchArt(QStringLiteral("items/%1/poster/%2/p.jpg").arg(id).arg(size), true, [&](const QString &p) {
                got = p;
                called = true;
            });
            [&]() { QTRY_VERIFY(called); }();
            return got;
        };
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
            id = card(lib, "Heat").value("id").toInt();
            namePoster(id, "/p.jpg");
            onDisk = fetch(lib, "w342");
        }
        const auto setPoster = [&](const QString &file) {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET poster=? WHERE id=?", {file, id});
        };
        const auto poster = [&]() {
            Database db;
            return db.open(data.path() + "/data/library.sqlite")
                ? db.scalar("SELECT poster FROM items WHERE id=?", {id}).toString()
                : QString();
        };
        // The row follows the file, so the cache cleanup keeps it.
        setPoster("/elsewhere.jpg");
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            QCOMPARE(fetch(lib, "w342"), onDisk);
        }
        QCOMPARE(poster(), onDisk);
        // A size that can't be had (no network after docking to a TV): the one on disk stands in, not nothing.
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            QCOMPARE(fetch(lib, "w500"), onDisk);
        }
        QCOMPARE(poster(), onDisk);
    }

    // A download that lands after the user chose "None" (the row names no picture now) must not put the file back.
    void fetchArtLeavesAClearedRowAlone()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int id = card(lib, "Heat").value("id").toInt();
        bool called = false;
        lib.fetchArt(QStringLiteral("items/%1/poster/w342/p.jpg").arg(id), true, [&](const QString &) { called = true; });
        QTRY_VERIFY(called);
        Database db;
        QVERIFY(db.open(data.path() + "/data/library.sqlite"));
        QVERIFY(db.scalar("SELECT poster FROM items WHERE id=?", {id}).toString().isEmpty());
    }

    // TMDB pictures are named by image://art URLs, fetched only when shown; files of the user's own (beside the video, picked
    // by hand) stay file URLs.
    void cardsUseArtUrls()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        write(media.path(), "Alien (1979)/Alien.1979.mkv", 'b');
        write(media.path(), "Fargo (1996)/Fargo.1996.mkv", 'c');
        settings.addRoot(media.path(), "auto");
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
        }
        const QString cached = data.path() + "/cache/images/w342_old.jpg";
        QVERIFY(QImage(8, 8, QImage::Format_RGB32).save(media.path() + "/Alien (1979)/poster.jpg"));
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            // Not downloaded yet.
            db.write("UPDATE items SET meta_state=1, poster=NULL, poster_path='/p.jpg', fanart=NULL, fanart_path='/f.jpg', "
                     "logo=NULL, logo_path='/l.png' WHERE guess_title='Heat'");
            // A poster.jpg beside the video wins over TMDB's.
            db.write("UPDATE items SET meta_state=1, poster=?, poster_path='/p2.jpg' WHERE guess_title='Alien'",
                     {media.path() + "/Alien (1979)/poster.jpg"});
            // Downloaded before: still named by its TMDB path, so the URL doesn't change when it arrives or is cleaned.
            db.write("UPDATE items SET meta_state=1, poster=?, poster_path='/p3.jpg' WHERE guess_title='Fargo'", {cached});
        }
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        const QVariantMap heat = card(lib, "Heat");
        const QString id = heat.value("id").toString();
        QCOMPARE(heat.value("poster").toString(), "image://art/items/" + id + "/poster/w342/p.jpg");
        QVERIFY2(heat.value("fanart").toString().startsWith("image://art/items/" + id + "/fanart/w"),
                 qPrintable(heat.value("fanart").toString()));
        QCOMPARE(heat.value("logo").toString(), "image://art/items/" + id + "/logo/w500/l.png");
        // A local picture's address carries its file's time, so a file replaced under the same name is a new address.
        const QString alienPoster = card(lib, "Alien").value("poster").toString();
        QVERIFY2(alienPoster.startsWith(QLatin1String("file://")) && alienPoster.contains(QLatin1String("?v=")),
                 qPrintable(alienPoster));
        const QVariantMap fargo = card(lib, "Fargo");
        QCOMPARE(fargo.value("poster").toString(), "image://art/items/" + fargo.value("id").toString() + "/poster/w342/p3.jpg");
        // The title page names the same pictures, so what Home decoded is reused.
        const QVariantMap details = lib.details("movie", heat.value("id").toInt());
        QCOMPARE(details.value("poster").toString(), heat.value("poster").toString());
        QCOMPARE(details.value("fanart").toString(), heat.value("fanart").toString());
    }

    // A frame of the video is taken only for a title the screen asks about, not for every title without a picture.
    void framesOnlyWhenAsked()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        write(media.path(), "Alien (1979)/Alien.1979.mkv", 'b');
        settings.addRoot(media.path(), "auto");
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET meta_state=1"); // looked up, no picture found
        }
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        const int heat = card(lib, "Heat").value("id").toInt();
        QVERIFY(heat > 0);
        QVERIFY(card(lib, "Alien").value("framePending").toBool());
        QSignalSpy taken(&lib, &Library::frameTaken);
        lib.requestFrame(heat);
        // Not a real video here: the attempt is recorded ("-"), which is enough to see it ran.
        QTRY_VERIFY(!card(lib, "Heat").value("framePending").toBool());
        QCOMPARE(taken.value(0), QVariantList({heat, QString()})); // the tile waiting for it stops waiting
        QTest::qWait(1500);
        QVERIFY(card(lib, "Alien").value("framePending").toBool());
    }

    // Episodes and a film's parts with no still take a frame when shown, as covers do: the tile says it can ask.
    void episodeAndPartTilesCanAskForAFrame()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        settings.setJoinParts(false);
        write(r, "Das.Boot.1981.CD1.avi", 'c');
        write(r, "Das.Boot.1981.CD2.avi", 'd');
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'e');
        write(r, "Lost/Season 2/Lost.S02E01.mkv", 'f');
        write(r, "Lost/Specials/Lost.S00E01.mkv", 'g');
        settings.addRoot(r, "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const QVariantMap ep = lib.details("show", card(lib, "Lost").value("id").toInt())
                                   .value("seasons")
                                   .toList()
                                   .value(0)
                                   .toMap()
                                   .value("episodes")
                                   .toList()
                                   .value(0)
                                   .toMap();
        QVERIFY(ep.value("framePending").toBool());
        QCOMPARE(ep.value("frameItem").toInt(), ep.value("id").toInt());
        // The show's own card (the grid's, built for all shows at once) stands in with its first episode, not a special.
        QCOMPARE(card(lib, "Lost").value("frameItem").toInt(), ep.value("id").toInt());
        QCOMPARE(ep.value("season").toInt(), 1);
        const QVariantMap part
            = lib.details("movie", card(lib, "Das Boot").value("id").toInt()).value("parts").toList().value(1).toMap();
        QVERIFY(part.value("framePending").toBool());
        QCOMPARE(part.value("frameItem").toInt(), part.value("id").toInt());
    }

    void fetchArtBadSpec()
    {
        QTemporaryDir data;
        AppSettings settings;
        settings.setRoots({});
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        for (const QString &spec : {QStringLiteral("items/x/poster/w342/p.jpg"), QStringLiteral("items/1/overview/w342/p.jpg"),
                                    QStringLiteral("users/1/poster/w342/p.jpg"), QStringLiteral("items/1/poster")}) {
            bool called = false;
            QString got = "unset";
            lib.fetchArt(spec, true, [&](const QString &p) {
                got = p;
                called = true;
            });
            QVERIFY2(called, qPrintable(spec)); // at once
            QVERIFY(got.isEmpty());
        }
    }

    void posterSizeStaysSharpForTheCoverWidth()
    {
        QCOMPARE(Library::posterSizeFor(180), QStringLiteral("w342"));
        QCOMPARE(Library::posterSizeFor(342), QStringLiteral("w342"));
        QCOMPARE(Library::posterSizeFor(343), QStringLiteral("w500"));
        QCOMPARE(Library::posterSizeFor(500), QStringLiteral("w500"));
        QCOMPARE(Library::posterSizeFor(640), QStringLiteral("w780"));
    }

    void mountParentIsWhereTheDriveReturns()
    {
        QTemporaryDir base;
        const QString b = base.path();
        QVERIFY(QDir().mkpath(b + "/deck/Other"));
        const QStringList bases{b};
        // A drive that is out: its mount point's parent.
        QCOMPARE(LibraryInternal::mountParent(b + "/deck/Card/Movies", bases), b + "/deck");
        QCOMPARE(LibraryInternal::mountParent(b + "/deck/Card", bases), b + "/deck");
        // Not even the user's folder: the base.
        QCOMPARE(LibraryInternal::mountParent(b + "/gone/Card/Movies", bases), b);
        // A folder that exists, one outside the bases, and the base itself: nothing to watch.
        QCOMPARE(LibraryInternal::mountParent(b + "/deck/Other", bases), QString());
        QCOMPARE(LibraryInternal::mountParent("/home/nobody/Movies", bases), QString());
        QCOMPARE(LibraryInternal::mountParent(b + "/../elsewhere", bases), QString());
    }

    // The credit line on a title page: names as TMDB gave them, three at most.
    // Genre and Decade take several picks: a title passes a list when it has any of them, and must pass both lists.
    void gridFilterTakesSeveralPicks()
    {
        const QVariantMap heat{{"genres", "Crime, Drama"}, {"year", 1995}};
        QVERIFY(LibraryInternal::passesOptions(heat, {}));
        QVERIFY(LibraryInternal::passesOptions(heat, {{"genres", QStringList{"Comedy", "crime"}}}));
        QVERIFY(!LibraryInternal::passesOptions(heat, {{"genres", QStringList{"Comedy", "Horror"}}}));
        QVERIFY(LibraryInternal::passesOptions(heat, {{"decades", QVariantList{1970, 1990}}}));
        QVERIFY(!LibraryInternal::passesOptions(heat, {{"decades", QVariantList{1970, 1980}}}));
        QVERIFY(LibraryInternal::passesOptions(heat, {{"genres", QStringList{"Drama"}}, {"decades", QVariantList{1990}}}));
        QVERIFY(!LibraryInternal::passesOptions(heat, {{"genres", QStringList{"Drama"}}, {"decades", QVariantList{1980}}}));
    }

    // The genres to pick from are the library's own, A to Z (not by how many titles have them), and decades newest first.
    void genreFacetsAreAlphabetical()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Heat (1995)/Heat.1995.mkv", 'a');
        write(r, "Alien (1979)/Alien.1979.mkv", 'b');
        write(r, "Fargo (1996)/Fargo.1996.mkv", 'c');
        settings.addRoot(r, "auto");
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
        }
        {
            // The genres come from TMDB; here they are set in the database. Thriller is the most common one.
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET genres='Thriller, Crime' WHERE guess_title='Heat'");
            db.write("UPDATE items SET genres='Thriller, Horror' WHERE guess_title='Alien'");
            db.write("UPDATE items SET genres='Thriller, Comedy' WHERE guess_title='Fargo'");
        }
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        QStringList names;
        for (const QVariant &g : lib.gridFacets("movies").value("genres").toList())
            names << g.toMap().value("name").toString();
        QCOMPARE(names, (QStringList{"Comedy", "Crime", "Horror", "Thriller"}));
        QVariantList decades = lib.gridFacets("movies").value("decades").toList();
        QCOMPARE(decades.value(0).toMap().value("decade").toInt(), 1990);
        QCOMPARE(decades.value(1).toMap().value("decade").toInt(), 1970);
    }

    // Other: a file nothing identified (a phone video) plays straight away and has a frame of the video for its cover; a
    // film is only Other by hand (its folder) and keeps its page once TMDB knows it.
    void unidentifiedOtherFilesPlayDirectly()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Heat.1995.mkv", 'a');
        write(r, "Home Videos/Birthday party.mp4", 'b');
        settings.addRoot(r, "auto");
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
            QVERIFY(!card(lib, "Heat").value("playsDirectly").toBool());
            QVERIFY(card(lib, "Birthday party").value("playsDirectly").toBool());
            QCOMPARE(card(lib, "Birthday party").value("section").toString(), QStringLiteral("other"));
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET frame='/tmp/vaata-frame.jpg' WHERE guess_title='Birthday party'");
        }
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            const QVariantMap party = card(lib, "Birthday party");
            QCOMPARE(party.value("poster").toString(), QString()); // the UI blurs the backdrop (the frame) for a cover
            QCOMPARE(party.value("fanart").toString(), QStringLiteral("file:///tmp/vaata-frame.jpg"));
            QCOMPARE(party.value("frame").toString(), QStringLiteral("file:///tmp/vaata-frame.jpg"));
            QVERIFY(!party.value("framePending").toBool()); // taken already
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET tmdb_id=603, poster='/tmp/p.jpg' WHERE guess_title='Birthday party'");
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET category='other' WHERE guess_title='Heat'");
        }
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        QVERIFY(card(lib, "Heat").value("playsDirectly").toBool()); // moved to Other by hand, and nothing identified it
        const QVariantMap party = card(lib, "Birthday party");
        QVERIFY(!party.value("playsDirectly").toBool()); // identified: its page
        QCOMPARE(party.value("poster").toString(), QStringLiteral("file:///tmp/p.jpg")); // its own cover wins
    }

    // A season tab takes TMDB's name for the season ("Miniseries" for Chernobyl's only one), else "Season N"; season 0 is Specials.
    // "Keep as a plain video": a film TMDB matched goes back to its file's name, in Other, and a rescan leaves it.
    void unmatchedFilmIsAPlainVideo()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Heat.1995.mkv", 'a');
        settings.addRoot(r, "auto");
        int id = 0;
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
            id = card(lib, "Heat").value("id").toInt();
        }
        {
            // The wrong film's pictures, not downloaded yet (named by their TMDB paths).
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET poster=NULL, poster_path='/p.jpg', logo=NULL, logo_path='/l.png' WHERE id=?", {id});
        }
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        lib.unmatchMovie(id);
        scan(lib);
        const QVariantMap c = card(lib, "Heat.1995");
        QCOMPARE(c.value("section").toString(), QStringLiteral("other"));
        QVERIFY(c.value("playsDirectly").toBool());
        QVERIFY(card(lib, "Heat").isEmpty());
        QCOMPARE(c.value("poster").toString(), QString());
        QCOMPARE(c.value("logo").toString(), QString()); // not the wrong film's logo
    }

    // "None" in the artwork picker: no cover, also when TMDB has one that is not downloaded yet.
    void noCoverChosenShowsNone()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        int id = 0;
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
            id = card(lib, "Heat").value("id").toInt();
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET meta_state=1, poster=NULL, poster_path='/p.jpg' WHERE id=?", {id});
        }
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        QVERIFY(card(lib, "Heat").value("poster").toString().startsWith(QLatin1String("image://art/"))); // TMDB's, to fetch
        lib.setArtwork("movie", id, "poster", QString());
        QTRY_COMPARE(card(lib, "Heat").value("poster").toString(), QString());
    }

    void seasonTabsTakeTmdbsNameWhenThereIsOne()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Chernobyl/Season 1/Chernobyl.S01E01.mkv", 'a');
        write(r, "Chernobyl/Season 0/Chernobyl.S00E01.mkv", 'b');
        settings.addRoot(r, "auto");
        int show = 0;
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
            show = card(lib, "Chernobyl").value("id").toInt();
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("INSERT INTO seasons(show_id, season, title) VALUES(?, 1, 'Miniseries')", {show});
        }
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        QStringList titles;
        for (const QVariant &s : lib.details("show", show).value("seasons").toList())
            titles << s.toMap().value("title").toString();
        QCOMPARE(titles, (QStringList{"Miniseries", "Specials"}));
    }

    void creditTextNamesAtMostThree()
    {
        QCOMPARE(LibraryInternal::creditText({}), QString());
        QCOMPARE(LibraryInternal::creditText(QStringLiteral("Christopher Nolan")), QStringLiteral("Christopher Nolan"));
        QCOMPARE(LibraryInternal::creditText(QStringLiteral("Joel Coen; Ethan Coen")), QStringLiteral("Joel Coen, Ethan Coen"));
        // A comma inside a name does not split it.
        QCOMPARE(LibraryInternal::creditText(QStringLiteral("Sammy Davis, Jr.; Someone")),
                 QStringLiteral("Sammy Davis, Jr., Someone"));
        QCOMPARE(LibraryInternal::creditText(QStringLiteral("A; B; C; D; E")), QStringLiteral("A, B, C +2"));
    }

    // Credits from TMDB's JSON: a film's directors out of its crew, a show's creators.
    void creditNamesFromTmdbJson()
    {
        const QJsonObject film{{"credits",
                                QJsonObject{{"crew",
                                             QJsonArray{QJsonObject{{"job", "Director"}, {"name", "Joel Coen"}},
                                                        QJsonObject{{"job", "Producer"}, {"name", "Someone"}},
                                                        QJsonObject{{"job", "Director"}, {"name", "Ethan Coen"}},
                                                        QJsonObject{{"job", "Director"}, {"name", "Joel Coen"}}}}}}};
        QCOMPARE(LibraryInternal::creditNames(film, false), QStringLiteral("Joel Coen; Ethan Coen"));
        const QJsonObject show{{"created_by", QJsonArray{QJsonObject{{"name", "Vince Gilligan"}}}}};
        QCOMPARE(LibraryInternal::creditNames(show, true), QStringLiteral("Vince Gilligan"));
        QCOMPARE(LibraryInternal::creditNames(QJsonObject{}, false), QString());
    }

    void movedFilesKeepState()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Heat (1995)/Heat.1995.mkv", 'a');
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'b');
        write(r, "Lost/Season 1/Lost.S01E02.mkv", 'c');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const QVariantMap heat = card(lib, "Heat");
        const QVariantMap lost = card(lib, "Lost");
        QVERIFY(!heat.isEmpty());
        QVERIFY(!lost.isEmpty());
        lib.setWatched("movie", heat.value("id").toInt(), true);
        lib.toggleFavorite("show", lost.value("id").toInt());
        const int ep1 = lib.details("show", lost.value("id").toInt())
                            .value("seasons")
                            .toList()
                            .value(0)
                            .toMap()
                            .value("episodes")
                            .toList()
                            .value(0)
                            .toMap()
                            .value("id")
                            .toInt();
        lib.saveProgress(ep1, 600, 2400);

        // Movie moved to another folder; show folder renamed.
        move(r, "Heat (1995)/Heat.1995.mkv", "Films/Heat (1995)/Heat.1995.mkv");
        QVERIFY(QDir(r).rename("Lost", "Lost (2004)"));
        scan(lib);

        const QVariantMap heat2 = card(lib, "Heat");
        QCOMPARE(heat2.value("id").toInt(), heat.value("id").toInt());
        QVERIFY(heat2.value("watched").toBool());
        const QVariantMap lost2 = card(lib, "Lost");
        QCOMPARE(lost2.value("id").toInt(), lost.value("id").toInt());
        QVERIFY(lost2.value("favorite").toBool());
        QCOMPARE(lib.playInfo(ep1).value("position").toDouble(), 600.0);
        QCOMPARE(lib.browse("all", "title").size(), 2);
    }

    // TMDB saying a title or season doesn't exist settles it; no answer (network, server down) leaves it for the next
    // scan. Episodes waiting for a season were marked unmatched for good on any failure.
    void tmdbNotFoundSettlesNoAnswerRetries()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        settings.setTmdbKey({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        write(media.path(), "Alien (1979)/Alien.1979.mkv", 'b');
        write(media.path(), "Dark/Season 1/Dark.S01E01.mkv", 'c');
        settings.addRoot(media.path(), "auto");
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
        }
        // One library at a time: the database is one shared connection.
        auto sql = [&](const QString &query) -> QVariant {
            Database db;
            if (!db.open(data.path() + "/data/library.sqlite"))
                return {};
            if (query.startsWith(QLatin1String("SELECT")))
                return db.scalar(query);
            db.write(query);
            return {};
        };
        sql("UPDATE items SET tmdb_id=949, meta_state=0 WHERE path LIKE '%Heat%'"); // a known id (as from an NFO) to look up
        sql("UPDATE items SET tmdb_id=348, meta_state=1, extras=0 WHERE path LIKE '%Alien%'"); // to backfill
        sql("UPDATE shows SET tmdb_id=70523, meta_state=1, extras=1000");
        sql("UPDATE items SET meta_state=0 WHERE kind='episode'"); // waits for its season
        FakeTmdb tmdb;
        settings.setTmdbKey(QStringLiteral("0123456789abcdef0123456789abcdef"));
        auto run = [&]() {
            qputenv("VAATA_TMDB_BASE", tmdb.base());
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            qunsetenv("VAATA_TMDB_BASE");
            QTRY_COMPARE_WITH_TIMEOUT(lib.tmdbKeyStatus(), QStringLiteral("valid"), 5000);
            scan(lib);
            QTest::qWait(1000);
        };
        const QString heat = "SELECT meta_state FROM items WHERE path LIKE '%Heat%'";
        const QString episode = "SELECT meta_state FROM items WHERE kind='episode'";
        const QString alien = "SELECT extras FROM items WHERE path LIKE '%Alien%'";

        tmdb.drop = true;
        run();
        QVERIFY(tmdb.asks("/3/movie/949") > 0);
        QVERIFY(tmdb.asks("/3/tv/70523/season/1") > 0);
        QVERIFY(tmdb.asks("/3/movie/348") > 0);
        QCOMPARE(sql(heat).toInt(), 0);
        QCOMPARE(sql(episode).toInt(), 0);
        QCOMPARE(sql(alien).toInt(), 0);

        tmdb.drop = false;
        run();
        QCOMPARE(sql(heat).toInt(), 2);
        QCOMPARE(sql(episode).toInt(), 2);
        QVERIFY(sql(alien).toInt() > 0);

        tmdb.asked.clear();
        run();
        QCOMPARE(tmdb.asked, QStringList());
        settings.setTmdbKey({});
    }

    // A title's details are asked for again only when its page opens and they are old. One TMDB can't answer (a title it
    // removed) waits its normal time too, rather than being asked for at every opening.
    void refreshOnOpenOnlyWhenOld()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        settings.setTmdbKey({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
        }
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET tmdb_id=949, meta_state=1, refreshed_at=0, extras=1000");
        }
        FakeTmdb tmdb; // the key is fine; the title is gone
        settings.setTmdbKey(QStringLiteral("0123456789abcdef0123456789abcdef"));
        // One library at a time: the database is one shared connection.
        auto dated = [&](qint64 at) -> qint64 {
            Database db;
            if (!db.open(data.path() + "/data/library.sqlite"))
                return -2;
            if (at >= 0)
                db.write("UPDATE items SET refreshed_at=?", {at});
            return db.scalar("SELECT refreshed_at FROM items").toLongLong();
        };
        auto open = [&](int times, bool now = false) {
            qputenv("VAATA_TMDB_BASE", tmdb.base());
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            qunsetenv("VAATA_TMDB_BASE");
            QTRY_COMPARE_WITH_TIMEOUT(lib.tmdbKeyStatus(), QStringLiteral("valid"), 5000);
            const int id = lib.browse("all", "title").value(0).toMap().value("id").toInt();
            for (int i = 0; i < times; ++i)
                now ? lib.refreshTitle("movie", id) : lib.refreshIfOld("movie", id);
            QTest::qWait(500);
        };
        dated(QDateTime::currentSecsSinceEpoch() - 3600);
        open(1);
        QCOMPARE(tmdb.asks("/3/movie/949"), 0);
        dated(0);
        open(2);
        QCOMPARE(tmdb.asks("/3/movie/949"), 1);
        QVERIFY(dated(-1) > 0);
        // Refresh info, from the menu: asked for at once, however recent.
        open(1, true);
        QCOMPARE(tmdb.asks("/3/movie/949"), 2);
        settings.setTmdbKey({});
    }

    // The file's length against the film's: a short clip is not the film it is named like.
    void clipIsNotTheFilm_data()
    {
        QTest::addColumn<QString>("file");
        QTest::addColumn<int>("minutes");
        QTest::addColumn<Films>("films");
        QTest::addColumn<int>("matched");
        const Films heat{{949, 1995, 170}};
        QTest::newRow("clip") << "Heat.mkv" << 2 << heat << 0;
        // A year or release tags: a film, or a part of one, however short.
        QTest::newRow("short, with a year") << "Heat (1995).mkv" << 2 << heat << 949;
        QTest::newRow("short, with release tags") << "Heat.1080p.BluRay.mkv" << 2 << heat << 949;
        QTest::newRow("short, in a film's folder") << "Heat (1995)/Heat.mkv" << 2 << heat << 949;
        QTest::newRow("clip with a date") << "Heat 2023-05-14.mkv" << 2 << heat << 0;
        QTest::newRow("the film") << "Heat.mkv" << 165 << heat << 949;
        QTest::newRow("film's length unknown") << "Heat.mkv" << 2 << Films{{949, 1995, 0}} << 949;
        QTest::newRow("a short film of the same name")
            << "Heat.mkv" << 30 << Films{{62214, 2012, 87}, {32085, 1984, 29}} << 32085;
        QTest::newRow("no stand-in without a length") << "Heat.mkv" << 2 << Films{{949, 1995, 170}, {5, 2001, 0}} << 0;
        QTest::newRow("a part") << "Heat.1995.CD1.mkv" << 60 << heat << 949;
    }
    void clipIsNotTheFilm()
    {
        QFETCH(QString, file);
        QFETCH(int, minutes);
        QFETCH(Films, films);
        QFETCH(int, matched);
        LengthCase t;
        writeFilm(t.media.path(), file, minutes);
        t.films("Heat", films);
        const QVariantMap c = t.run();
        QCOMPARE(c.value("section").toString(), matched ? QStringLiteral("movies") : QStringLiteral("other"));
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), matched);
        QCOMPARE(t.sql("SELECT meta_state FROM items").toInt(), matched ? 1 : 2);
        // Searched with and without the year: a film turned down once is not asked for again.
        for (const auto &f : films)
            QVERIFY(t.tmdb.asks(QStringLiteral("/3/movie/%1").arg(f[0])) <= 1);
    }

    // What the user or an .nfo says is the film stays so, and a file that can't be read is matched by its name as ever.
    void lengthDoesNotOverrule()
    {
        {
            LengthCase t;
            writeFilm(t.media.path(), "Heat.mkv", 2);
            t.films("Heat", {{949, 1995, 170}});
            const auto identify = [](Library &lib) {
                lib.applyMatch("movie", lib.browse("all", "title").value(0).toMap().value("id").toInt(), 949);
            };
            QCOMPARE(t.run(identify).value("section").toString(), QStringLiteral("movies"));
            QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);
            QCOMPARE(t.run().value("section").toString(), QStringLiteral("movies"));
        }
        {
            LengthCase t;
            writeFilm(t.media.path(), "Heat.mkv", 2);
            writeText(t.media.path(), "Heat.nfo", "<movie><title>Heat</title><year>1995</year></movie>");
            t.films("Heat", {{949, 1995, 170}});
            t.run();
            QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);
        }
        {
            LengthCase t;
            write(t.media.path(), "Heat.mkv", 'a');
            t.films("Heat", {{949, 1995, 170}});
            t.run();
            QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);
        }
    }

    // Films matched before lengths were looked at: a wrong one is put right by a scan and keeps its watch state; a right
    // one isn't looked up again. One on a drive that is away waits for it.
    void olderMatchesAreChecked()
    {
        LengthCase t;
        QTemporaryDir away;
        writeFilm(t.media.path(), "Heat.mkv", 2);
        t.films("Heat", {{949, 1995, 0}}); // no runtime yet: matched
        t.run();
        t.films("Heat", {{949, 1995, 170}});
        t.sql("UPDATE items SET runtime=170, length_check=0, watched=1, favorite=1, poster_path='/p.jpg'");

        move(t.media.path(), "Heat.mkv", away.filePath("Heat.mkv"));
        t.run();
        QCOMPARE(t.sql("SELECT missing FROM items").toInt(), 1);
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);

        QVERIFY(QFile::rename(away.filePath("Heat.mkv"), t.media.filePath("Heat.mkv")));
        const QVariantMap c = t.run();
        QCOMPARE(c.value("section").toString(), QStringLiteral("other"));
        QVERIFY(c.value("watched").toBool());
        QVERIFY(c.value("favorite").toBool());
        QCOMPARE(c.value("poster").toString(), QString()); // not the wrong film's
    }
    void olderRightMatchIsLeftAlone()
    {
        LengthCase t;
        writeFilm(t.media.path(), "Heat.mkv", 165);
        t.films("Heat", {{949, 1995, 170}});
        t.run();
        t.sql("UPDATE items SET length_check=0");
        t.tmdb.asked.clear();
        t.run();
        QCOMPARE(t.tmdb.asks("/3/search/movie"), 0);
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);
        QCOMPARE(t.sql("SELECT length_check FROM items").toInt(), 1);
    }

    // A download seen while it was still short: the whole file is looked up again.
    void grownFileIsLookedUpAgain()
    {
        LengthCase t;
        writeFilm(t.media.path(), "Heat.mkv", 20);
        t.films("Heat", {{949, 1995, 170}});
        QCOMPARE(t.run().value("section").toString(), QStringLiteral("other"));
        writeFilm(t.media.path(), "Heat.mkv", 165);
        QCOMPARE(t.run().value("section").toString(), QStringLiteral("movies"));
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);
    }

    // The user names the title while its automatic lookup is still under way: the late answer changes nothing.
    void lateAnswerLeavesTheUsersChoice_data()
    {
        QTest::addColumn<int>("minutes");
        QTest::addColumn<int>("chosen"); // 0: keep as a plain video
        QTest::newRow("identified, the late film fits") << 165 << 7;
        QTest::newRow("identified, the late film is turned down") << 2 << 7;
        QTest::newRow("plain video, the late film fits") << 165 << 0;
    }
    void lateAnswerLeavesTheUsersChoice()
    {
        QFETCH(int, minutes);
        QFETCH(int, chosen);
        LengthCase t;
        writeFilm(t.media.path(), "Heat.mkv", minutes);
        t.films("Heat", {{949, 1995, 170}});
        t.tmdb.found.insert("/3/movie/7", R"({"id":7,"title":"Chosen","runtime":90,"poster_path":"/chosen.jpg"})");
        t.run(
            [&](Library &lib) {
                const int id = lib.browse("all", "title").value(0).toMap().value("id").toInt();
                if (!chosen) {
                    lib.unmatchMovie(id);
                    return;
                }
                lib.applyMatch("movie", id, chosen);
                QTRY_COMPARE(t.tmdb.asks("/3/movie/7"), 1);
                QTest::qWait(100);
            },
            "/3/movie/949");
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), chosen);
        QCOMPARE(t.sql("SELECT meta_state FROM items").toInt(), 1);
        QCOMPARE(t.sql("SELECT title FROM items").toString(), chosen ? QStringLiteral("Chosen") : QStringLiteral("Heat"));
        QCOMPARE(t.sql("SELECT poster_path FROM items").toString(), chosen ? QStringLiteral("/chosen.jpg") : QString());
    }

    // The drive goes after the first film was turned down: its length is known by then, so the right film is still found.
    void driveGoesBetweenTwoFilms()
    {
        LengthCase t;
        writeFilm(t.media.path(), "Heat.mkv", 30);
        t.films("Heat", {{62214, 2012, 87}, {32085, 1984, 29}});
        t.run([&](Library &) { QVERIFY(QFile::remove(t.media.filePath("Heat.mkv"))); }, "/3/movie/32085");
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 32085);
    }

    // The drive is left alone while a film plays.
    void lengthsWaitForPlayback()
    {
        LengthCase t;
        writeFilm(t.media.path(), "Heat.mkv", 165);
        t.films("Heat", {{949, 1995, 170}});
        t.run(
            [&](Library &lib) {
                lib.setPlaying(true);
                t.tmdb.hold.clear();
                t.tmdb.release();
                QTest::qWait(300);
                QVERIFY(!lib.status().isEmpty()); // still waiting
                lib.setPlaying(false);
            },
            "/3/movie/949");
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);
    }

    // A clip given another name is looked up by it.
    void renamedClipIsLookedUpAgain()
    {
        LengthCase t;
        writeFilm(t.media.path(), "Heat.mkv", 600); // (long enough to be known by its content when it moves)
        t.films("Heat", {{949, 1995, 1300}});
        QCOMPARE(t.run().value("section").toString(), QStringLiteral("other"));
        const int id = t.sql("SELECT id FROM items").toInt();
        t.sql("UPDATE items SET fhash='" + FileHash::of(t.media.filePath("Heat.mkv")) + "'"); // taken 20 s after a scan
        t.films("Heat", {{5, 2001, 600}});
        move(t.media.path(), "Heat.mkv", "Heat.2001.mkv");
        t.run();
        QCOMPARE(t.sql("SELECT id FROM items WHERE missing=0").toInt(), id);
        QCOMPARE(t.sql("SELECT tmdb_id FROM items WHERE missing=0").toInt(), 5);
    }

    // "Borat (2006)" is the film with the long title, unless two films of that year could be meant.
    void shortTitleTakesTheOnlyFit()
    {
        const auto film = [](int id, const char *title, const char *date) {
            return QJsonObject{{"id", id}, {"title", title}, {"original_title", title}, {"release_date", date}};
        };
        const QJsonObject borat = film(1, "Borat: Cultural Learnings of America", "2006-11-01");
        const QJsonObject later = film(2, "Borat: Subsequent Moviefilm", "2020-10-23");
        const QJsonObject making = film(3, "Borat: The Making Of", "2006-12-01");
        const auto best = [](const QJsonArray &results, int year, const QSet<int> &skip = {}) {
            const auto [match, sure] = LibraryInternal::bestMatch(results, "Borat", year, false, skip);
            return sure >= MatchScore::kAccept ? match.value("id").toInt() : 0;
        };
        QCOMPARE(best({later, borat}, 2006), 1);
        QCOMPARE(best({later, borat}, 2005), 0); // not that very year
        QCOMPARE(best({later, borat}, 0), 0); // no year in the name
        QCOMPARE(best({borat, making}, 2006), 0);
        QCOMPARE(best({borat, making}, 2006, {3}), 1);
        QCOMPARE(best({borat, film(4, "Borat", "2006-01-01")}, 2006), 4); // the title itself comes first
    }

    // "Title - 1995" was read as an episode before: now a movie, it is looked up and stays watched.
    void formerEpisodeIsLookedUp()
    {
        LengthCase t;
        write(t.media.path(), "Anime/Ghost in the Shell - 1995.mkv", 'a');
        t.run();
        t.sql("INSERT INTO shows(key, dir, guess_title, meta_state) VALUES('old', '', 'Ghost in the Shell', 1)");
        t.sql("UPDATE items SET kind='episode', show_id=(SELECT id FROM shows), season=1, episode=1995, title='Old', "
              "meta_state=1, watched=1");
        t.films("Ghost in the Shell", {{9323, 1995, 83}});
        QCOMPARE(t.run().value("title").toString(), QStringLiteral("Ghost in the Shell"));
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 9323);
        QCOMPARE(t.sql("SELECT watched FROM items").toInt(), 1);
    }

    // A loose show whose name is read differently now is still the same show.
    void renamedLooseShowKeepsItsChoices()
    {
        LengthCase t;
        write(t.media.path(), "www.site.com - Lost.S01E01.mkv", 'a');
        t.run();
        t.sql("UPDATE shows SET key='old', guess_title='www site com - Lost', favorite=1");
        t.run();
        QCOMPARE(t.sql("SELECT COUNT(*) FROM shows").toInt(), 1);
        QCOMPARE(t.sql("SELECT favorite FROM shows").toInt(), 1);
        QVERIFY(t.sql("SELECT key FROM shows").toString().endsWith("#lost"));
    }

    // A DVD image named "DISC1": its own label says the film.
    void discLabelNamesTheFilm()
    {
        LengthCase t;
        QByteArray image(17 * 2048, '\0');
        image.replace(16 * 2048, 6,
                      QByteArray("\x01"
                                 "CD001"));
        image.replace(16 * 2048 + 40, 32, QByteArray("HEAT_DISC1").leftJustified(32, ' '));
        writeText(t.media.path(), "DISC1.iso", image);
        t.films("Heat", {{949, 1995, 170}});
        QCOMPARE(t.run().value("title").toString(), QStringLiteral("Heat"));
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 949);
    }
    // Without one there is nothing to search for: not the film "Disc 1" or "Movie".
    void unnamedDiscIsNotSearched()
    {
        LengthCase t;
        writeText(t.media.path(), "Movie.iso", QByteArray(17 * 2048, '\0'));
        t.films("Movie", {{5, 2001, 100}});
        t.run();
        QCOMPARE(t.tmdb.asks("/3/search/movie"), 0);
        QCOMPARE(t.sql("SELECT meta_state FROM items").toInt(), 2);
    }

    // TMDB stops answering after the first film was turned down: not settled, the next scan goes on.
    void noAnswerAfterARejection()
    {
        LengthCase t;
        writeFilm(t.media.path(), "Heat.mkv", 30);
        t.films("Heat", {{62214, 2012, 87}, {32085, 1984, 29}});
        t.tmdb.dropPath = "/3/movie/32085";
        t.run();
        QCOMPARE(t.sql("SELECT meta_state FROM items").toInt(), 0);
        t.tmdb.dropPath.clear();
        t.run();
        QCOMPARE(t.sql("SELECT tmdb_id FROM items").toInt(), 32085);
    }

    // A search that fails (no answer, a server error) says so, rather than reading as "no matches".
    void identifySearchFailureIsReported()
    {
        QTemporaryDir data;
        AppSettings settings;
        settings.setRoots({});
        settings.setTmdbKey(QStringLiteral("0123456789abcdef0123456789abcdef"));
        qputenv("VAATA_TMDB_BASE", "http://127.0.0.1:1/3"); // nothing listens there
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        qunsetenv("VAATA_TMDB_BASE");
        QSignalSpy spy(&lib, &Library::identifyResults);
        lib.identifySearch("movie", "Heat", 1995);
        QVERIFY(spy.wait(20000));
        QVERIFY(spy.first().at(0).toList().isEmpty());
        QCOMPARE(spy.first().at(1).toBool(), true);
        settings.setTmdbKey({});
    }

    // Results show as soon as the search answers: the genre names, asked once, fill in when they come.
    void identifyResultsDoNotWaitForGenres()
    {
        QTemporaryDir data;
        AppSettings settings;
        settings.setRoots({});
        settings.setTmdbKey(QStringLiteral("0123456789abcdef0123456789abcdef"));
        FakeTmdb tmdb;
        tmdb.found["/3/search/movie"] = R"({"results":[{"id":949,"title":"Heat","release_date":"1995-12-15","genre_ids":[80]}]})";
        tmdb.found["/3/genre/movie/list"] = R"({"genres":[{"id":80,"name":"Crime"}]})";
        tmdb.hold = "/3/genre/movie/list";
        qputenv("VAATA_TMDB_BASE", tmdb.base());
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        qunsetenv("VAATA_TMDB_BASE");
        QSignalSpy results(&lib, &Library::identifyResults);
        QSignalSpy genres(&lib, &Library::identifyGenres);
        lib.identifySearch("movie", "Heat", 1995);
        QVERIFY(results.wait(5000));
        QCOMPARE(results.first().at(0).toList().size(), 1);
        QTRY_COMPARE(tmdb.asks("/3/genre/movie/list"), 1);
        QVERIFY(genres.isEmpty());
        tmdb.release();
        QVERIFY(genres.wait(5000));
        QCOMPARE(genres.first().at(0).toMap().value("949").toString(), QStringLiteral("Crime"));
        settings.setTmdbKey({});
    }

    // A file changed in place (re-muxed, replaced) and later moved keeps its row: its old content hash is let go when it
    // changes, so the move is not missed for a hash that no longer fits.
    void changedThenMovedFileKeepsState()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Heat (1995)/Heat.1995.mkv", 'a');
        settings.addRoot(r, "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        // Same size as a known file: hashed as it is found.
        write(r, "Alien (1979)/Alien.1979.mkv", 'b');
        scan(lib);
        const QVariantMap alien = card(lib, "Alien");
        QVERIFY(!alien.isEmpty());
        lib.setWatched("movie", alien.value("id").toInt(), true);

        {
            QFile f(QDir(r).filePath("Alien (1979)/Alien.1979.mkv"));
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write(QByteArray(301 * 1024, 'c'));
        }
        scan(lib);
        move(r, "Alien (1979)/Alien.1979.mkv", "Films/Alien (1979)/Alien.1979.mkv");
        scan(lib);

        const QVariantMap alien2 = card(lib, "Alien");
        QCOMPARE(alien2.value("id").toInt(), alien.value("id").toInt());
        QVERIFY(alien2.value("watched").toBool());
        QCOMPARE(lib.browse("all", "title").size(), 2);
    }

    // Fit or Fill: a movie keeps its own (all parts together), episodes share their show's.
    void fillFollowsMovieAndShow()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Heat.1995.mkv", 'a');
        write(r, "Alien.1979.mkv", 'b');
        settings.setJoinParts(false);
        write(r, "Das.Boot.1981.CD1.avi", 'c');
        write(r, "Das.Boot.1981.CD2.avi", 'd');
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'e');
        write(r, "Lost/Season 2/Lost.S02E01.mkv", 'f');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int heat = card(lib, "Heat").value("id").toInt();
        const int alien = card(lib, "Alien").value("id").toInt();
        const int part1 = card(lib, "Das Boot").value("id").toInt();
        const int part2 = lib.playInfo(part1).value("nextId").toInt();
        const QVariantList seasons = lib.details("show", card(lib, "Lost").value("id").toInt()).value("seasons").toList();
        auto firstEpisode = [&seasons](int season) {
            return seasons.value(season).toMap().value("episodes").toList().value(0).toMap().value("id").toInt();
        };
        const int s1 = firstEpisode(0), s2 = firstEpisode(1);
        auto fill = [&lib](int id) { return lib.playInfo(id).value("fill").toBool(); };
        for (const int id : {heat, alien, part1, part2, s1, s2}) {
            QVERIFY(id > 0);
            QVERIFY(lib.playInfo(id).contains("fill"));
            QVERIFY(!fill(id));
        }

        lib.setFill(heat, true);
        QVERIFY(fill(heat));
        QVERIFY(!fill(alien));
        lib.setFill(part1, true);
        QVERIFY(fill(part2));
        lib.setFill(s1, true);
        QVERIFY(fill(s2));
        QVERIFY(!fill(alien));
        lib.setFill(s2, false);
        QVERIFY(!fill(s1));

        scan(lib);
        QVERIFY(fill(heat));
        lib.setFill(-1, true);
        QVERIFY(!fill(alien));
        QVERIFY(!fill(s1));
    }

    // The player waits for an answer about borders, even when there is nothing to measure.
    // The artwork screen offers "Use default" only for artwork picked by hand, "None" included.
    void customArtworkIsKnown()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat.1995.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int heat = card(lib, "Heat").value("id").toInt();
        QVERIFY(!lib.hasCustomArtwork("movie", heat));
        lib.setArtwork("movie", heat, "poster", {});
        QVERIFY(lib.hasCustomArtwork("movie", heat));
        lib.resetArtwork("movie", heat);
        QVERIFY(!lib.hasCustomArtwork("movie", heat));
    }

    // Favorites list as a collection of their own, without hidden titles.
    void favoritesAreACollection()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat.1995.mkv", 'a');
        write(media.path(), "Alien.1979.mkv", 'b');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int heat = card(lib, "Heat").value("id").toInt();
        QCOMPARE(lib.browseGrid("favorites", {}).size(), 0);
        lib.toggleFavorite("movie", heat);
        const QVariantList favorites = lib.browseGrid("favorites", {});
        QCOMPARE(favorites.size(), 1);
        QCOMPARE(favorites.first().toMap().value("title").toString(), QStringLiteral("Heat"));
        QVariantMap counts = lib.gridCounts({{"favorites", QVariantMap()}, {"all", QVariantMap()}});
        QCOMPARE(counts.value("favorites").toInt(), 1);
        QCOMPARE(counts.value("all").toInt(), 2);
        lib.setHidden("movie", heat, true);
        QCOMPARE(lib.browseGrid("favorites", {}).size(), 0);
        QCOMPARE(lib.gridCounts({{"favorites", QVariantMap()}}).value("favorites").toInt(), 0);
        lib.setHidden("movie", heat, false);
        lib.toggleFavorite("movie", heat);
        QCOMPARE(lib.browseGrid("favorites", {}).size(), 0);
    }

    void cropIsAnsweredForEveryRequest()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Heat.1995.mkv", 'a'); // not a real video
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int heat = card(lib, "Heat").value("id").toInt();
        QSignalSpy spy(&lib, &Library::cropFound);
        lib.requestCrop(-1); // no such title: no answer
        lib.requestCrop(heat);
        QVERIFY(spy.wait(10000));
        QCOMPARE(spy.size(), 1);
        QCOMPARE(spy.first().at(0).toInt(), heat);
        QCOMPARE(spy.first().at(1).toString(), QString());
    }

    // An episode's intro and credits: looked for once per season size, kept, and looked for again when its file changes.
    void segmentsAreKept()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Heat.1995.mkv", 'a');
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'b'); // not real videos: nothing is found in them
        write(r, "Lost/Season 1/Lost.S01E02.mkv", 'c');
        settings.addRoot(r, "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        const auto idOf = [&q](const QString &file) {
            q.exec("SELECT id FROM items WHERE path LIKE '%" + file + "'");
            return q.next() ? q.value(0).toInt() : -1;
        };
        const auto column = [&q](const QString &name, int id) {
            q.exec(QStringLiteral("SELECT %1 FROM items WHERE id=%2").arg(name).arg(id));
            return q.next() ? q.value(0).toDouble() : -2;
        };
        const int e1 = idOf("Lost.S01E01.mkv");
        const int e2 = idOf("Lost.S01E02.mkv");
        QSignalSpy spy(&lib, &Library::segmentsFound);
        // Asks, and gives the last answer: the intro and then the credits are answered as each is done.
        const auto ask = [&](int id) {
            spy.clear();
            lib.requestSegments(id);
            if (!spy.wait(10000))
                return QVariantMap();
            while (spy.wait(500)) { }
            return spy.last().at(1).toMap();
        };

        lib.requestSegments(idOf("Heat.1995.mkv")); // a movie: no answer
        QVERIFY(!spy.wait(500));

        // Another episode asked for meanwhile (Next pressed): the first one's analysis stops. It got what was kept (nothing
        // yet), and nothing it found is sent or saved.
        lib.requestSegments(e1);
        QVariantMap a = ask(e2);
        for (const QList<QVariant> &answer : std::as_const(spy))
            if (answer.at(0).toInt() == e1)
                QCOMPARE(answer.at(1).toMap().value("introVotes").toInt(), -1);
        QCOMPARE(column("intro_votes", e1), -1.0);
        q.exec(QStringLiteral("UPDATE items SET intro_votes=-1, credits_votes=-1, segments_checked=0 WHERE id=%1").arg(e2));

        // Played again while it is looked for: answered at once with what is kept, then as each part is done.
        lib.requestSegments(e1);
        a = ask(e1);
        QCOMPARE(spy.size(), 4); // what is kept, at the start and again when played again; then the intro and the credits
        QCOMPARE(spy.first().at(0).toInt(), e1);
        QCOMPARE(a.value("introStart").toDouble(), -1.0);
        QCOMPARE(a.value("introVotes").toInt(), 0); // looked for, nothing found
        QCOMPARE(column("segments_checked", e1), 2.0);
        QCOMPARE(column("credits_votes", e1), 0.0);
        QCOMPARE(column("segments_version", e1), double(IntroFinder::kVersion));

        // Kept: answered from the row (a value the files could never give), with how many episodes agreed.
        q.exec(QStringLiteral("UPDATE items SET intro_start=12, intro_end=57, intro_votes=2 WHERE id=%1").arg(e1));
        a = ask(e1);
        QCOMPARE(spy.size(), 1);
        QCOMPARE(a.value("introEnd").toDouble(), 57.0);
        QCOMPARE(a.value("introVotes").toInt(), 2);

        // The intro kept, the credits still to look for: the intro is answered at once, not after the credits.
        q.exec(QStringLiteral("UPDATE items SET credits_votes=-1 WHERE id=%1").arg(e1));
        a = ask(e1);
        QCOMPARE(spy.size(), 2);
        QCOMPARE(spy.first().at(1).toMap().value("introEnd").toDouble(), 57.0);

        // Back to an episode whose analysis was just stopped: it is looked for again, not taken as still running.
        q.exec(QStringLiteral("UPDATE items SET credits_votes=-1 WHERE id=%1").arg(e1));
        lib.requestSegments(e1);
        lib.requestSegments(e2);
        ask(e1);
        QCOMPARE(column("credits_votes", e1), 0.0);
        q.exec(QStringLiteral("UPDATE items SET intro_votes=-1, credits_votes=-1, segments_checked=0 WHERE id=%1").arg(e2));

        // Found by one episode only: kept while the season is the same, looked for again when it has grown.
        q.exec(QStringLiteral("UPDATE items SET intro_votes=1 WHERE id=%1").arg(e1));
        a = ask(e1);
        QCOMPARE(spy.size(), 1);
        QCOMPARE(a.value("introVotes").toInt(), 1);
        write(r, "Lost/Season 1/Lost.S01E03.mkv", 'e');
        scan(lib);
        a = ask(e1);
        QCOMPARE(a.value("introVotes").toInt(), 0);
        QCOMPARE(column("segments_checked", e1), 3.0);

        // Saved by another version of the finder: looked for again.
        q.exec(QStringLiteral("UPDATE items SET segments_version=0 WHERE id=%1").arg(e1));
        a = ask(e1);
        QCOMPARE(a.value("introStart").toDouble(), -1.0);
        QCOMPARE(column("segments_version", e1), double(IntroFinder::kVersion));

        // A file that can't be read just now, the episode's or a neighbour's: answered, but not kept as nothing found.
        QVERIFY(QFile::remove(QDir(r).filePath("Lost/Season 1/Lost.S01E02.mkv")));
        ask(e2);
        QCOMPARE(column("segments_checked", e2), 0.0);
        QCOMPARE(column("intro_votes", e2), -1.0);
        write(r, "Lost/Season 1/Lost.S01E02.mkv", 'c');
        QVERIFY(QFile::remove(QDir(r).filePath("Lost/Season 1/Lost.S01E01.mkv")));
        ask(e2);
        QCOMPARE(column("intro_votes", e2), -1.0);
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'b');

        // Named chapters for both: nothing is looked for. (FFmpeg's metadata format: chapters and no streams.)
        {
            QFile c(QDir(r).filePath("Lost/Season 1/Lost.S01E02.mkv"));
            QVERIFY(c.open(QIODevice::WriteOnly));
            c.write(
                ";FFMETADATA1\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=0\nEND=60000\ntitle=Intro\n[CHAPTER]\nTIMEBASE=1/1000\n"
                "START=60000\nEND=500000\ntitle=Episode\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=500000\nEND=560000\ntitle=Credits\n");
        }
        a = ask(e2);
        QCOMPARE(spy.size(), 2); // what is kept, then the answer once the chapters were read
        QCOMPARE(a.value("introVotes").toInt(), -1);
        QCOMPARE(column("intro_votes", e2), -1.0);
        QCOMPARE(column("credits_votes", e2), -1.0);
        write(r, "Lost/Season 1/Lost.S01E02.mkv", 'c');

        // The file changed: looked for again.
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'd');
        QFile f(QDir(r).filePath("Lost/Season 1/Lost.S01E01.mkv"));
        QVERIFY(f.open(QIODevice::Append));
        f.write("more");
        f.close();
        scan(lib);
        QCOMPARE(column("intro_start", e1), -1.0);
        QCOMPARE(column("intro_votes", e1), -1.0);
        QCOMPARE(column("segments_checked", e1), 0.0);
        QCOMPARE(column("segments_checked", e2), 0.0);
    }

    // The card list is cached: grids, counts and search must still see each
    // change at once, and a rescan of unchanged files must keep everything.
    void cardsFollowChanges()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Heat.1995.mkv", 'a');
        write(r, "Alien.1979.mkv", 'b');
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'c');
        write(r, "Lost/Season 1/Lost.S01E02.mkv", 'd');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const QVariantMap hide{{"hideWatched", true}};
        QVariantMap counts = lib.gridCounts({{"all", QVariantMap()}, {"movies", hide}, {"shows", QVariantMap()}});
        QCOMPARE(counts.value("all").toInt(), 3);
        QCOMPARE(counts.value("movies").toInt(), 2);
        QCOMPARE(counts.value("shows").toInt(), 1);
        QCOMPARE(lib.browseGrid("movies", hide).size(), 2);
        QCOMPARE(card(lib, "Lost").value("unwatched").toInt(), 2);

        lib.setWatched("movie", card(lib, "Heat").value("id").toInt(), true);
        QCOMPARE(lib.gridCounts({{"movies", hide}}).value("movies").toInt(), 1);
        QCOMPARE(lib.browseGrid("movies", hide).size(), 1);
        QCOMPARE(lib.search("hea").size(), 1);

        // Same files again: nothing changes, watch state stays.
        scan(lib);
        QVERIFY(card(lib, "Heat").value("watched").toBool());
        QCOMPARE(lib.browse("all", "title").size(), 3);

        // Year order: newest first; a favorite keeps its place in it.
        const QVariantList byYear = lib.browseGrid("movies", {{"sort", "year"}});
        QCOMPARE(byYear.value(0).toMap().value("title").toString(), QStringLiteral("Heat"));
        lib.toggleFavorite("movie", card(lib, "Alien").value("id").toInt());
        QCOMPARE(lib.browseGrid("movies", {{"sort", "year"}}).value(0).toMap().value("title").toString(), QStringLiteral("Heat"));

        // Show: only favorites, only watched, only unwatched.
        const QVariantList favs = lib.browseGrid("movies", {{"show", "favorites"}});
        QCOMPARE(favs.size(), 1);
        QCOMPARE(favs.value(0).toMap().value("title").toString(), QStringLiteral("Alien"));
        QCOMPARE(lib.browseGrid("movies", {{"show", "watched"}}).size(), 1);
        QCOMPARE(lib.browseGrid("movies", {{"show", "unwatched"}}).size(), 1);

        // The Home grid's list holds the same cards in the same order, and makes a card only when asked.
        const QVariantList all = lib.browseGrid("movies", {{"sort", "year"}});
        const CardList *list = lib.gridList("movies", {{"sort", "year"}});
        QCOMPARE(list->count(), all.size());
        QCOMPARE(list->keys().size(), all.size());
        for (int i = 0; i < all.size(); ++i) {
            QCOMPARE(list->at(i), all.at(i).toMap());
            QCOMPARE(list->keys().at(i), QStringLiteral("movie:%1").arg(all.at(i).toMap().value("id").toInt()));
        }
        QVERIFY(list->at(-1).isEmpty());
        QVERIFY(list->at(all.size()).isEmpty());

        // Search's lists hold what search() finds, and belong to whoever takes them (QML frees them).
        for (const QString &text : {QString(), QStringLiteral("ali")}) {
            const QVariantList found = lib.search(text, "movies");
            std::unique_ptr<CardList> l(lib.searchList(text, "movies"));
            QVERIFY(!l->parent());
            QCOMPARE(l->count(), found.size());
            for (int i = 0; i < found.size(); ++i)
                QCOMPARE(l->at(i), found.at(i).toMap());
        }
    }

    void unpluggedDriveHidesAndRestores()
    {
        QTemporaryDir data, media;
        const QString r = media.path() + "/drive";
        AppSettings settings;
        settings.setRoots({});
        write(r, "Alien.1979.mkv", 'd');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int id = card(lib, "Alien").value("id").toInt();
        QVERIFY(id > 0);
        lib.setWatched("movie", id, true);

        QVERIFY(QDir().rename(r, media.path() + "/away"));
        scan(lib);
        QVERIFY(card(lib, "Alien").isEmpty());

        QVERIFY(QDir().rename(media.path() + "/away", r));
        scan(lib);
        const QVariantMap back = card(lib, "Alien");
        QCOMPARE(back.value("id").toInt(), id);
        QVERIFY(back.value("watched").toBool());
    }

    // The first scan brings nothing "new"; titles arriving later are new
    // until focused, and a show is new again when an episode arrives.
    void newTitlesUntilSeen()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Alien.1979.mkv", 'e');
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'f');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QVERIFY(!card(lib, "Alien").value("isNew").toBool());
        QVERIFY(!card(lib, "Lost").value("isNew").toBool());

        write(r, "Heat (1995)/Heat.1995.mkv", 'g');
        write(r, "Lost/Season 1/Lost.S01E02.mkv", 'h');
        scan(lib);
        const QVariantMap heat = card(lib, "Heat");
        QVERIFY(heat.value("isNew").toBool());
        QVERIFY(card(lib, "Lost").value("isNew").toBool());
        QVERIFY(!card(lib, "Alien").value("isNew").toBool());

        lib.markSeen("movie", heat.value("id").toInt());
        lib.markSeen("show", card(lib, "Lost").value("id").toInt());
        QVERIFY(!card(lib, "Heat").value("isNew").toBool());
        QVERIFY(!card(lib, "Lost").value("isNew").toBool());
    }

    // .nfo files and sidecar artwork are read off the UI thread after a scan:
    // their titles and posters still arrive, also for shows and episodes.
    void localMetadataApplied()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        settings.setTmdbKey(QString()); // local files only
        qunsetenv("VAATA_TMDB_KEY");
        write(r, "Films/Alien.1979.mkv", 'i');
        writeText(r, "Films/Alien.1979.nfo", "<movie><title>Alien (Director's Cut)</title><year>1979</year></movie>");
        writeText(r, "Films/Alien.1979-poster.jpg", "jpg");
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'j');
        writeText(r, "Lost/tvshow.nfo", "<tvshow><title>Lost (2004)</title></tvshow>");
        writeText(r, "Lost/Season 1/Lost.S01E01.nfo", "<episodedetails><title>Pilot</title></episodedetails>");
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QTRY_VERIFY_WITH_TIMEOUT(!card(lib, "Alien (Director's Cut)").isEmpty(), 5000);
        QVERIFY(QUrl(card(lib, "Alien (Director's Cut)").value("poster").toString()).path().endsWith("Alien.1979-poster.jpg"));
        QTRY_VERIFY_WITH_TIMEOUT(!card(lib, "Lost (2004)").isEmpty(), 5000);
        const int show = card(lib, "Lost (2004)").value("id").toInt();
        const QVariantMap ep
            = lib.details("show", show).value("seasons").toList().value(0).toMap().value("episodes").toList().value(0).toMap();
        QCOMPARE(ep.value("episodeTitle").toString(), QStringLiteral("Pilot"));
    }

    // Stats tell a title played to the end from one marked as watched, and
    // count only time actually played.
    void statsTellPlayedFromMarked()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Alien.1979.mkv", 'j');
        write(r, "Heat.1995.mkv", 'k');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int alien = card(lib, "Alien").value("id").toInt();
        const int heat = card(lib, "Heat").value("id").toInt();
        lib.setWatched("movie", heat, true); // marked by hand
        lib.recordSession(alien, 5400, true); // played...
        lib.saveProgress(alien, 6900, 7000); // ...to the end
        lib.recordSession(alien, 10, false); // a peek: not counted

        const QVariantMap s = lib.stats();
        QCOMPARE(s.value("moviesPlayed").toInt(), 1);
        QCOMPARE(s.value("moviesMarked").toInt(), 1);
        QCOMPARE(s.value("sessions").toInt(), 1);
        QCOMPARE(s.value("hours").toDouble(), 1.5);

        // Unmarking clears how it was watched.
        lib.setWatched("movie", heat, false);
        QCOMPARE(lib.stats().value("moviesMarked").toInt(), 0);
    }

    // A watched movie rewatched and left halfway: it leads the featured row,
    // resumes where it was left, and stays watched.
    void rewatchResumesAndStaysWatched()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Alien.1979.mkv", 'l');
        write(r, "Heat.1995.mkv", 'm');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int alien = card(lib, "Alien").value("id").toInt();
        lib.setWatched("movie", alien, true);
        QVERIFY(lib.featured(10).isEmpty() || lib.featured(10).value(0).toMap().value("id").toInt() != alien);

        lib.saveProgress(alien, 1200, 7000); // rewatching, left at 20 min
        const QVariantMap first = lib.featured(10).value(0).toMap();
        QCOMPARE(first.value("id").toInt(), alien);
        QVERIFY(first.value("resume").toBool());
        QCOMPARE(lib.playInfo(alien).value("position").toDouble(), 1200.0);
        QVERIFY(lib.details("movie", alien).value("resume").toBool());
        QVERIFY(card(lib, "Alien").value("watched").toBool());
    }

    // Removed from featured: out of the row, a new arrival as well as one in progress, until it is played again.
    void removedFromFeaturedComesBackWhenPlayed()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Alien.1979.mkv", 'n');
        write(r, "Heat.1995.mkv", 'o');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int alien = card(lib, "Alien").value("id").toInt();
        const int heat = card(lib, "Heat").value("id").toInt();
        auto inRow = [&](int id) {
            for (const QVariant &v : lib.featured(10))
                if (v.toMap().value("id").toInt() == id)
                    return true;
            return false;
        };
        QVERIFY(inRow(alien) && inRow(heat));
        lib.saveProgress(alien, 1200, 7000);
        // Played earlier than the removal: last_played is in seconds, so wait for the next one.
        QTest::qWait(1100);
        lib.removeFromFeatured("movie", alien);
        lib.removeFromFeatured("movie", heat);
        QVERIFY(!inRow(alien));
        QVERIFY(!inRow(heat));
        QVERIFY(card(lib, "Alien").value("id").toInt() == alien); // still in the library
        QTest::qWait(1100);
        lib.saveProgress(alien, 1300, 7000);
        QVERIFY(inRow(alien));
        QVERIFY(!inRow(heat));
    }

    // A sound file is a video to the scanner by its name, and says its length: enough to be joined.
    static void writeSound(const QString &root, const QString &rel, int seconds)
    {
        const quint32 rate = 8000, size = rate * quint32(seconds);
        QByteArray wav;
        QDataStream s(&wav, QIODevice::WriteOnly);
        s.setByteOrder(QDataStream::LittleEndian);
        s.writeRawData("RIFF", 4);
        s << quint32(36 + size);
        s.writeRawData("WAVEfmt ", 8);
        s << quint32(16) << quint16(1) << quint16(1) << rate << rate << quint16(1) << quint16(8);
        s.writeRawData("data", 4);
        s << size;
        wav.append(qsizetype(size), char(-128));
        QVERIFY(QDir(root).mkpath(QFileInfo(rel).path()));
        QFile f(QDir(root).filePath(rel));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(wav);
    }

    // Joined, a film split over files is one video: one place to resume from, nothing before or after it.
    void filmInPartsPlaysAsOne()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setJoinParts(true);
        settings.setRoots({});
        settings.setExcludedPaths({});
        writeSound(r, "Seven Samurai (1954)/Seven.Samurai.1954.CD1.avi", 100);
        writeSound(r, "Seven Samurai (1954)/Seven.Samurai.1954.CD2.avi", 200);
        settings.addRoot(r, "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int film = card(lib, "Seven Samurai").value("id").toInt();
        QVERIFY(lib.details("movie", film).value("parts").toList().isEmpty()); // no tiles
        QCOMPARE(lib.playInfo(film).value("nextId").toInt(), -1);
        QVERIFY(lib.playInfo(film).value("joined").toBool());
        QVERIFY(!lib.playInfo(film).contains("part"));
        QCOMPARE(card(lib, "Seven Samurai").value("subtitle").toString(), QStringLiteral("1954"));

        QSignalSpy ready(&lib, &Library::joinedReady);
        auto join = [&]() {
            ready.clear();
            lib.requestJoined(film);
            return ready.wait(5000) ? ready.first().at(1).toMap() : QVariantMap();
        };
        QVariantMap j = join();
        QVERIFY(j.value("url").toString().startsWith("edl://"));
        const QVariantList files = j.value("files").toList();
        QCOMPARE(files.size(), 2);
        QCOMPARE(files.at(0).toMap().value("id").toInt(), film);
        QCOMPARE(files.at(1).toMap().value("start").toDouble(), 100.0);
        QVERIFY(files.at(1).toMap().value("path").toString().endsWith("CD2.avi"));

        // Into the second file: the place counts from the start of the film, on its page and when it is opened again.
        lib.saveProgress(film, 150, 300);
        QCOMPARE(lib.playInfo(film).value("position").toDouble(), 150.0);
        QCOMPARE(lib.playInfo(film).value("duration").toDouble(), 300.0);
        QCOMPARE(lib.details("movie", film).value("playId").toInt(), film);
        QCOMPARE(lib.details("movie", film).value("position").toDouble(), 150.0);
        QVERIFY(lib.details("movie", film).value("resume").toBool());
        QCOMPARE(join().value("position").toDouble(), 150.0);
        QVERIFY(!card(lib, "Seven Samurai").value("watched").toBool());

        // Back into the first file, also just after its start; then to the end.
        lib.saveProgress(film, 40, 300);
        QCOMPARE(lib.playInfo(film).value("position").toDouble(), 40.0);
        lib.saveProgress(film, 5, 300);
        QCOMPARE(lib.playInfo(film).value("position").toDouble(), 0.0);
        QVERIFY(lib.saveProgress(film, 290, 300));
        QVERIFY(card(lib, "Seven Samurai").value("watched").toBool());
        QCOMPARE(lib.playInfo(film).value("position").toDouble(), 0.0);

        // Watched again from the start: still a watched film.
        lib.saveProgress(film, 150, 300);
        QVERIFY(card(lib, "Seven Samurai").value("watched").toBool());
        QCOMPARE(lib.playInfo(film).value("position").toDouble(), 150.0);

        // One file gone: the other plays, instead of nothing.
        QVERIFY(QFile::remove(QDir(r).filePath("Seven Samurai (1954)/Seven.Samurai.1954.CD1.avi")));
        QCOMPARE(join().value("files").toList().size(), 1);

        // Switched off: separate parts again, each with its own place.
        settings.setJoinParts(false);
        QVERIFY(card(lib, "Seven Samurai").value("subtitle").toString().contains("2 parts"));
        QCOMPARE(lib.details("movie", film).value("parts").toList().size(), 2);
        QVERIFY(!lib.playInfo(film).contains("joined"));
        lib.saveProgress(film, 60, 100);
        QCOMPARE(lib.playInfo(film).value("position").toDouble(), 60.0);
    }

    // A disc's files can't be joined, so its parts stay apart.
    void discPartsStayApart()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setJoinParts(true);
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Seven Samurai (1954)/Seven.Samurai.1954.CD1.iso", 'p');
        write(r, "Seven Samurai (1954)/Seven.Samurai.1954.CD2.iso", 'q');
        settings.addRoot(r, "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int film = card(lib, "Seven Samurai").value("id").toInt();
        QCOMPARE(lib.details("movie", film).value("parts").toList().size(), 2);
        QVERIFY(lib.playInfo(film).value("nextId").toInt() > 0);
    }

    // A film split over files is one card; its parts play in order; parts
    // of different films (other TMDB ids) would stay apart.
    void filmInPartsIsOneTitle()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setJoinParts(false);
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Seven Samurai (1954)/Seven.Samurai.1954.CD1.avi", 'p');
        write(r, "Seven Samurai (1954)/Seven.Samurai.1954.CD2.avi", 'q');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QCOMPARE(lib.browseGrid("movies", {}).size(), 1);
        const QVariantMap film = card(lib, "Seven Samurai");
        QCOMPARE(film.value("parts").toInt(), 2);
        const int first = film.value("id").toInt();
        const QVariantList parts = lib.details("movie", first).value("parts").toList();
        QCOMPARE(parts.size(), 2);
        const int second = parts.value(1).toMap().value("id").toInt();
        QCOMPARE(lib.playInfo(first).value("nextId").toInt(), second);
        QCOMPARE(lib.playInfo(second).value("nextId").toInt(), -1);
        QCOMPARE(lib.playInfo(first).value("prevId").toInt(), -1);
        QCOMPARE(lib.playInfo(second).value("prevId").toInt(), first);

        // Part 1 done, part 2 half way: three quarters, resume in part 2.
        lib.saveProgress(first, 7000, 7000);
        lib.saveProgress(second, 3000, 6000);
        QCOMPARE(card(lib, "Seven Samurai").value("progress").toDouble(), 0.75);
        QCOMPARE(lib.details("movie", first).value("playId").toInt(), second);
        lib.setWatched("movie", first, true);
        QVERIFY(card(lib, "Seven Samurai").value("watched").toBool());
    }

    // Previous and next walk the same list: across seasons, past a missing
    // file, and a special (season 0) has neither.
    void episodesNeighbours()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Show/Season 1/Show.S01E01.mkv", 'a');
        write(r, "Show/Season 1/Show.S01E02.mkv", 'b');
        write(r, "Show/Season 2/Show.S02E01.mkv", 'c');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        // Episode ids in order, found through next from the first one.
        const QVariantMap show = card(lib, "Show");
        QVERIFY(!show.isEmpty());
        const int first = lib.details("show", show.value("id").toInt()).value("playId").toInt();
        QVERIFY(first > 0);
        QCOMPARE(lib.prevEpisode(first), -1);
        const int second = lib.nextEpisode(first);
        const int third = lib.nextEpisode(second);
        QVERIFY(second > 0 && third > 0);
        QCOMPARE(lib.nextEpisode(third), -1);
        QCOMPARE(lib.prevEpisode(third), second);
        QCOMPARE(lib.prevEpisode(second), first);
        QCOMPARE(lib.playInfo(third).value("prevId").toInt(), second);
    }

    // Cached files: one a title uses stays, one nobody uses goes; a missing
    // poster without a saved TMDB path is dropped and its title refreshed
    // soon; a missing video still is taken again.
    void cacheUpkeep()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995).mkv", 'h');
        settings.addRoot(media.path(), "auto");
        const QString cache = data.path() + "/cache", images = cache + "/images", frames = cache + "/frames";
        {
            Library lib(&settings, data.path() + "/data", cache);
            scan(lib);
        }
        QDir().mkpath(images);
        const QDateTime old = QDateTime::currentDateTime().addDays(-1);
        auto file = [&old](const QString &path) {
            QFile f(path);
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write("x");
            f.close();
            QVERIFY(f.open(QIODevice::ReadWrite));
            QVERIFY(f.setFileTime(old, QFileDevice::FileModificationTime));
        };
        file(images + "/used.img");
        file(images + "/orphan.img");
        file(frames + "/99.jpg");
        {
            Database db;
            QVERIFY(db.open(data.path() + "/data/library.sqlite"));
            db.write("UPDATE items SET fanart=?, poster=?, frame=?, refreshed_at=123",
                     {images + "/used.img", images + "/gone.img", frames + "/gone.jpg"});
        }
        {
            Library lib(&settings, data.path() + "/data", cache);
            lib.repairImages();
            lib.cleanCache(); // sweeps in a worker thread, then measures what's left
            QTRY_VERIFY_WITH_TIMEOUT(lib.cacheBytes() > 0, 5000);
        }
        QVERIFY(QFile::exists(images + "/used.img"));
        QVERIFY(!QFile::exists(images + "/orphan.img"));
        QVERIFY(!QFile::exists(frames + "/99.jpg"));
        Database db;
        QVERIFY(db.open(data.path() + "/data/library.sqlite"));
        const QVariantMap r = db.row("SELECT poster, frame, refreshed_at FROM items");
        QVERIFY(r.value("poster").isNull());
        QVERIFY(r.value("frame").isNull());
        QCOMPARE(r.value("refreshed_at").toInt(), 0);
    }

    // Movies that are really episodes become one series, and stay one.
    void moviesToShowStays()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Planet Earth (2006)/From Pole to Pole (2006).mkv", 'a');
        write(r, "Planet Earth (2006)/Mountains (2006).mkv", 'b');
        write(r, "Heat (1995).mkv", 'c');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QCOMPARE(lib.browseGrid("movies", {}).size(), 3);
        const int showId = lib.convertToShow(card(lib, "Planet Earth").value("id").toInt(), 0);
        QVERIFY(showId > 0);
        scan(lib);
        QCOMPARE(lib.browseGrid("movies", {}).size(), 1); // Heat, at the top level, stays a film
        QCOMPARE(lib.browseGrid("shows", {}).size(), 1);
        QCOMPARE(lib.details("show", showId).value("seasons").toList().value(0).toMap().value("episodes").toList().size(), 2);
    }

    // A "show" that is really a movie becomes movies, keeps its watch state,
    // and a rescan doesn't make it a show again.
    void showToMoviesStays()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Mirror/Mirror.S01E01.mkv", 'n');
        write(r, "Mirror/Mirror.S01E02.mkv", 'o');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int show = card(lib, "Mirror").value("id").toInt();
        QCOMPARE(card(lib, "Mirror").value("type").toString(), QStringLiteral("show"));
        lib.setWatched("show", show, true);

        const QVariantList ids = lib.convertToMovies(show);
        QCOMPARE(ids.size(), 2);
        scan(lib);
        const QVariantList movies = lib.browseGrid("movies", {});
        QCOMPARE(movies.size(), 2);
        QVERIFY(movies.value(0).toMap().value("watched").toBool());
        QVERIFY(lib.browseGrid("shows", {}).isEmpty());
    }

    // Before playing: the file is there, or it's gone (moved or renamed).
    void fileStateBeforePlaying()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Alien.1979.mkv", 'i');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int id = card(lib, "Alien").value("id").toInt();
        QCOMPARE(lib.fileState(id).value("state").toString(), QStringLiteral("ok"));
        QVERIFY(QFile::remove(r + "/Alien.1979.mkv"));
        QCOMPARE(lib.fileState(id).value("state").toString(), QStringLiteral("missing"));
        QCOMPARE(Library::driveRoot("/run/media/deck/SanDisk/Movies/a.mkv"), QStringLiteral("/run/media/deck/SanDisk"));
        QVERIFY(Library::driveRoot("/home/deck/Movies/a.mkv").isEmpty());
    }

    // An unmounted network share leaves its mount point behind as an empty folder: that is as away as an unplugged drive.
    void emptyMountPointIsAway()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        QVERIFY(Library::driveAway(dir.path() + "/gone"));
        QVERIFY(Library::driveAway(dir.path()));
        QVERIFY(QFile(dir.path() + "/Alien.mkv").open(QIODevice::WriteOnly));
        QVERIFY(!Library::driveAway(dir.path()));
    }

    void deletingShowInSharedFolderKeepsOtherFiles()
    {
        // Loose episodes in "Downloads" next to a movie: removing the show
        // must list (and delete) only its own files, never the folder.
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Downloads/Lost.S01E01.mkv", 'e');
        write(r, "Downloads/Lost.S01E02.mkv", 'f');
        write(r, "Downloads/Heat.1995.mkv", 'g');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        // The show takes the folder's name here: that folder is what must survive.
        const int show = card(lib, "Downloads").value("id").toInt();
        QVERIFY(show > 0);
        const QStringList paths = lib.removalInfo("show", show).value("paths").toStringList();
        QCOMPARE(paths.size(), 2);
        for (const QString &p : paths)
            QVERIFY2(p.endsWith(".mkv") && p.contains("Lost.S01E0"), qPrintable(p));

        QVERIFY(lib.removeTitle("show", show, true, paths));
        QVERIFY(QFileInfo::exists(QDir(r).filePath("Downloads/Heat.1995.mkv")));
        QVERIFY(!QFileInfo::exists(QDir(r).filePath("Downloads/Lost.S01E01.mkv")));
    }

    void showInOwnFolderIsRemovedWithIt()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'h');
        write(r, "Lost/Season 1/Lost.S01E02.mkv", 'i');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int show = card(lib, "Lost").value("id").toInt();
        const QStringList paths = lib.removalInfo("show", show).value("paths").toStringList();
        QCOMPARE(paths, QStringList{QDir::cleanPath(QDir(r).filePath("Lost"))});
    }

    void failedDeleteKeepsTitle()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Films/Alien.1979.mkv", 'j');
        write(r, "Films/Up.2009.mkv", 'k');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int id = card(lib, "Alien").value("id").toInt();
        lib.setWatched("movie", id, true);
        const QString dir = QDir(r).filePath("Films");
        QFile::setPermissions(dir, QFile::ReadOwner | QFile::ExeOwner); // read-only folder
        if (QFile(QDir(dir).filePath("probe")).open(QIODevice::WriteOnly))
            QSKIP("running as root: permissions are not enforced");
        const bool removed = lib.removeTitle("movie", id, true, lib.removalInfo("movie", id).value("paths").toStringList());
        QFile::setPermissions(dir, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        QVERIFY(!removed);
        QVERIFY(QFileInfo::exists(QDir(dir).filePath("Alien.1979.mkv")));
        QVERIFY(lib.details("movie", id).value("watched").toBool());
    }

    void upgradesOldDatabase()
    {
        // A version 4 database (before logos, trailers and hashes) is
        // upgraded in place and keeps its data.
        QTemporaryDir data;
        QDir().mkpath(data.path() + "/data");
        {
            QSqlDatabase db = QSqlDatabase::addDatabase("QSQLITE", "old");
            db.setDatabaseName(data.path() + "/data/library.sqlite");
            QVERIFY(db.open());
            QSqlQuery q(db);
            QVERIFY(
                q.exec("CREATE TABLE items(id INTEGER PRIMARY KEY, path TEXT UNIQUE NOT NULL, kind TEXT NOT NULL, "
                       "show_id INT DEFAULT 0, season INT DEFAULT 0, episode INT DEFAULT 0, episode_end INT DEFAULT -1, "
                       "guess_title TEXT, guess_year INT, title TEXT, sort_title TEXT, year INT, overview TEXT, "
                       "poster TEXT, fanart TEXT, still TEXT, tmdb_id INT DEFAULT 0, runtime INT DEFAULT 0, "
                       "rating REAL DEFAULT 0, genres TEXT, air_date TEXT, size INT DEFAULT 0, mtime INT DEFAULT 0, "
                       "added_at INT DEFAULT 0, meta_state INT DEFAULT 0, locked INT DEFAULT 0, missing INT DEFAULT 0, "
                       "favorite INT DEFAULT 0, watched INT DEFAULT 0, position REAL DEFAULT 0, duration REAL DEFAULT 0, "
                       "last_played INT DEFAULT 0, play_count INT DEFAULT 0, sub_delay REAL DEFAULT 0, sid TEXT, aid TEXT, "
                       "sub_file TEXT, category TEXT DEFAULT '', hidden INT DEFAULT 0, art_locked INT DEFAULT 0, frame TEXT)"));
            QVERIFY(q.exec("INSERT INTO items(path, kind, guess_title, watched) VALUES('/gone/Alien.mkv', 'movie', 'Alien', 1)"));
            QVERIFY(q.exec("PRAGMA user_version = 4"));
            db.close();
        }
        QSqlDatabase::removeDatabase("old");
        Database db;
        QVERIFY(db.open(data.path() + "/data/library.sqlite"));
        QCOMPARE(db.scalar("PRAGMA user_version").toInt(), Database::kVersion);
        // v10's indexes, and SQLite uses them for the queries they're for.
        QCOMPARE(db.scalar("SELECT COUNT(*) FROM sqlite_master WHERE type='index' AND name IN "
                           "('items_unhashed', 'items_no_still', 'items_resume', 'items_missing')")
                     .toInt(),
                 4);
        QVERIFY(db.rows("EXPLAIN QUERY PLAN SELECT path FROM items WHERE missing=1")
                    .value(0)
                    .toMap()
                    .value("detail")
                    .toString()
                    .contains("items_missing"));
        // Watched before stats existed, never played in the app: marked.
        QCOMPARE(db.scalar("SELECT watched_via FROM items WHERE guess_title='Alien'").toString(), QStringLiteral("mark"));
        QCOMPARE(db.scalar("SELECT new_since FROM items WHERE guess_title='Alien'").toInt(), 0);
        QCOMPARE(db.scalar("SELECT watched FROM items WHERE guess_title='Alien'").toInt(), 1);
        QVERIFY(db.scalar("SELECT COUNT(fhash) + COUNT(logo) + COUNT(extras) FROM items").isValid());
    }

    // A new episode in a season folder that is already known shows up by itself.
    void newEpisodeIsNoticed()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "TV/Lost/Season 1/Lost.S01E01.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        // Through the library's own connection (see namePoster).
        const auto known = [] {
            QSqlQuery q(QStringLiteral("SELECT COUNT(*) FROM items"), QSqlDatabase::database(QStringLiteral("vaata")));
            return q.next() ? q.value(0).toInt() : -1;
        };
        QCOMPARE(known(), 1);
        write(media.path(), "TV/Lost/Season 1/Lost.S01E02.mkv", 'b');
        QTRY_COMPARE_WITH_TIMEOUT(known(), 2, 15000);
    }

    // One episode over two files: both listed, played one after the other, then the next episode.
    void episodeHalvesFollowEachOther()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Lost/Lost.S01E01a.mkv", 'a');
        write(media.path(), "Lost/Lost.S01E01b.mkv", 'b');
        write(media.path(), "Lost/Lost.S01E02.mkv", 'c');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const auto id = [](const QString &file) {
            QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
            q.exec("SELECT id FROM items WHERE path LIKE '%" + file + "'");
            return q.next() ? q.value(0).toInt() : 0;
        };
        const int a = id("E01a.mkv"), b = id("E01b.mkv"), second = id("E02.mkv");
        QVERIFY(a && b && second);
        QCOMPARE(lib.nextEpisode(a), b);
        QCOMPARE(lib.nextEpisode(b), second);
        QCOMPARE(lib.prevEpisode(second), b);
        QCOMPARE(lib.prevEpisode(b), a);
        QCOMPARE(lib.playInfo(b).value("code").toString(), QString("S1:E1b"));

        // Taken for a film by an earlier version, with that film's title: an episode again, without it.
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec(QStringLiteral("UPDATE items SET kind='movie', show_id=0, title='Wrong', tmdb_id=9, meta_state=1 "
                                      "WHERE id=%1")
                           .arg(second)));
        scan(lib);
        QVERIFY(q.exec(QStringLiteral("SELECT kind, COALESCE(title, ''), tmdb_id FROM items WHERE id=%1").arg(second))
                && q.next());
        QCOMPARE(q.value(0).toString(), QString("episode"));
        QCOMPARE(q.value(1).toString(), QString());
        QCOMPARE(q.value(2).toInt(), 0);
    }

    // A film in CD1/ and CD2/ is one film, and deleting it takes both, but never a folder above the library's.
    void filmInDiscFolders()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/CD1/a.avi", 'a');
        write(media.path(), "Heat (1995)/CD2/b.avi", 'b');
        write(media.path(), "Heat (1995)/Heat (1995)-trailer.mkv", 'c');
        write(media.path(), "Other/CD1/Alien.1979.mkv", 'd');
        settings.addRoot(media.path(), "auto");
        settings.addRoot(media.path() + "/Other/CD1", "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const QVariantMap heat = card(lib, "Heat");
        QCOMPARE(heat.value("parts").toInt(), 2);
        QCOMPARE(lib.removalInfo("movie", heat.value("id").toInt()).value("paths").toStringList(),
                 QStringList{media.path() + "/Heat (1995)"});
        QCOMPARE(lib.removalInfo("movie", card(lib, "Alien").value("id").toInt()).value("paths").toStringList(),
                 QStringList{media.path() + "/Other/CD1/Alien.1979.mkv"});
    }

    // A library read by an earlier version: the "TV Shows" folder was one show, and "03.mkv" was episode 1.
    void misreadFoldersAreCorrected()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "TV Shows/Fargo.S01E02.mkv", 'a');
        write(r, "TV Shows/Lost/Season 1/03.mkv", 'b');
        write(r, "Movies/Birthday.mkv", 'c');
        settings.addRoot(r, "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        const auto run = [&q](const QString &sql) { return q.exec(sql) && (!q.isSelect() || q.next()); };
        QVERIFY(run("UPDATE shows SET key='" + r + "/TV Shows', dir='" + r
                    + "/TV Shows', guess_title='TV Shows', title='Wrong', tmdb_id=9, meta_state=1 WHERE guess_title='Fargo'"));
        QVERIFY(run("UPDATE items SET title='Wrong', meta_state=1 WHERE path LIKE '%Fargo%'"));
        QVERIFY(run("UPDATE items SET title='Pilot', episode=1, meta_state=1, watched=1 WHERE path LIKE '%03.mkv'"));
        scan(lib);
        QVERIFY(run("SELECT s.guess_title, COALESCE(s.title, ''), COALESCE(i.title, '') FROM items i JOIN shows s ON "
                    "s.id=i.show_id WHERE i.path LIKE '%Fargo%'"));
        QCOMPARE(q.value(0).toString(), QString("Fargo"));
        QCOMPARE(q.value(1).toString(), QString());
        QCOMPARE(q.value(2).toString(), QString());
        QVERIFY(run("SELECT episode, COALESCE(title, ''), watched FROM items WHERE path LIKE '%03.mkv'"));
        QCOMPARE(q.value(0).toInt(), 3);
        QCOMPARE(q.value(1).toString(), QString());
        QCOMPARE(q.value(2).toInt(), 1);
        // In "Movies" it stays a movie without a match, and deleting it leaves the folder.
        const QVariantMap c = card(lib, "Birthday");
        QCOMPARE(c.value("section").toString(), QString("movies"));
        QCOMPARE(lib.removalInfo("movie", c.value("id").toInt()).value("paths").toStringList(),
                 QStringList{r + "/Movies/Birthday.mkv"});
    }

    // A show left half a year ago is no longer suggested, but a new episode brings it back.
    void abandonedShowLeavesNextUp()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Lost/Lost.S01E01.mkv", 'a');
        write(media.path(), "Lost/Lost.S01E02.mkv", 'b');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        const auto playedDaysAgo = [&](int days) {
            // Long in the library, so it is not in the row as recently added.
            QVERIFY(q.exec("UPDATE shows SET added_at=1, new_since=0"));
            QVERIFY(q.exec("UPDATE items SET added_at=1, new_since=0"));
            QVERIFY(q.exec(QStringLiteral("UPDATE items SET watched=1, last_played=%1 WHERE episode=1")
                               .arg(QDateTime::currentSecsSinceEpoch() - days * 86400LL)));
        };
        const auto suggested = [&lib] {
            for (const QVariant &v : lib.featured(10))
                if (v.toMap().value("resume").toBool())
                    return true;
            return false;
        };
        playedDaysAgo(150);
        QVERIFY(suggested());
        playedDaysAgo(200);
        QVERIFY(!suggested());
        write(media.path(), "Lost/Lost.S01E03.mkv", 'c');
        scan(lib);
        QVERIFY(!lib.featured(10).isEmpty());
    }

    // The screensaver: never a hidden title's.
    void screenSaverBackdrops()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        for (const char *f : {"Heat.1995.mkv", "Alien.1979.mkv", "Brazil.1985.mkv", "Lost/Lost.S01E01.mkv"})
            write(media.path(), f, f[0]);
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QVERIFY(lib.screenSaverBackdrops(10).isEmpty());
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec("UPDATE items SET fanart_path='/x.jpg' WHERE guess_title IN ('Heat', 'Alien')"));
        QVERIFY(q.exec("UPDATE items SET hidden=1 WHERE guess_title='Alien'"));
        QVERIFY(q.exec("UPDATE shows SET fanart_path='/y.jpg'"));
        QStringList found = lib.screenSaverBackdrops(10);
        found.sort();
        QCOMPARE(found.size(), 2);
        QVERIFY(found.at(0).contains("/x.jpg"));
        QVERIFY(found.at(1).contains("/y.jpg"));
        QCOMPARE(lib.screenSaverBackdrops(1).size(), 1);
    }

    // Refresh all titles leaves what was kept by hand: a clip put in Other stays a clip under its own name.
    void refreshAllKeepsClipsInOther()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Birthday party.mp4", 'b');
        write(media.path(), "Heat.1995.mkv", 'h');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int clip = card(lib, "Birthday party").value("id").toInt();
        lib.unmatchMovie(clip);
        lib.reidentifyAll();
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec(QStringLiteral("SELECT title, category, locked, meta_state, tmdb_id FROM items WHERE id=%1").arg(clip)));
        QVERIFY(q.next());
        QCOMPARE(q.value(0).toString(), QStringLiteral("Birthday party"));
        QCOMPARE(q.value(1).toString(), QStringLiteral("other"));
        QCOMPARE(q.value(2).toInt(), 1);
        QCOMPARE(q.value(3).toInt(), 1); // done: no lookup
        QCOMPARE(q.value(4).toInt(), 0);
        // The film is looked up again.
        QVERIFY(q.exec("SELECT meta_state FROM items WHERE guess_title='Heat'"));
        QVERIFY(q.next());
        QVERIFY(q.value(0).toInt() != 1);
    }

    // The artwork screen offers the picture next to the video, and a picture the user chooses is copied in, scaled down
    // to what the app shows, kept as the only one of its kind and used.
    // A show with no folder of its own: Choose a file starts at its episodes' folder, not at the places list.
    void artworkFolderOfLooseShow()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "TV/Pack.S01/Severance.S01E01.mkv", 's');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec("UPDATE shows SET dir=NULL"));
        QVERIFY(q.exec("SELECT id FROM items WHERE kind='episode'"));
        QVERIFY(q.next());
        QSignalSpy options(&lib, &Library::artworkOptionsReady);
        lib.artworkOptions("episode", q.value(0).toInt());
        QVERIFY(options.wait());
        QCOMPARE(options.takeFirst().at(0).toMap().value("folder").toString(), media.path() + "/TV/Pack.S01");
    }

    // An episode's still: its -thumb.jpg is offered, a file the user picks is used and survives a rescan, and Use
    // default brings the thumbnail back.
    void episodeStillOfYourOwn()
    {
        QTemporaryDir data, media, elsewhere;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "TV/Severance/Severance.S01E01.mkv", 's');
        const QString thumb = media.path() + "/TV/Severance/Severance.S01E01-thumb.jpg";
        QVERIFY(QImage(64, 36, QImage::Format_RGB32).save(thumb));
        QVERIFY(QImage(1280, 720, QImage::Format_RGB32).save(elsewhere.path() + "/mine.png"));
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec("SELECT id FROM items WHERE kind='episode'"));
        QVERIFY(q.next());
        const int id = q.value(0).toInt();

        QSignalSpy options(&lib, &Library::artworkOptionsReady);
        lib.artworkOptions("still", id);
        QVERIFY(options.wait());
        const QVariantMap o = options.takeFirst().at(0).toMap();
        QCOMPARE(o.value("folderBackdrop").toMap().value("path").toString(), thumb);
        QCOMPARE(o.value("currentBackdrop").toString(), thumb); // in use, also with no TMDB to ask
        QVERIFY(!o.contains("folderPoster"));

        QSignalSpy imported(&lib, &Library::artworkImported);
        lib.importArtwork("still", id, "fanart", elsewhere.path() + "/mine.png");
        QVERIFY(imported.wait());
        auto still = [&]() {
            [&]() { QVERIFY(q.exec(QStringLiteral("SELECT still, art_locked FROM items WHERE id=%1").arg(id)) && q.next()); }();
            return std::pair{q.value(0).toString(), q.value(1).toInt()};
        };
        QVERIFY2(still().first.contains("/data/artwork/items-" + QString::number(id) + "-still-"), qPrintable(still().first));
        QCOMPARE(still().second & 4, 4);
        scan(lib);
        QVERIFY(still().first.contains("-still-"));

        // None: the episode's card has no still and no frame for it, and says so.
        lib.setArtwork("still", id, "fanart", "");
        const QVariantMap card
            = lib.details("episode", id).value("seasons").toList().first().toMap().value("episodes").toList().first().toMap();
        QCOMPARE(card.value("none").toInt() & 4, 4);
        QVERIFY2(card.value("still").toString().isEmpty(), qPrintable(card.value("still").toString()));
        QVERIFY(!card.value("framePending").toBool());

        QSignalSpy reset(&lib, &Library::artworkReset);
        lib.resetArtwork("still", id);
        QVERIFY(reset.wait());
        QCOMPARE(still().first, thumb);
        QCOMPARE(still().second & 4, 0);
        QCOMPARE(QDir(data.path() + "/data/artwork").entryList(QDir::Files).size(), 0);
    }

    void artworkFilesOfYourOwn()
    {
        QTemporaryDir data, media, elsewhere;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'h');
        QVERIFY(QImage(60, 90, QImage::Format_RGB32).save(media.path() + "/Heat (1995)/poster.jpg"));
        QImage wide(4000, 2000, QImage::Format_ARGB32);
        wide.fill(Qt::transparent);
        QVERIFY(wide.save(elsewhere.path() + "/wide.png"));
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int id = card(lib, "Heat").value("id").toInt();

        QSignalSpy options(&lib, &Library::artworkOptionsReady);
        lib.artworkOptions("movie", id);
        QVERIFY(options.wait());
        QVariantMap o = options.takeFirst().at(0).toMap();
        QVERIFY(!o.contains("error")); // not identified: no TMDB pictures and no error, the folder's still there
        QCOMPARE(o.value("folder").toString(), media.path() + "/Heat (1995)");
        QCOMPARE(o.value("folderPoster").toMap().value("path").toString(), media.path() + "/Heat (1995)/poster.jpg");
        QCOMPARE(o.value("folderPoster").toMap().value("width").toInt(), 60);
        QVERIFY(o.value("ownBackdrop").toMap().isEmpty());

        QSignalSpy imported(&lib, &Library::artworkImported);
        for (int i = 0; i < 2; ++i) {
            lib.importArtwork("movie", id, "fanart", elsewhere.path() + "/wide.png");
            QVERIFY(imported.wait());
            QCOMPARE(imported.takeFirst().at(1).toString(), QString());
            QTest::qWait(2); // a new name each time
        }
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec(QStringLiteral("SELECT fanart, art_locked FROM items WHERE id=%1").arg(id)));
        QVERIFY(q.next());
        const QString copy = q.value(0).toString();
        QVERIFY2(copy.startsWith(data.path() + "/data/artwork/"), qPrintable(copy));
        QCOMPARE(q.value(1).toInt() & 2, 2);
        QCOMPARE(QImage(copy).size(), QSize(3840, 1920));
        QCOMPARE(QDir(data.path() + "/data/artwork").entryList(QDir::Files).size(), 1);

        lib.artworkOptions("movie", id);
        QVERIFY(options.wait());
        QCOMPARE(options.takeFirst().at(0).toMap().value("ownBackdrop").toMap().value("path").toString(), copy);

        // Use default takes the user's copy away and brings the folder's picture back, keeping the match.
        QVERIFY(
            q.exec(QStringLiteral("UPDATE items SET tmdb_id=949, poster='/elsewhere.jpg', art_locked=3 WHERE id=%1").arg(id)));
        QSignalSpy reset(&lib, &Library::artworkReset);
        lib.resetArtwork("movie", id);
        QVERIFY(reset.wait());
        QCOMPARE(QDir(data.path() + "/data/artwork").entryList(QDir::Files).size(), 0);
        QVERIFY(q.exec(QStringLiteral("SELECT tmdb_id, poster, fanart, art_locked FROM items WHERE id=%1").arg(id)));
        QVERIFY(q.next());
        QCOMPARE(q.value(0).toInt(), 949);
        QCOMPARE(q.value(1).toString(), media.path() + "/Heat (1995)/poster.jpg");
        QVERIFY(q.value(2).isNull());
        QCOMPARE(q.value(3).toInt(), 0);

        lib.importArtwork("movie", id, "poster", elsewhere.path() + "/missing.png");
        QVERIFY(imported.wait());
        QVERIFY(!imported.takeFirst().at(1).toString().isEmpty());
    }

    // A cover file goes with its title, but not while another title still shows it.
    void ownCoversOutliveNothingThatUsesThem()
    {
        QTemporaryDir data, media, elsewhere;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat (1995)/Heat.1995.mkv", 'h');
        write(media.path(), "Ronin (1998)/Ronin.1998.mkv", 'r');
        QImage pic(60, 90, QImage::Format_RGB32);
        QVERIFY(pic.save(elsewhere.path() + "/mine.png"));
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int heat = card(lib, "Heat").value("id").toInt(), ronin = card(lib, "Ronin").value("id").toInt();
        const QString art = data.path() + "/data/artwork";
        QDir().mkpath(art);
        const QString shared = QStringLiteral("%1/items-%2-poster-1.jpg").arg(art).arg(heat);
        QVERIFY(pic.save(shared, "JPG"));
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec(
            QStringLiteral("UPDATE items SET poster='%1', art_locked=1 WHERE id IN (%2, %3)").arg(shared).arg(heat).arg(ronin)));

        // A new cover for Heat: the old file stays, because Ronin shows it.
        QSignalSpy imported(&lib, &Library::artworkImported);
        lib.importArtwork("movie", heat, "poster", elsewhere.path() + "/mine.png");
        QVERIFY(imported.wait());
        QVERIFY(QFileInfo::exists(shared));
        QCOMPARE(QDir(art).entryList(QDir::Files).size(), 2);

        // Ronin goes: its id is free again, and no file of its may wait for it. Heat's covers stay.
        const QString own = QStringLiteral("%1/items-%2-poster-1.jpg").arg(art).arg(ronin);
        QVERIFY(pic.save(own, "JPG"));
        QVERIFY(lib.removeTitle("movie", ronin, true, lib.removalInfo("movie", ronin).value("paths").toStringList()));
        QVERIFY(!QFileInfo::exists(own));
        QCOMPARE(QDir(art).entryList(QDir::Files).size(), 2);
    }
};

QTEST_GUILESS_MAIN(TstLibrary)
#include "tst_library.moc"
