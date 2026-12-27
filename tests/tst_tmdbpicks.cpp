#include <QJsonDocument>
#include <QTest>

#include "core/LibraryInternal.h"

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
        QCOMPARE(LibraryInternal::bestLogo(d, "de"), QStringLiteral("/de.png"));
        QCOMPARE(LibraryInternal::bestLogo(d, "fr"), QStringLiteral("/en.png"));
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
        const QString vimeo = QStringLiteral("{\"site\": \"Vimeo\", \"type\": \"Trailer\", \"key\": \"123\"}");
        const QString youtube = QStringLiteral("{\"site\": \"YouTube\", \"type\": \"%1\", \"key\": \"yt\"}");
        const auto best = [](const QStringList &videos) {
            return LibraryInternal::bestTrailer(json(("{\"videos\": {\"results\": [" + videos.join(',') + "]}}").toUtf8()), "de");
        };
        QCOMPARE(best({vimeo}), QStringLiteral("vimeo:123"));
        QCOMPARE(best({vimeo, youtube.arg("Trailer")}), QStringLiteral("yt"));
        QCOMPARE(best({vimeo, youtube.arg("Teaser")}), QStringLiteral("yt"));
        QCOMPARE(best({"{\"site\": \"Other\", \"type\": \"Trailer\", \"key\": \"x\"}"}), QString());
    }
};

QTEST_GUILESS_MAIN(TstTmdbPicks)
#include "tst_tmdbpicks.moc"
