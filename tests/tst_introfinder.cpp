// IntroFinder: the sound two episodes share is found at the right times, and nothing is found when they share none.
#include <QFile>
#include <QTemporaryDir>
#include <QTest>
#include <random>

#include "core/IntroFinder.h"

using namespace IntroFinder;

namespace {
constexpr int kTestRate = 11025;

// Seconds of noise from a seed: the same seed is the same sound, as one intro is in every episode.
QList<float> noise(unsigned seed, double seconds, float gain = 0.3F)
{
    std::mt19937 rng(seed);
    std::uniform_real_distribution<float> d(-1.0F, 1.0F);
    QList<float> out(qsizetype(seconds * kTestRate));
    for (float &s : out)
        s = d(rng) * gain;
    return out;
}
QList<float> silence(double seconds)
{
    return QList<float>(qsizetype(seconds * kTestRate), 0.0F);
}
QList<float> join(std::initializer_list<QList<float>> parts)
{
    QList<float> out;
    for (const QList<float> &p : parts)
        out.append(p);
    return out;
}
// A WAV file of 16-bit mono samples.
void writeWav(const QString &path, const QList<float> &samples)
{
    QByteArray data;
    for (float s : samples) {
        const auto v = qint16(qBound(-1.0F, s, 1.0F) * 32767);
        data.append(char(v & 0xff)).append(char((v >> 8) & 0xff));
    }
    auto le = [](quint32 v, int bytes) {
        QByteArray b;
        for (int i = 0; i < bytes; ++i)
            b.append(char((v >> (8 * i)) & 0xff));
        return b;
    };
    QByteArray file = "RIFF" + le(quint32(36 + data.size()), 4) + "WAVEfmt " + le(16, 4) + le(1, 2) + le(1, 2) + le(kTestRate, 4)
        + le(kTestRate * 2, 4) + le(2, 2) + le(16, 2) + "data" + le(quint32(data.size()), 4) + data;
    QFile f(path);
    QVERIFY(f.open(QIODevice::WriteOnly));
    f.write(file);
}
} // namespace

