#include <QJsonDocument>
#include <QTest>

#include "core/LibraryInternal.h"

// Which of TMDB's logos and videos a title gets.
class TstTmdbPicks : public QObject {
    Q_OBJECT

    static QJsonObject json(const char *text) { return QJsonDocument::fromJson(text).object(); }

private slots:
    void logo()
    {
        const QJsonObject d = json("{\"images\": {\"logos\": ["
                                   "{\"file_path\": \"/en.svg\", \"iso_639_1\": \"en\"},"
                                   "{\"file_path\": \"/none.png\", \"iso_639_1\": null},"
                                   "{\"file_path\": \"/en.png\", \"iso_639_1\": \"en\"},"
                                   "{\"file_path\": \"/de.png\", \"iso_639_1\": \"de\"},"
                                   "{\"file_path\": \"/de2.png\", \"iso_639_1\": \"de\"}]}}");
        QCOMPARE(LibraryInternal::bestLogo(d, "de"), QStringLiteral("/de.png")); // the first (best voted) in the language
        QCOMPARE(LibraryInternal::bestLogo(d, "fr"), QStringLiteral("/en.png")); // then English, and never SVG
        QCOMPARE(LibraryInternal::bestLogo(json("{}"), "de"), QString());
    }

    void trailer()
    {
        const QJsonObject d = json("{\"videos\": {\"results\": ["
                                   "{\"site\": \"Vimeo\", \"type\": \"Trailer\", \"key\": \"vimeo\", \"iso_639_1\": \"de\"},"
                                   "{\"site\": \"YouTube\", \"type\": \"Clip\", \"key\": \"clip\", \"iso_639_1\": \"de\"},"
                                   "{\"site\": \"YouTube\", \"type\": \"Teaser\", \"key\": \"teaser-de\", \"iso_639_1\": \"de\"},"
                                   "{\"site\": \"YouTube\", \"type\": \"Trailer\", \"key\": \"en\", \"iso_639_1\": \"en\","
                                   " \"official\": true},"
                                   "{\"site\": \"YouTube\", \"type\": \"Trailer\", \"key\": \"de\", \"iso_639_1\": \"de\"},"
                                   "{\"site\": \"YouTube\", \"type\": \"Trailer\", \"key\": \"de-official\","
                                   " \"iso_639_1\": \"de\", \"official\": true}]}}");
        QCOMPARE(LibraryInternal::bestTrailer(d, "de"), QStringLiteral("de-official"));
        QCOMPARE(LibraryInternal::bestTrailer(d, "fr"), QStringLiteral("en"));
        QCOMPARE(LibraryInternal::bestTrailer(json("{}"), "de"), QString());
    }
};

QTEST_GUILESS_MAIN(TstTmdbPicks)
#include "tst_tmdbpicks.moc"
