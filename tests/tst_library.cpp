#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

#include "core/AppSettings.h"
#include "core/Database.h"
#include "core/Library.h"
#include "core/LibraryInternal.h"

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
} // namespace

class TstLibrary : public QObject {
    Q_OBJECT
private slots:
    void initTestCase() { QStandardPaths::setTestModeEnabled(true); }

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
        qunsetenv("KINAZALA_TMDB_KEY");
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
        QVERIFY(card(lib, "Alien (Director's Cut)").value("poster").toString().endsWith("Alien.1979-poster.jpg"));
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

    // A film split over files is one card; its parts play in order; parts
    // of different films (other TMDB ids) would stay apart.
    void filmInPartsIsOneTitle()
    {
        QTemporaryDir data, media;
        const QString r = media.path();
        AppSettings settings;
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

        QVERIFY(lib.removeTitle("show", show, true));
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
        const bool removed = lib.removeTitle("movie", id, true);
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
        QCOMPARE(db.scalar("PRAGMA user_version").toInt(), 11);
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
};

QTEST_GUILESS_MAIN(TstLibrary)
#include "tst_library.moc"
