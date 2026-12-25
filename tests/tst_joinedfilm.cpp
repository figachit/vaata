#include "core/JoinedFilm.h"

#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

class TstJoinedFilm : public QObject {
    Q_OBJECT

    static QVariantMap track(const char *type, const char *lang, const char *title = "")
    {
        return {{"type", QString::fromLatin1(type)}, {"lang", QString::fromLatin1(lang)}, {"title", QString::fromLatin1(title)}};
    }
    static QVariantMap numbered(QVariantMap t, int id)
    {
        t["id"] = id;
        return t;
    }

private slots:
    // mpv goes on with the track of the same number; these keep the choice by what the track is.
    void theChosenTrackIsFoundInTheOtherFile()
    {
        const QVariantList one{track("audio", "eng"), track("audio", "ukr"), track("audio", "eng", "Commentary"),
                               track("sub", "eng"), track("sub", "ukr")};
        const QVariantList two{track("sub", "ukr"), track("audio", "ukr"), track("audio", "eng", "Commentary"),
                               track("audio", "eng")};
        const QVariantList files{QVariant(one), QVariant(two)};
        QVERIFY(JoinedFilm::tracksDiffer(files));
        QVERIFY(!JoinedFilm::tracksDiffer({QVariant(one), QVariant(one)}));
        auto same = [&](const char *type, int from, int to, const char *id) {
            return JoinedFilm::sameTrack(files, QString::fromLatin1(type), from, to, QString::fromLatin1(id));
        };
        QCOMPARE(same("audio", 0, 1, "1"), QStringLiteral("3"));
        QCOMPARE(same("audio", 0, 1, "2"), QStringLiteral("1"));
        QCOMPARE(same("audio", 0, 1, "3"), QStringLiteral("2"));
        QCOMPARE(same("audio", 1, 0, "1"), QStringLiteral("2"));
        QCOMPARE(same("sub", 0, 1, "2"), QStringLiteral("1"));
        QCOMPARE(same("sub", 0, 1, "1"), QString()); // it has no English ones
        QCOMPARE(same("sub", 0, 1, "no"), QStringLiteral("no"));
        QCOMPARE(same("sub", 0, 1, "3"), QStringLiteral("3")); // a file of its own runs through the whole film
        // Two alike, or without a language: the same number.
        const QVariantList plain{QVariant(QVariantList{track("audio", ""), track("audio", "")}),
                                 QVariant(QVariantList{track("audio", ""), track("audio", ""), track("audio", "eng")})};
        QCOMPARE(JoinedFilm::sameTrack(plain, "audio", 0, 1, "2"), QStringLiteral("2"));
    }

    void tracksShowWhatThePlayingFileHas()
    {
        const QVariantList files{QVariant(QVariantList{track("audio", "eng"), track("audio", "ukr"), track("sub", "eng")}),
                                 QVariant(QVariantList{track("audio", "ukr")})};
        const QVariantList joined{numbered(track("video", ""), 1), numbered(track("audio", "eng"), 1),
                                  numbered(track("audio", "ukr"), 2), numbered(track("sub", "eng"), 1),
                                  numbered(track("sub", "fre"), 2)};
        QCOMPARE(JoinedFilm::tracksOf(joined, files, 0), joined);
        const QVariantList second = JoinedFilm::tracksOf(joined, files, 1);
        QCOMPARE(second.size(), 3); // the picture, its one audio track, and the subtitle file
        QCOMPARE(second.at(1).toMap().value("lang").toString(), QStringLiteral("ukr"));
        QCOMPARE(second.at(1).toMap().value("id").toInt(), 1);
        QCOMPARE(second.at(2).toMap().value("lang").toString(), QStringLiteral("fre"));
        QCOMPARE(JoinedFilm::tracksOf(joined, {}, 0), joined);
    }

    void whatCanBeJoined()
    {
        QVERIFY(JoinedFilm::canJoin("/m/Film CD1.avi"));
        QVERIFY(JoinedFilm::canJoin("/m/Film CD1.mkv"));
        for (const char *no : {"/m/Film DVD1.iso", "/m/Film DVD1", "/m/VTS_01_1.VOB", "/m/Film.Part1.m2ts", "/m/Film.Part1.ts"})
            QVERIFY2(!JoinedFilm::canJoin(QString::fromLatin1(no)), no);
    }

    void namesAreCountedInBytes()
    {
        // "%n%" takes the next n bytes as they are, so ; and , in a name don't end it.
        QCOMPARE(JoinedFilm::url({{"/m/a;b,1.mkv", 20.5, "Part 1"}, {QStringLiteral("/m/é.mkv"), 10, "Part 2"}}),
                 QStringLiteral(
                     "edl://%12%/m/a;b,1.mkv,length=20.500000,title=%6%Part 1;%9%/m/é.mkv,length=10.000000,title=%6%Part 2"));
    }

    void subtitlesFollowTheirParts()
    {
        QTemporaryDir dir;
        const QDir d(dir.path());
        QVERIFY(d.mkpath("Subs"));
        for (const char *name : {"Film.CD1.en.srt", "Film.CD2.en.srt", "Film.CD2.srt", "Subs/Film.CD1.uk.forced.ass",
                                 "Film.CD1.idx", "Film.CD10.en.srt", "Other.srt"}) {
            QFile f(d.filePath(QString::fromLatin1(name)));
            QVERIFY(f.open(QIODevice::WriteOnly));
        }
        const QStringList parts{d.filePath("Film.CD1.avi"), d.filePath("Film.CD2.avi")};
        const QList<JoinedFilm::Subtitles> subs = JoinedFilm::subtitles(parts);
        QCOMPARE(subs.size(), 3);
        QCOMPARE(subs.at(0).language, QString()); // sorted: no language first
        QCOMPARE(subs.at(0).files, QStringList({"", d.filePath("Film.CD2.srt")}));
        QCOMPARE(subs.at(1).language, QStringLiteral("en"));
        QCOMPARE(subs.at(1).files, QStringList({d.filePath("Film.CD1.en.srt"), d.filePath("Film.CD2.en.srt")}));
        QCOMPARE(subs.at(2).language, QStringLiteral("uk"));
        QCOMPARE(subs.at(2).title, QStringLiteral("forced"));

        const QString url
            = JoinedFilm::url({{"/a", 5, "P"}, {"/b", 6, "Q"}}, {subs.at(1), {"", "", {"", "/x.srt"}}}, "/blank.srt");
        QVERIFY(url.contains(";!new_stream;!no_chapters;!track_meta,lang=%2%en;"));
        // One without a language would never be picked by the language settings: it is on by default, as beside a single video.
        QVERIFY(url.endsWith(
            ";!new_stream;!no_chapters;!track_meta,flags=default;%10%/blank.srt,length=5.000000;%6%/x.srt,length=6.000000"));
    }
};

QTEST_GUILESS_MAIN(TstJoinedFilm)
#include "tst_joinedfilm.moc"
