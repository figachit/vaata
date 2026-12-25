#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <QTest>

#include "core/NfoReader.h"

// Kodi-style .nfo files and the sidecar artwork next to a video.
class TstNfoReader : public QObject {
    Q_OBJECT
    QTemporaryDir m_dir;

    QString file(const QString &rel, const QByteArray &data = {})
    {
        const QString path = m_dir.filePath(rel);
        QDir().mkpath(QFileInfo(path).absolutePath());
        QFile f(path);
        if (!f.open(QIODevice::WriteOnly))
            qFatal("can't write %s", qPrintable(path));
        f.write(data);
        return path;
    }

private slots:
    // Most videos have none; a line in the log for each would bury what matters.
    void noFileIsNoWarning()
    {
        QTest::failOnWarning();
        QVERIFY(!NfoReader::read({}).valid);
    }

    void movie()
    {
        const NfoData d = NfoReader::read(file("m/movie.nfo", R"(<?xml version="1.0" encoding="UTF-8"?>
<movie>
  <title> Heat </title>
  <premiered>1995-12-15</premiered>
  <outline>Short.</outline>
  <plot>A crew of thieves.</plot>
  <runtime>170</runtime>
  <rating>8.3</rating>
  <ratings><rating name="imdb"><value>1.0</value></rating></ratings>
  <uniqueid type="tmdb">949</uniqueid>
  <uniqueid type="imdb">tt0113277</uniqueid>
  <genre>Crime</genre>
  <genre>Drama</genre>
  <actor><name>Al Pacino</name><role>Hanna</role></actor>
</movie>)"));
        QVERIFY(d.valid);
        QCOMPARE(d.title, QStringLiteral("Heat"));
        QCOMPARE(d.year, 1995); // from premiered when there is no <year>
        QCOMPARE(d.plot, QStringLiteral("A crew of thieves.")); // plot wins over outline
        QCOMPARE(d.runtime, 170);
        QCOMPARE(d.rating, 8.3); // the top-level rating, not the nested ones
        QCOMPARE(d.tmdbId, 949);
        QCOMPARE(d.imdbId, QStringLiteral("tt0113277"));
        QCOMPARE(d.genres, QStringLiteral("Crime, Drama"));
    }

    void episodeYearFromAired()
    {
        const NfoData d = NfoReader::read(file("e.nfo",
                                               "<episodedetails><title>Pilot</title><aired>2004-09-22</aired>"
                                               "<year>2005</year></episodedetails>"));
        QVERIFY(d.valid);
        QCOMPARE(d.year, 2005); // <year> after <aired> replaces it
    }

    // A hand-edited title with a line break or runs of spaces reads as one line: tiles and pages show it as given.
    void titleOnOneLine()
    {
        const NfoData d = NfoReader::read(file("w.nfo", "<movie><title>  Spaced   Out\n  Title </title></movie>"));
        QCOMPARE(d.title, QStringLiteral("Spaced Out Title"));
    }

    void urlOnly()
    {
        const NfoData d = NfoReader::read(file("url.nfo", "https://www.themoviedb.org/movie/603-the-matrix\n"));
        QVERIFY(d.valid);
        QCOMPARE(d.tmdbId, 603);
        const NfoData i = NfoReader::read(file("imdb.nfo", "see https://www.imdb.com/title/tt0133093/"));
        QVERIFY(i.valid);
        QCOMPARE(i.imdbId, QStringLiteral("tt0133093"));
    }

    void notAnNfo()
    {
        QVERIFY(!NfoReader::read(file("other.nfo", "<config><title>x</title></config>")).valid);
        QVERIFY(!NfoReader::read(m_dir.filePath("missing.nfo")).valid);
    }

    void findNfo()
    {
        const QString video = file("a/Film.mkv");
        QVERIFY(NfoReader::findMovieNfo(video).isEmpty());
        const QString folderNfo = file("a/movie.nfo");
        QCOMPARE(NfoReader::findMovieNfo(video), folderNfo);
        const QString ownNfo = file("a/Film.nfo"); // the file's own one comes first
        QCOMPARE(NfoReader::findMovieNfo(video), ownNfo);
        QCOMPARE(NfoReader::findEpisodeNfo(video), ownNfo);
        QCOMPARE(NfoReader::findShowNfo(m_dir.filePath("a")), QString());
        QCOMPARE(NfoReader::findShowNfo(QString()), QString());
    }

    void findArtwork()
    {
        const QString video = file("b/Film.mkv");
        const QString folder = file("b/folder.png");
        QCOMPARE(NfoReader::findPoster(video, false), folder);
        const QString own = file("b/Film-poster.jpg"); // the file's own one comes first
        QCOMPARE(NfoReader::findPoster(video, false), own);
        QCOMPARE(NfoReader::findPoster(m_dir.filePath("b"), true), folder);
        QVERIFY(NfoReader::findFanart(video, false).isEmpty());
        const QString fanart = file("b/backdrop.webp");
        QCOMPARE(NfoReader::findFanart(video, false), fanart);
        const QString thumb = file("b/Film-thumb.jpg");
        QCOMPARE(NfoReader::findThumb(video), thumb);
    }
};

QTEST_GUILESS_MAIN(TstNfoReader)
#include "tst_nforeader.moc"
