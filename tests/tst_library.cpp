#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>
#include <QUrl>
#include <memory>

#include "LibraryHelpers.h"
#include "Permissions.h"
#include "core/AppSettings.h"
#include "core/Database.h"
#include "core/Library.h"
#include "core/LibraryInternal.h"

namespace {
// A series whose second season can't be deleted when locked.
struct Series {
    QTemporaryDir data, media;
    AppSettings settings;
    std::unique_ptr<Library> lib;
    int show = 0;
    Series()
    {
        settings.setRoots({});
        settings.setExcludedPaths({});
        for (const char *f : {"Season 1/Dark.S01E01", "Season 1/Dark.S01E02", "Season 2/Dark.S02E01"})
            write(media.path(), QStringLiteral("Dark/%1.mkv").arg(QLatin1String(f)), f[14]);
        write(media.path(), "Heat (1995).mkv", 'h');
        settings.addRoot(media.path(), "auto");
        open();
        show = card(*lib, "Dark").value("id").toInt();
        lib->setSeasonWatched(show, 2, true);
    }
    ~Series() { settings.setRoots({}); }
    void open()
    {
        lib.reset();
        lib = std::make_unique<Library>(&settings, data.path() + "/data", data.path() + "/cache");
        scan(*lib);
    }
    void lock(bool on) const
    {
        QFile::Permissions p = QFile::ReadOwner | QFile::ExeOwner;
        QFile::setPermissions(media.filePath("Dark/Season 2"), on ? p : p | QFile::WriteOwner);
    }
    QStringList paths() const { return lib->removalInfo("show", show).value("paths").toStringList(); }
    int watched() const { return card(*lib, "Dark").value("watchedCount").toInt(); }
};
} // namespace

class TstLibrary : public QObject {
    Q_OBJECT
    QTemporaryDir m_images;

private slots:
    void initTestCase()
    {
        QStandardPaths::setTestModeEnabled(true);
        // Before anything builds an image URL.
        QVERIFY(m_images.isValid());
        writeText(m_images.path(), "w342/p.jpg", "POSTER");
        qputenv("VAATA_TMDB_IMAGE_BASE", QUrl::fromLocalFile(m_images.path()).toString().toUtf8());
    }

