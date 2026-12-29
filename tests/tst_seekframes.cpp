#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QThread>

#include "core/SeekFrames.h"

class TstSeekFrames : public QObject {
    Q_OBJECT

    static constexpr int kSide = 64;
    static constexpr int kFrames = 100;
    QTemporaryDir m_dir;
    QString m_film;
    qint64 m_header = 0;

    QString write(const QString &name, const QByteArray &data)
    {
        const QString path = m_dir.filePath(name);
        QFile f(path);
        if (!f.open(QIODevice::WriteOnly) || f.write(data) != data.size())
            qFatal("can't write %s", qPrintable(path));
        return path;
    }

    static int secondOf(const QImage &img)
    {
        // The film gets lighter by two steps of luma a second.
        const double luma = 16 + qGray(img.pixel(kSide / 2, kSide / 2)) * 219.0 / 255;
        return qRound((luma - 16) / 2);
    }

private slots:
    void initTestCase()
    {
        const QByteArray header = "YUV4MPEG2 W64 H64 F1:1 Ip A1:1 C420\n";
        QByteArray film = header;
        for (int i = 0; i < kFrames; ++i)
            film += "FRAME\n" + QByteArray(kSide * kSide, char(16 + 2 * i)) + QByteArray(kSide * kSide / 2, char(128));
        m_header = header.size();
        m_film = write("film.y4m", film);
    }

    void pictureIsFromThatTime()
    {
        SeekFrames f;
        f.want(m_film, 60, kSide);
        QTRY_VERIFY(!f.source().isEmpty());
        QCOMPARE(f.image().size(), QSize(kSide, kSide));
        QVERIFY2(qAbs(secondOf(f.image()) - 60) <= 2, qPrintable(QString::number(secondOf(f.image()))));
    }

    void newestWishWins()
    {
        SeekFrames f;
        const QSignalSpy changes(&f, &SeekFrames::sourceChanged);
        for (int i = 0; i < 50; ++i)
            f.want(m_film, 2 * i, kSide);
        QTRY_VERIFY(!f.image().isNull() && qAbs(secondOf(f.image()) - 98) <= 2);
        QVERIFY2(changes.size() <= 3, qPrintable(QString::number(changes.size())));
    }

    void eachPictureHasItsOwnSource()
    {
        SeekFrames f;
        f.want(m_film, 10, kSide);
        QTRY_VERIFY(!f.source().isEmpty());
        const QString first = f.source();
        QVERIFY(first.startsWith(QStringLiteral("image://seek/")));
        f.want(m_film, 80, kSide);
        QTRY_VERIFY(f.source() != first);
        QVERIFY(!f.source().isEmpty());
    }

    void theSameWishTwiceMakesOnePicture()
    {
        SeekFrames f;
        const QSignalSpy changes(&f, &SeekFrames::sourceChanged);
        f.want(m_film, 10, kSide);
        QTRY_VERIFY(!f.source().isEmpty());
        f.want(m_film, 10, kSide);
        QTest::qWait(200);
        QCOMPARE(changes.size(), 1);
    }

    void theSameKeyPictureIsMadeOnce()
    {
        SeekFrames f;
        const QSignalSpy changes(&f, &SeekFrames::sourceChanged);
        for (const double at : {40.0, 40.2, 40.4}) {
            f.want(m_film, at, kSide);
            QTest::qWait(150);
        }
        QCOMPARE(changes.size(), 1);
        f.clear();
        f.want(m_film, 40.1, kSide);
        QTRY_VERIFY(!f.source().isEmpty());
        QVERIFY(qAbs(secondOf(f.image()) - 40) <= 2);
        f.want(m_film, 40.3, kSide / 2);
        QTRY_COMPARE(f.image().width(), kSide / 2);
    }

    void notMoreThanTheEyeSees()
    {
        SeekFrames f;
        const QSignalSpy changes(&f, &SeekFrames::sourceChanged);
        for (int i = 0; i < 90; ++i) {
            f.want(m_film, i, kSide);
            QTest::qWait(5);
        }
        QTRY_VERIFY(qAbs(secondOf(f.image()) - 89) <= 2);
        QVERIFY2(changes.size() >= 3 && changes.size() <= 12, qPrintable(QString::number(changes.size())));
    }

