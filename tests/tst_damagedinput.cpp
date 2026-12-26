// Seeded, so a failure repeats.
#include <QFile>
#include <QRandomGenerator>
#include <QTemporaryDir>
#include <QTest>

#include "core/FilenameParser.h"
#include "core/IntroFinder.h"
#include "core/NfoReader.h"
#include "subs/OpenSubtitlesClient.h"

namespace {
constexpr int kDamaged = 5000;

const QByteArray kNfo = R"(<?xml version="1.0" encoding="UTF-8"?>
<movie><title>Heat &amp;
Dust</title><year>1995</year><ratings><rating name="tmdb"><value>7.9</value></rating></ratings>
<uniqueid type="tmdb">949</uniqueid><uniqueid type="imdb">tt0113277</uniqueid><runtime>170</runtime><genre>Crime</genre>
<genre>Drama</genre><plot><![CDATA[A <b>plot</b>]]></plot><premiered>1995-12-15</premiered></movie>)";
const QByteArray kSubtitles = R"({"data":[{"attributes":{"language":"en","download_count":12,"release":"Heat.1995",
"moviehash_match":true,"files":[{"file_id":7,"file_name":"heat.srt"}]}},{"attributes":{"files":[]}},{"attributes":null}]})";
const QList<QByteArray> kNames
    = {"The.Office.US.S02E03-E04.1080p.BluRay.DDP5.1.x264-GROUP.mkv", "Noroi [Проклятие (демона)] (2005) CD2.avi",
       "2001 A Space Odyssey (1968) {tmdb-62}.mp4", "[Group] Аниме - 12v2 [1080p][ABCD1234].mkv"};

QByteArray damaged(QByteArray bytes, QRandomGenerator &rng)
{
    static const QByteArray pieces = QByteArrayLiteral("<>&\"'[](){}.-_ 0\0\xff\xd0\n");
    for (int n = rng.bounded(1, 16); n > 0 && !bytes.isEmpty(); --n) {
        const int at = rng.bounded(int(bytes.size()));
        switch (rng.bounded(4)) {
        case 0: bytes[at] = char(rng.bounded(256)); break;
        case 1: bytes.remove(at, rng.bounded(1, 9)); break;
        case 2: bytes.insert(at, pieces.at(rng.bounded(int(pieces.size())))); break;
        default: bytes.insert(at, bytes.mid(rng.bounded(int(bytes.size())), 20));
        }
    }
    return bytes;
}

template <typename Check> void tryAll(const QByteArray &sample, Check check)
{
    for (int end = 0; end <= sample.size(); ++end)
        check(sample.left(end));
    QRandomGenerator rng(20261221);
    for (int i = 0; i < kDamaged && !QTest::currentTestFailed(); ++i)
        check(damaged(sample, rng));
}
} // namespace

class TstDamagedInput : public QObject {
    Q_OBJECT
private slots:
    void fileNames()
    {
        for (const QByteArray &name : kNames)
            tryAll(name, [](const QByteArray &bytes) {
                const QString text = QString::fromUtf8(bytes);
                const ParsedName p = FilenameParser::parse(text);
                const QByteArray shown = bytes.toPercentEncoding();
                QVERIFY2(p.year == 0 || (p.year > 1800 && p.year < 2200), shown.constData());
                QVERIFY2(p.season >= -1 && p.episode >= -1 && p.part >= 0, shown.constData());
                QVERIFY2(p.episodeEnd == -1 || p.episodeEnd >= p.episode, shown.constData());
                FilenameParser::alternateTitles(text);
                FilenameParser::normalized(text);
                FilenameParser::toCyrillic(text);
                FilenameParser::seasonFromFolder(text);
            });
    }

    void nfoFiles()
    {
        const QTemporaryDir dir;
        const QString path = dir.filePath("movie.nfo");
        tryAll(kNfo, [&path](const QByteArray &bytes) {
            QFile f(path);
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write(bytes);
            f.close();
            const NfoData d = NfoReader::read(path);
            QVERIFY(!d.title.contains('\n'));
        });
    }

    void subtitleAnswers()
    {
        QCOMPARE(OpenSubtitlesClient::parseResults(kSubtitles).size(), 1);
        tryAll(kSubtitles, [](const QByteArray &bytes) {
            const QVariantList found = OpenSubtitlesClient::parseResults(bytes);
            for (const QVariant &v : found)
                QVERIFY(v.toMap().contains("fileId"));
        });
    }

    // Fewer copies: FFmpeg opens and decodes each one.
    void soundFiles()
    {
        QByteArray samples;
        for (int i = 0; i < 4000; ++i)
            samples.append(char(i & 0xff)).append(char((i >> 3) & 0x7f));
        auto le = [](quint32 v, int bytes) {
            QByteArray b;
            for (int i = 0; i < bytes; ++i)
                b.append(char((v >> (8 * i)) & 0xff));
            return b;
        };
        const QByteArray wav = "RIFF" + le(quint32(36 + samples.size()), 4) + "WAVEfmt " + le(16, 4) + le(1, 2) + le(1, 2)
            + le(8000, 4) + le(16000, 4) + le(2, 2) + le(16, 2) + "data" + le(quint32(samples.size()), 4) + samples;
        const QTemporaryDir dir;
        const QString path = dir.filePath("episode.wav");
        auto check = [&path](const QByteArray &bytes) {
            QFile f(path);
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write(bytes);
            f.close();
            const IntroFinder::Print p = IntroFinder::readPrint(path, 0, 60);
            QCOMPARE(p.bits.size(), p.loud.size());
            QVERIFY(!IntroFinder::find(path, {path}).value(path).intro.valid());
        };
        for (qsizetype end = 0; end <= wav.size(); end += 97)
            check(wav.left(end));
        QRandomGenerator rng(20261223);
        for (int i = 0; i < 300 && !QTest::currentTestFailed(); ++i)
            check(damaged(wav, rng));
    }
};

QTEST_GUILESS_MAIN(TstDamagedInput)
#include "tst_damagedinput.moc"