class TestIntroFinder : public QObject {
    Q_OBJECT
private slots:
    void sameSoundSamePrint()
    {
        const QList<float> s = noise(7, 20);
        const Print a = fingerprint(s, kTestRate, 0);
        const Print b = fingerprint(s, kTestRate, 0);
        QVERIFY(a.bits.size() > 300);
        QCOMPARE(a.bits, b.bits);
    }
    void findsSharedPart()
    {
        const QList<float> intro = noise(99, 40);
        const Print a = fingerprint(join({noise(1, 5), intro, noise(2, 60)}), kTestRate, 0);
        const Print b = fingerprint(join({noise(3, 23.37), intro, noise(4, 60)}), kTestRate, 0);
        const std::optional<Match> found = match(a, b, 15, 180);
        QVERIFY(found);
        const Match m = found.value_or(Match{}); // QVERIFY returned already when there is none
        QVERIFY2(qAbs(m.a.start - 5) < 0.3 && qAbs(m.a.end - 45) < 0.3,
                 qPrintable(QString::number(m.a.start) + " " + QString::number(m.a.end)));
        QVERIFY2(qAbs(m.b.start - 23.37) < 0.3 && qAbs(m.b.end - 63.37) < 0.3,
                 qPrintable(QString::number(m.b.start) + " " + QString::number(m.b.end)));
    }
    void survivesGainAndNoise()
    {
        const QList<float> intro = noise(99, 40);
        QList<float> quieter = intro;
        const QList<float> hiss = noise(55, 40, 0.015F); // about 20 dB below the half-loud intro
        for (qsizetype i = 0; i < quieter.size(); ++i)
            quieter[i] = quieter[i] * 0.5F + hiss[i];
        const Print a = fingerprint(join({noise(1, 12), intro, noise(2, 30)}), kTestRate, 0);
        const Print b = fingerprint(join({noise(3, 7.61), quieter, noise(4, 30)}), kTestRate, 0);
        const std::optional<Match> found = match(a, b, 15, 180);
        QVERIFY(found);
        const Match m = found.value_or(Match{}); // QVERIFY returned already when there is none
        QVERIFY(qAbs(m.a.start - 12) < 0.5 && qAbs(m.a.end - 52) < 0.5);
        QVERIFY(qAbs(m.b.start - 7.61) < 0.5 && qAbs(m.b.end - 47.61) < 0.5);
    }
    void nothingShared()
    {
        const Print a = fingerprint(noise(1, 90), kTestRate, 0);
        const Print b = fingerprint(noise(2, 90), kTestRate, 0);
        QVERIFY(!match(a, b, 15, 180));
    }
    void tooShortOrTooLong()
    {
        const QList<float> shortIntro = noise(99, 10);
        QVERIFY(!match(fingerprint(join({noise(1, 5), shortIntro, noise(2, 30)}), kTestRate, 0),
                       fingerprint(join({noise(3, 9), shortIntro, noise(4, 30)}), kTestRate, 0), 15, 180));
        const QList<float> longIntro = noise(98, 200);
        QVERIFY(!match(fingerprint(join({noise(1, 5), longIntro, noise(2, 10)}), kTestRate, 0),
                       fingerprint(join({noise(3, 9), longIntro, noise(4, 10)}), kTestRate, 0), 15, 180));
    }
    void sameRecordingIsNoIntro()
    {
        const QList<float> s = noise(7, 60);
        QVERIFY(!match(fingerprint(s, kTestRate, 0), fingerprint(s, kTestRate, 0), 15, 180));
    }
    void snapsToSilence()
    {
        const QList<float> intro = noise(99, 40);
        const Print a = fingerprint(join({noise(1, 5), intro, silence(1), noise(2, 30)}), kTestRate, 0);
        const Print b = fingerprint(join({noise(3, 9), intro, silence(1), noise(4, 30)}), kTestRate, 0);
        const std::optional<Match> found = match(a, b, 15, 180);
        QVERIFY(found);
        const Match m = found.value_or(Match{}); // QVERIFY returned already when there is none
        const Range r = snap(a, m.a);
        QVERIFY2(qAbs(r.end - 46) < 0.1, qPrintable(QString::number(r.end)));
        QVERIFY(qAbs(r.start - 5) < 0.3); // no silence near the start: left where it was
    }
    void snapMovesLittle()
    {
        // A near-silent scene right after the intro: the skip may land in its first moment, never jump over it.
        const QList<float> intro = noise(99, 40);
        const Print a = fingerprint(join({noise(1, 5), intro, silence(12), noise(2, 30)}), kTestRate, 0);
        const Range r = snap(a, {5, 45});
        QVERIFY2(r.end > 45 && r.end <= 46.5, qPrintable(QString::number(r.end)));
    }
    void trimmedCopyIsNoIntro()
    {
        // The same recording, 20 s later in the other file: most of the window, but short enough to pass for an intro.
        const QList<float> s = noise(7, 100);
        const Print a = fingerprint(s, kTestRate, 0);
        const Print b = fingerprint(join({s.mid(qsizetype(20) * kTestRate), noise(8, 20)}), kTestRate, 0);
        bool same = false;
        QVERIFY(!match(a, b, 15, 180, &same));
        QVERIFY(same);
        // A real intro is not the same recording.
        const QList<float> theme = noise(99, 40);
        QVERIFY(match(fingerprint(join({noise(1, 5), theme, noise(2, 60)}), kTestRate, 0),
                      fingerprint(join({noise(3, 9), theme, noise(4, 60)}), kTestRate, 0), 15, 180, &same));
        QVERIFY(!same);
    }
    void findsIntroAndCreditsInFiles()
    {
        QTemporaryDir dir;
        const QList<float> intro = noise(99, 40);
        const QList<float> credits = noise(98, 45);
        const double opens[] = {10, 30, 20};
        QStringList paths;
        for (int i = 0; i < 3; ++i) {
            const double body = 400 - opens[i] - 40 - 45; // windows of 100 s at each end
            paths << dir.filePath(QString("e%1.wav").arg(i));
            writeWav(paths.last(), join({noise(10 + i, opens[i]), intro, noise(20 + i, body), credits}));
        }
        const QHash<QString, Found> found = find(paths[1], {paths[0], paths[2]});
        const Found t = found.value(paths[1]);
        QVERIFY2(t.intro.valid() && qAbs(t.intro.start - 30) < 0.5 && qAbs(t.intro.end - 70) < 0.5,
                 qPrintable(QString::number(t.intro.start) + " " + QString::number(t.intro.end)));
        QVERIFY2(t.credits.valid() && qAbs(t.credits.start - 355) < 0.5,
                 qPrintable(QString::number(t.credits.start) + " " + QString::number(t.credits.end)));
        QCOMPARE(t.introVotes, 2);
        QCOMPARE(t.creditsVotes, 2);
        // The neighbours keep what was found on the way.
        QVERIFY(qAbs(found.value(paths[0]).intro.start - 10) < 0.5);
        QVERIFY(qAbs(found.value(paths[2]).intro.start - 20) < 0.5);
        QCOMPARE(found.value(paths[0]).introVotes, 2);

        // Only the part asked for: the other window isn't read.
        const Found onlyCredits = find(paths[1], {paths[0], paths[2]}, nullptr, Credits).value(paths[1]);
        QVERIFY(!onlyCredits.intro.valid());
        QVERIFY(qAbs(onlyCredits.credits.start - 355) < 0.5);
        const Found onlyIntro = find(paths[1], {paths[0], paths[2]}, nullptr, Intro).value(paths[1]);
        QVERIFY(qAbs(onlyIntro.intro.start - 30) < 0.5);
        QVERIFY(!onlyIntro.credits.valid());
    }
    void chapterNames_data()
    {
        QTest::addColumn<QStringList>("titles");
        QTest::addColumn<int>("parts");
        QTest::newRow("none") << QStringList{"Part 1", "Part 2", "Part 3"} << 0;
        QTest::newRow("intro") << QStringList{"Cold open", "Opening", "Episode"} << int(Intro);
        QTest::newRow("both") << QStringList{"Intro", "Episode", "Credits"} << int(Intro | Credits);
        QTest::newRow("credits early") << QStringList{"Credits", "Episode", "More"} << 0; // not in the last 40%
        QTest::newRow("ending") << QStringList{"Episode", "Episode", "Ending"} << int(Credits);
        // A recap is skipped by its chapter, but the opening after it is still looked for; "op" is a whole word.
        QTest::newRow("recap") << QStringList{"Previously on", "Part 2", "Part 3"} << 0;
        QTest::newRow("operation") << QStringList{"Operation Overlord", "Part 2", "Part 3"} << 0;
        QTest::newRow("op") << QStringList{"OP", "Part 2", "Part 3"} << int(Intro);
    }
    void chapterNames()
    {
        // Three chapters of 100 s, in FFmpeg's metadata format (a file with chapters and no streams).
        QFETCH(QStringList, titles);
        QFETCH(int, parts);
        QTemporaryDir dir;
        QFile f(dir.filePath("chapters.txt"));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(";FFMETADATA1\n");
        for (int i = 0; i < titles.size(); ++i)
            f.write(QString("[CHAPTER]\nTIMEBASE=1/1000\nSTART=%1\nEND=%2\ntitle=%3\n")
                        .arg(i * 100000)
                        .arg((i + 1) * 100000)
                        .arg(titles[i])
                        .toUtf8());
        f.close();
        QCOMPARE(namedParts(f.fileName()), parts);
    }
    void oneNeighbourIsNotEnoughToKeep()
    {
        // Only one of two neighbours shares the intro and credits: the episode gets them, the neighbour is left to look itself.
        QTemporaryDir dir;
        const QList<float> intro = noise(99, 40);
        const QList<float> credits = noise(98, 45);
        QStringList paths;
        for (int i = 0; i < 3; ++i) {
            paths << dir.filePath(QString("e%1.wav").arg(i));
            if (i == 2)
                writeWav(paths.last(), noise(30, 400));
            else
                writeWav(paths.last(), join({noise(10 + i, 10.0 + 10 * i), intro, noise(20 + i, 305.0 - 10 * i), credits}));
        }
        const QHash<QString, Found> found = find(paths[1], {paths[0], paths[2]});
        QVERIFY(found.value(paths[1]).intro.valid());
        QVERIFY(found.value(paths[1]).credits.valid());
        QCOMPARE(found.value(paths[1]).introVotes, 1);
        QVERIFY(!found.contains(paths[0]));
        QVERIFY(!found.contains(paths[2]));
    }
    void spedUpIntroIsMissed()
    {
        // A copy played 4% faster (a PAL release among NTSC ones) is not matched: it finds nothing, never a wrong range.
        const QList<float> intro = noise(99, 40);
        QList<float> fast; // shorter and higher, as a PAL speedup
        const double speed = 25 / 23.976;
        for (double t = 0; t + 1 < double(intro.size()); t += speed) {
            const auto i = qsizetype(t);
            fast.append(float(intro[i] + (intro[i + 1] - intro[i]) * (t - double(i))));
        }
        const Print a = fingerprint(join({noise(1, 5), intro, noise(2, 60)}), kTestRate, 0);
        const Print b = fingerprint(join({noise(3, 9), fast, noise(4, 60)}), kTestRate, 0);
        QEXPECT_FAIL("", "speed changes aren't matched yet (see match() in IntroFinder.cpp)", Continue);
        QVERIFY(match(a, b, 15, 180));
    }
    void noAudio()
    {
        QTemporaryDir dir;
        QFile f(dir.filePath("notes.txt"));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("not a video\n");
        f.close();
        QVERIFY(readPrint(f.fileName(), 0, 60).bits.isEmpty());
        QVERIFY(!find(f.fileName(), {f.fileName()}).value(f.fileName()).intro.valid());
        QVERIFY(readPrint(dir.filePath("gone.mkv"), 0, 60).bits.isEmpty());
    }
};

QTEST_GUILESS_MAIN(TestIntroFinder)
#include "tst_introfinder.moc"