    void letsGoOfTheFilm()
    {
        const auto isOpen = [this]() {
            const QFileInfoList files = QDir(QStringLiteral("/proc/self/fd")).entryInfoList(QDir::Files | QDir::System);
            return std::any_of(files.begin(), files.end(), [this](const QFileInfo &f) { return f.symLinkTarget() == m_film; });
        };
        SeekFrames f(nullptr, 200);
        f.want(m_film, 10, kSide);
        QTRY_VERIFY(!f.source().isEmpty());
        QVERIFY(isOpen());
        QTRY_VERIFY(!isOpen());
        QVERIFY(!f.source().isEmpty());
        f.want(m_film, 60, kSide);
        QTRY_VERIFY(qAbs(secondOf(f.image()) - 60) <= 2);
    }

    void nothingComesAfterClear_data()
    {
        QTest::addColumn<bool>("close");
        QTest::newRow("clear") << false;
        QTest::newRow("close") << true;
    }
    void nothingComesAfterClear()
    {
        QFETCH(bool, close);
        SeekFrames f;
        f.want(m_film, 10, kSide);
        f.want(m_film, 20, kSide);
        close ? f.close() : f.clear();
        QTest::qWait(300);
        QCOMPARE(f.source(), QString());
        QVERIFY(f.image().isNull());
        f.want(m_film, 30, kSide);
        QTRY_VERIFY(!f.source().isEmpty());
        QVERIFY(qAbs(secondOf(f.image()) - 30) <= 2);
        close ? f.close() : f.clear();
        QCOMPARE(f.source(), QString());
    }

    void aFinishedPictureIsLateToo()
    {
        SeekFrames f;
        f.want(m_film, 10, kSide);
        QThread::msleep(200); // done, but not delivered: no events ran
        f.clear();
        QTest::qWait(100);
        QCOMPARE(f.source(), QString());
    }

    void aBadFileGivesNoPicture_data()
    {
        QTest::addColumn<QString>("path");
        QTest::newRow("missing") << m_dir.filePath("missing.mkv");
        QTest::newRow("text") << write("text.mkv", QByteArray("not a film ").repeated(100));
        QDir(m_dir.path()).mkdir("folder");
        QTest::newRow("folder") << m_dir.filePath("folder");
        // FFmpeg would read it as one plain film, with other times than the player's.
        QVERIFY(QFile::copy(m_film, m_dir.filePath("disc.iso")));
        QTest::newRow("disc") << m_dir.filePath("disc.iso");
    }
    void aBadFileGivesNoPicture()
    {
        QFETCH(QString, path);
        SeekFrames f;
        f.want(path, 10, kSide);
        f.want(path, 20, kSide);
        QTest::qWait(300);
        QCOMPARE(f.source(), QString());
        f.want(m_film, 40, kSide);
        QTRY_VERIFY(!f.source().isEmpty());
        QVERIFY(qAbs(secondOf(f.image()) - 40) <= 2);
    }

    void aFilmThatFailsLaterKeepsTheLastPicture()
    {
        const QString film = m_dir.filePath("cut.y4m");
        QVERIFY(QFile::copy(m_film, film));
        SeekFrames f;
        f.want(film, 10, kSide);
        QTRY_VERIFY(!f.source().isEmpty());
        const QString first = f.source();
        QVERIFY(QFile::resize(film, m_header));
        f.want(film, 90, kSide);
        QTest::qWait(300);
        QCOMPARE(f.source(), first);
        QVERIFY(!f.image().isNull());
    }

    void goesAwayWhileWorking()
    {
        for (int i = 0; i < 20; ++i) {
            SeekFrames f;
            f.want(m_film, i, kSide);
            f.want(m_film, i + 1, kSide);
        }
        QTest::qWait(50);
    }
};

QTEST_GUILESS_MAIN(TstSeekFrames)
#include "tst_seekframes.moc"