    void mountParentIsWhereTheDriveReturns()
    {
        QTemporaryDir base;
        const QString b = base.path();
        QVERIFY(QDir().mkpath(b + "/deck/Other"));
        const QStringList bases{b};
        QCOMPARE(LibraryInternal::mountParent(b + "/deck/Card/Movies", bases), b + "/deck");
        QCOMPARE(LibraryInternal::mountParent(b + "/deck/Card", bases), b + "/deck");
        QCOMPARE(LibraryInternal::mountParent(b + "/gone/Card/Movies", bases), b);
        QCOMPARE(LibraryInternal::mountParent(b + "/deck/Other", bases), QString());
        QCOMPARE(LibraryInternal::mountParent("/home/nobody/Movies", bases), QString());
        QCOMPARE(LibraryInternal::mountParent(b + "/../elsewhere", bases), QString());
    }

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
        const QVariantMap only{{"show", "favorites"}};
        const QVariantList tabs{QVariantMap{{"id", "f"}, {"opts", only}}, QVariantMap{{"id", "all"}}};
        QCOMPARE(lib.browseGrid("movies", only).size(), 0);
        lib.toggleFavorite("movie", heat);
        const QVariantList favorites = lib.browseGrid("movies", only);
        QCOMPARE(favorites.size(), 1);
        QCOMPARE(favorites.first().toMap().value("title").toString(), QStringLiteral("Heat"));
        QCOMPARE(lib.tabCounts("movies", tabs), (QVariantMap{{"f", 1}, {"all", 2}}));
        QCOMPARE(lib.tabCounts("shows", tabs), (QVariantMap{{"f", 0}, {"all", 0}}));
        lib.setHidden("movie", heat, true);
        QCOMPARE(lib.browseGrid("movies", only).size(), 0);
        QCOMPARE(lib.tabCounts("movies", tabs).value("f").toInt(), 0);
        lib.setHidden("movie", heat, false);
        lib.toggleFavorite("movie", heat);
        QCOMPARE(lib.browseGrid("movies", only).size(), 0);
    }

    void eachSectionHasItsOwnRow()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat.1995.mkv", 'a');
        write(media.path(), "Alien.1979.mkv", 'b');
        write(media.path(), "Lost/Season 1/Lost.S01E01.mkv", 'c');
        write(media.path(), "Lost/Season 1/Lost.S01E02.mkv", 'd');
        write(media.path(), "Dark/Season 1/Dark.S01E01.mkv", 'e');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const auto titles = [&lib](const QString &section, int max = 10) {
            QStringList out;
            for (const QVariant &v : lib.featured(max, section))
                out.append(v.toMap().value("title").toString());
            out.sort();
            return out;
        };
        QCOMPARE(titles("movies"), (QStringList{"Alien", "Heat"}));
        QCOMPARE(titles("shows"), (QStringList{"Dark", "Lost"}));
        QCOMPARE(titles("other"), QStringList());
        QCOMPARE(titles("all").size(), 4);

        const int episode = lib.details("show", card(lib, "Lost").value("id").toInt()).value("playId").toInt();
        lib.saveProgress(episode, 600, 2400);
        QCOMPARE(titles("movies"), (QStringList{"Alien", "Heat"}));
        QCOMPARE(titles("shows"), (QStringList{"Dark", "Lost"}));
        // Titles of another section must not use up the places of this one.
        QCOMPARE(titles("movies", 2).size(), 2);

        lib.setCategory("show", card(lib, "Lost").value("id").toInt(), "other");
        lib.setCategory("movie", card(lib, "Heat").value("id").toInt(), "other");
        QCOMPARE(titles("movies"), QStringList{"Alien"});
        QCOMPARE(titles("shows"), QStringList{"Dark"});
        QCOMPARE(titles("other"), (QStringList{"Heat", "Lost"}));
    }

    void ideasLeaveOutWhatIsThereOrUseless()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        const QStringList films{"Heat.1995", "Alien.1979", "Klaus.2019", "Seven.1995", "Fargo.1996"};
        for (int i = 0; i < films.size(); ++i)
            write(media.path(), films.at(i) + ".mkv", char('a' + i));
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec("UPDATE items SET runtime=100, genres='Drama'"));
        QVERIFY(q.exec("UPDATE items SET runtime=20 WHERE guess_title='Klaus'"));
        QVERIFY(q.exec("UPDATE items SET genres='Drama, Crime' WHERE guess_title IN ('Heat', 'Seven')"));
        QVERIFY(q.exec("UPDATE items SET genres='Drama, Horror' WHERE guess_title='Alien'"));
        lib.toggleFavorite("movie", card(lib, "Heat").value("id").toInt());
        const auto ideas = [&lib](const QVariantList &tabs) {
            QStringList out;
            for (const QVariant &v : lib.tabIdeas("movies", tabs)) {
                const QVariantMap opts = v.toMap().value("opts").toMap();
                const QVariant &first = opts.first();
                out.append(opts.firstKey() + ' '
                           + (first.typeId() == QMetaType::QVariantList ? first.toList().first() : first).toString() + ' '
                           + v.toMap().value("count").toString());
            }
            return out;
        };
        // Drama is on every title, Horror and under 90 minutes on one.
        QCOMPARE(ideas({}),
                 (QStringList{"show favorites 1", "show unwatched 5", "under 40 1", "genres Crime 2", "decades 1990 3"}));
        const QVariantMap crime{{"sort", "year"}, {"genres", QVariantList{"Crime"}}};
        QCOMPARE(ideas({QVariantMap{{"id", "all"}}, QVariantMap{{"id", "x"}, {"opts", crime}},
                        QVariantMap{{"id", "y"}, {"opts", QVariantMap{{"show", "unwatched"}}}}}),
                 (QStringList{"show favorites 1", "under 40 1", "decades 1990 3"}));
        QCOMPARE(lib.tabIdeas("shows", {}).size(), 0);
    }

    void aLengthTabTakesOnlyKnownLengths()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat.1995.mkv", 'a');
        write(media.path(), "Alien.1979.mkv", 'b');
        write(media.path(), "Klaus.2019.mkv", 'c');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec("UPDATE items SET runtime=0, duration=0"));
        QVERIFY(q.exec("UPDATE items SET runtime=90 WHERE guess_title='Heat'"));
        QVERIFY(q.exec("UPDATE items SET runtime=89 WHERE guess_title='Alien'"));
        lib.toggleFavorite("movie", card(lib, "Klaus").value("id").toInt());
        const QVariantList under = lib.browseGrid("movies", {{"under", 90}});
        QCOMPARE(under.size(), 1);
        QCOMPARE(under.first().toMap().value("title").toString(), QStringLiteral("Alien"));
        QCOMPARE(lib.browseGrid("movies", {{"under", 0}}).size(), 3);
    }

    void cropIsAnsweredForEveryRequest()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Heat.1995.mkv", 'a');
        settings.addRoot(r, "auto");

        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        const int heat = card(lib, "Heat").value("id").toInt();
        QSignalSpy spy(&lib, &Library::cropFound);
        lib.requestCrop(-1);
        lib.requestCrop(heat);
        QVERIFY(spy.wait(10000));
        QCOMPARE(spy.size(), 1);
        QCOMPARE(spy.first().at(0).toInt(), heat);
        QCOMPARE(spy.first().at(1).toString(), QString());
    }

    void segmentsAreKept()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(r, "Heat.1995.mkv", 'a');
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'b');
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
        const auto ask = [&](int id) {
            spy.clear();
            lib.requestSegments(id);
            if (!spy.wait(10000))
                return QVariantMap();
            while (spy.wait(500)) { }
            return spy.last().at(1).toMap();
        };

        lib.requestSegments(idOf("Heat.1995.mkv"));
        QVERIFY(!spy.wait(500));

        lib.requestSegments(e1);
        QVariantMap a = ask(e2);
        for (const QList<QVariant> &answer : std::as_const(spy))
            if (answer.at(0).toInt() == e1)
                QCOMPARE(answer.at(1).toMap().value("introVotes").toInt(), -1);
        QCOMPARE(column("intro_votes", e1), -1.0);
        q.exec(QStringLiteral("UPDATE items SET intro_votes=-1, credits_votes=-1, segments_checked=0 WHERE id=%1").arg(e2));

        lib.requestSegments(e1);
        a = ask(e1);
        QCOMPARE(spy.size(), 4);
        QCOMPARE(spy.first().at(0).toInt(), e1);
        QCOMPARE(a.value("introStart").toDouble(), -1.0);
        QCOMPARE(a.value("introVotes").toInt(), 0);
        QCOMPARE(column("segments_checked", e1), 2.0);
        QCOMPARE(column("credits_votes", e1), 0.0);
        QCOMPARE(column("segments_version", e1), double(IntroFinder::kVersion));

        // A value the files could never give.
        q.exec(QStringLiteral("UPDATE items SET intro_start=12, intro_end=57, intro_votes=2 WHERE id=%1").arg(e1));
        a = ask(e1);
        QCOMPARE(spy.size(), 1);
        QCOMPARE(a.value("introEnd").toDouble(), 57.0);
        QCOMPARE(a.value("introVotes").toInt(), 2);

        q.exec(QStringLiteral("UPDATE items SET credits_votes=-1 WHERE id=%1").arg(e1));
        a = ask(e1);
        QCOMPARE(spy.size(), 2);
        QCOMPARE(spy.first().at(1).toMap().value("introEnd").toDouble(), 57.0);

        q.exec(QStringLiteral("UPDATE items SET credits_votes=-1 WHERE id=%1").arg(e1));
        lib.requestSegments(e1);
        lib.requestSegments(e2);
        ask(e1);
        QCOMPARE(column("credits_votes", e1), 0.0);
        q.exec(QStringLiteral("UPDATE items SET intro_votes=-1, credits_votes=-1, segments_checked=0 WHERE id=%1").arg(e2));

        q.exec(QStringLiteral("UPDATE items SET intro_votes=1 WHERE id=%1").arg(e1));
        a = ask(e1);
        QCOMPARE(spy.size(), 1);
        QCOMPARE(a.value("introVotes").toInt(), 1);
        write(r, "Lost/Season 1/Lost.S01E03.mkv", 'e');
        scan(lib);
        a = ask(e1);
        QCOMPARE(a.value("introVotes").toInt(), 0);
        QCOMPARE(column("segments_checked", e1), 3.0);

        q.exec(QStringLiteral("UPDATE items SET segments_version=0 WHERE id=%1").arg(e1));
        a = ask(e1);
        QCOMPARE(a.value("introStart").toDouble(), -1.0);
        QCOMPARE(column("segments_version", e1), double(IntroFinder::kVersion));

        QVERIFY(QFile::remove(QDir(r).filePath("Lost/Season 1/Lost.S01E02.mkv")));
        ask(e2);
        QCOMPARE(column("segments_checked", e2), 0.0);
        QCOMPARE(column("intro_votes", e2), -1.0);
        write(r, "Lost/Season 1/Lost.S01E02.mkv", 'c');
        QVERIFY(QFile::remove(QDir(r).filePath("Lost/Season 1/Lost.S01E01.mkv")));
        ask(e2);
        QCOMPARE(column("intro_votes", e2), -1.0);
        write(r, "Lost/Season 1/Lost.S01E01.mkv", 'b');

        // FFmpeg's metadata format: chapters and no streams.
        {
            QFile c(QDir(r).filePath("Lost/Season 1/Lost.S01E02.mkv"));
            QVERIFY(c.open(QIODevice::WriteOnly));
            c.write(
                ";FFMETADATA1\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=0\nEND=60000\ntitle=Intro\n[CHAPTER]\nTIMEBASE=1/1000\n"
                "START=60000\nEND=500000\ntitle=Episode\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=500000\nEND=560000\ntitle=Credits\n");
        }
        a = ask(e2);
        QCOMPARE(spy.size(), 2);
        QCOMPARE(a.value("introVotes").toInt(), -1);
        QCOMPARE(column("intro_votes", e2), -1.0);
        QCOMPARE(column("credits_votes", e2), -1.0);
        write(r, "Lost/Season 1/Lost.S01E02.mkv", 'c');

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
        const QVariantMap hide{{"show", "unwatched"}};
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

        scan(lib);
        QVERIFY(card(lib, "Heat").value("watched").toBool());
        QCOMPARE(lib.browse("all", "title").size(), 3);

        const QVariantList byYear = lib.browseGrid("movies", {{"sort", "year"}});
        QCOMPARE(byYear.value(0).toMap().value("title").toString(), QStringLiteral("Heat"));
        lib.toggleFavorite("movie", card(lib, "Alien").value("id").toInt());
        QCOMPARE(lib.browseGrid("movies", {{"sort", "year"}}).value(0).toMap().value("title").toString(), QStringLiteral("Heat"));

        const QVariantList favs = lib.browseGrid("movies", {{"show", "favorites"}});
        QCOMPARE(favs.size(), 1);
        QCOMPARE(favs.value(0).toMap().value("title").toString(), QStringLiteral("Alien"));
        QCOMPARE(lib.browseGrid("movies", {{"show", "watched"}}).size(), 1);
        QCOMPARE(lib.browseGrid("movies", {{"show", "unwatched"}}).size(), 1);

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
        lib.setWatched("movie", heat, true);
        lib.recordSession(alien, 5400, true);
        lib.saveProgress(alien, 6900, 7000);
        lib.recordSession(alien, 10, false);

        const QVariantMap s = lib.stats();
        QCOMPARE(s.value("moviesPlayed").toInt(), 1);
        QCOMPARE(s.value("moviesMarked").toInt(), 1);
        QCOMPARE(s.value("sessions").toInt(), 1);
        QCOMPARE(s.value("hours").toDouble(), 1.5);

        lib.setWatched("movie", heat, false);
        QCOMPARE(lib.stats().value("moviesMarked").toInt(), 0);
    }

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

        lib.saveProgress(alien, 1200, 7000);
        const QVariantMap first = lib.featured(10).value(0).toMap();
        QCOMPARE(first.value("id").toInt(), alien);
        QVERIFY(first.value("resume").toBool());
        QCOMPARE(lib.playInfo(alien).value("position").toDouble(), 1200.0);
        QVERIFY(lib.details("movie", alien).value("resume").toBool());
        QVERIFY(card(lib, "Alien").value("watched").toBool());
    }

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
        // last_played is in seconds, so wait for the next one.
        QTest::qWait(1100);
        lib.removeFromFeatured("movie", alien);
        lib.removeFromFeatured("movie", heat);
        QVERIFY(!inRow(alien));
        QVERIFY(!inRow(heat));
        QVERIFY(card(lib, "Alien").value("id").toInt() == alien);
        QTest::qWait(1100);
        lib.saveProgress(alien, 1300, 7000);
        QVERIFY(inRow(alien));
        QVERIFY(!inRow(heat));
    }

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
        QVERIFY(lib.details("movie", film).value("parts").toList().isEmpty());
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

        lib.saveProgress(film, 150, 300);
        QCOMPARE(lib.playInfo(film).value("position").toDouble(), 150.0);
        QCOMPARE(lib.playInfo(film).value("duration").toDouble(), 300.0);
        QCOMPARE(lib.details("movie", film).value("playId").toInt(), film);
        QCOMPARE(lib.details("movie", film).value("position").toDouble(), 150.0);
        QVERIFY(lib.details("movie", film).value("resume").toBool());
        QCOMPARE(join().value("position").toDouble(), 150.0);
        QVERIFY(!card(lib, "Seven Samurai").value("watched").toBool());

        lib.saveProgress(film, 40, 300);
        QCOMPARE(lib.playInfo(film).value("position").toDouble(), 40.0);
        lib.saveProgress(film, 5, 300);
        QCOMPARE(lib.playInfo(film).value("position").toDouble(), 0.0);
        QVERIFY(lib.saveProgress(film, 290, 300));
        QVERIFY(card(lib, "Seven Samurai").value("watched").toBool());
        QCOMPARE(lib.playInfo(film).value("position").toDouble(), 0.0);

        lib.saveProgress(film, 150, 300);
        QVERIFY(card(lib, "Seven Samurai").value("watched").toBool());
        QCOMPARE(lib.playInfo(film).value("position").toDouble(), 150.0);

        QVERIFY(QFile::remove(QDir(r).filePath("Seven Samurai (1954)/Seven.Samurai.1954.CD1.avi")));
        QCOMPARE(join().value("files").toList().size(), 1);

        settings.setJoinParts(false);
        QVERIFY(card(lib, "Seven Samurai").value("subtitle").toString().contains("2 parts"));
        QCOMPARE(lib.details("movie", film).value("parts").toList().size(), 2);
        QVERIFY(!lib.playInfo(film).contains("joined"));
        lib.saveProgress(film, 60, 100);
        QCOMPARE(lib.playInfo(film).value("position").toDouble(), 60.0);
    }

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

        lib.saveProgress(first, 7000, 7000);
        lib.saveProgress(second, 3000, 6000);
        QCOMPARE(card(lib, "Seven Samurai").value("progress").toDouble(), 0.75);
        QCOMPARE(lib.details("movie", first).value("playId").toInt(), second);
        lib.setWatched("movie", first, true);
        QVERIFY(card(lib, "Seven Samurai").value("watched").toBool());
    }

    void seasonWatchedAndEpisodeFavorite()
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
        const int show = card(lib, "Show").value("id").toInt();
        const int first = lib.details("show", show).value("playId").toInt(), second = lib.nextEpisode(first);
        const auto states = [](const QString &column) {
            QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
            q.exec(QStringLiteral("SELECT %1 FROM items ORDER BY season, episode").arg(column));
            QStringList out;
            while (q.next())
                out << q.value(0).toString();
            return out.join(' ');
        };
        lib.saveProgress(first, 1000, 1000);
        lib.saveProgress(second, 300, 1000);
        const QString played = states("watched_via").section(' ', 0, 0);
        QVERIFY(!played.isEmpty() && played != "mark");

        lib.setSeasonWatched(show, 1, true);
        QCOMPARE(states("watched"), QStringLiteral("1 1 0"));
        QCOMPARE(states("CAST(position AS INT)"), QStringLiteral("0 0 0"));
        QCOMPARE(states("watched_via"), played + QStringLiteral(" mark "));
        QCOMPARE(states("last_played>0"), QStringLiteral("1 1 0"));
        lib.setSeasonWatched(show, 1, false);
        QCOMPARE(states("watched"), QStringLiteral("0 0 0"));
        QCOMPARE(states("watched_via"), QStringLiteral("  "));

        lib.toggleEpisodeFavorite(second);
        QCOMPARE(states("favorite"), QStringLiteral("0 1 0"));
        lib.toggleEpisodeFavorite(second);
        QCOMPARE(states("favorite"), QStringLiteral("0 0 0"));
    }

    void trackChoicesAreKept()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat.1995.mkv", 'h');
        write(media.path(), "Alien.1979.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        const auto choices = [](Library &lib, const char *title) {
            const QVariantMap info = lib.playInfo(card(lib, title).value("id").toInt());
            return QVariantList{info.value("sid"), info.value("aid"), info.value("subDelay"), info.value("subFile")};
        };
        const QVariantList heat{"3", "2", -0.5, "/subs/Heat.en.srt"}, untouched{QString(), QString(), 0.0, QString()};
        {
            Library lib(&settings, data.path() + "/data", data.path() + "/cache");
            scan(lib);
            lib.saveTrackPrefs(card(lib, "Heat").value("id").toInt(), "3", "2", -0.5, "/subs/Heat.en.srt");
        }
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        QCOMPARE(choices(lib, "Heat"), heat);
        QCOMPARE(choices(lib, "Alien"), untouched);
    }

    void removedTitleComesBack()
    {
        QTemporaryDir data, media;
        AppSettings settings;
        settings.setRoots({});
        settings.setExcludedPaths({});
        write(media.path(), "Heat.1995.mkv", 'h');
        write(media.path(), "Alien.1979.mkv", 'a');
        settings.addRoot(media.path(), "auto");
        Library lib(&settings, data.path() + "/data", data.path() + "/cache");
        scan(lib);
        lib.removeTitle("movie", card(lib, "Heat").value("id").toInt());
        lib.removeTitle("movie", card(lib, "Alien").value("id").toInt());
        scan(lib);
        QVERIFY(lib.browse("all", "title").isEmpty());
        lib.restorePath(media.filePath("Heat.1995.mkv"));
        QTRY_VERIFY(!card(lib, "Heat").isEmpty());
        QVERIFY(card(lib, "Alien").isEmpty());
        QCOMPARE(settings.excludedPaths(), QStringList{media.filePath("Alien.1979.mkv")});
        settings.setExcludedPaths({});
    }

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
        QCOMPARE(lib.browseGrid("movies", {}).size(), 1);
        QCOMPARE(lib.browseGrid("shows", {}).size(), 1);
        QCOMPARE(lib.details("show", showId).value("seasons").toList().value(0).toMap().value("episodes").toList().size(), 2);
    }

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
        const int show = card(lib, "Downloads").value("id").toInt();
        QVERIFY(show > 0);
        const QStringList paths = lib.removalInfo("show", show).value("paths").toStringList();
        QCOMPARE(paths.size(), 2);
        for (const QString &p : paths)
            QVERIFY2(p.endsWith(".mkv") && p.contains("Lost.S01E0"), qPrintable(p));

        QVERIFY(deleteTitle(lib, "show", show, paths));
        QVERIFY(QFileInfo::exists(QDir(r).filePath("Downloads/Heat.1995.mkv")));
        QVERIFY(!QFileInfo::exists(QDir(r).filePath("Downloads/Lost.S01E01.mkv")));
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
        obeyPermissions();
        QFile::setPermissions(dir, QFile::ReadOwner | QFile::ExeOwner);
        QVERIFY(!QFile(QDir(dir).filePath("probe")).open(QIODevice::WriteOnly));
        const bool removed = deleteTitle(lib, "movie", id, lib.removalInfo("movie", id).value("paths").toStringList());
        QFile::setPermissions(dir, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        QVERIFY(!removed);
        QVERIFY(QFileInfo::exists(QDir(dir).filePath("Alien.1979.mkv")));
        QVERIFY(lib.details("movie", id).value("watched").toBool());
    }

    void deletingTellsHowFar()
    {
        Series s;
        QVERIFY(s.show > 0);
        QSignalSpy progress(s.lib.get(), &Library::deleteProgress);
        QVERIFY(deleteTitle(*s.lib, "show", s.show, s.paths()));
        QVERIFY(!progress.isEmpty());
        QCOMPARE(progress.last().at(3).toInt(), 3);
        QVERIFY(card(*s.lib, "Dark").isEmpty());
        QVERIFY(!QFileInfo::exists(s.media.filePath("Dark")));
        QVERIFY(QFileInfo::exists(s.media.filePath("Heat (1995).mkv")));
    }

    void hiddenTitleComesBackWhenDeletingFails()
    {
        Series s;
        const int episode = s.lib->details("show", s.show).value("playId").toInt();
        QVERIFY(episode > 0);
        obeyPermissions();
        s.lock(true);
        QSignalSpy done(s.lib.get(), &Library::titleDeleted), returned(s.lib.get(), &Library::titlesReturned);
        s.lib->deleteTitle("show", s.show, s.paths());
        s.lib->hideWhileDeleting("show", s.show);
        QVERIFY(card(*s.lib, "Dark").isEmpty());
        QVERIFY(!card(*s.lib, "Heat").isEmpty());
        QVERIFY(done.wait(10000));
        s.lock(false);
        QVERIFY(!done.first().at(2).toBool());
        QTRY_VERIFY(!s.lib->scanning());
        QVERIFY(returned.isEmpty());
        QCOMPARE(card(*s.lib, "Dark").value("id").toInt(), s.show);
        QVERIFY(QFileInfo::exists(s.media.filePath("Dark/Season 2/Dark.S02E01.mkv")));
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec("SELECT watched, missing FROM items WHERE path LIKE '%S02E01.mkv'") && q.next());
        QCOMPARE(q.value(0).toInt(), 1);
        QCOMPARE(q.value(1).toInt(), 0);
    }

    void scanDoesNotBringBackWhatIsDeleted_data()
    {
        QTest::addColumn<bool>("before");
        QTest::newRow("scan started before") << true;
        QTest::newRow("scan asked for meanwhile") << false;
    }
    void scanDoesNotBringBackWhatIsDeleted()
    {
        QFETCH(const bool, before);
        Series s;
        const QStringList paths = s.paths();
        if (before) {
            // Enough that the scan ends after the deleting.
            for (int i = 0; i < 800; ++i)
                writeText(s.media.path(), QStringLiteral("Films/%1/Film %1 (1990).mkv").arg(i), "x");
            s.lib->rescan();
        }
        QSignalSpy done(s.lib.get(), &Library::titleDeleted);
        s.lib->deleteTitle("show", s.show, paths);
        if (!before) {
            s.lib->rescan();
            QVERIFY(!s.lib->scanning());
        }
        QVERIFY(done.wait(10000));
        QTRY_VERIFY(!s.lib->scanning());
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec("SELECT COUNT(*) FROM items WHERE kind='episode'") && q.next());
        QCOMPARE(q.value(0).toInt(), 0);
        QVERIFY(!card(*s.lib, "Heat").isEmpty());
    }

    void closedWhileDeletingKeepsTheRest()
    {
        Series s;
        s.lib->deleteTitle("show", s.show, s.paths());
        s.lib->hideWhileDeleting("show", s.show);
        s.lib.reset();
        write(s.media.path(), "Dark/Season 2/Dark.S02E01.mkv", 'S');
        s.open();
        QCOMPARE(card(*s.lib, "Dark").value("id").toInt(), s.show);
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec("SELECT watched FROM items WHERE missing=0 AND path LIKE '%S02E01.mkv'") && q.next());
        QCOMPARE(q.value(0).toInt(), 1);
    }

    void upgradesOldDatabase()
    {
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
        QCOMPARE(db.scalar("SELECT watched_via FROM items WHERE guess_title='Alien'").toString(), QStringLiteral("mark"));
        QCOMPARE(db.scalar("SELECT new_since FROM items WHERE guess_title='Alien'").toInt(), 0);
        QCOMPARE(db.scalar("SELECT watched FROM items WHERE guess_title='Alien'").toInt(), 1);
        QVERIFY(db.scalar("SELECT COUNT(fhash) + COUNT(logo) + COUNT(extras) FROM items").isValid());
    }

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
        const QVariantMap c = card(lib, "Birthday");
        QCOMPARE(c.value("section").toString(), QString("movies"));
        QCOMPARE(lib.removalInfo("movie", c.value("id").toInt()).value("paths").toStringList(),
                 QStringList{r + "/Movies/Birthday.mkv"});
    }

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
};

QTEST_GUILESS_MAIN(TstLibrary)
#include "tst_library.moc"
