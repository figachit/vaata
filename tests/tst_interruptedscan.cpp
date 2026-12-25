// A scan cut off (the Deck's battery, Steam closing the app) must not lose what was watched. The scan runs in a process of
// its own, killed at different moments while every file has moved; the next scan must find each title once, still watched.
#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QProcess>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>
#include <QTimer>
#include <chrono>
#include <csignal>
#include <cstdio>
#include <thread>

#include "core/AppSettings.h"
#include "core/Database.h"
#include "core/Library.h"

namespace {
constexpr int kTitles = 60;
constexpr int kKills = 40;

// The child: one scan of `media` into the library in `data`. It prints how long the scan took, in microseconds; with
// killAfter it dies that long into the scan, as when the power goes: no destructor, no commit.
int scanOnce(QCoreApplication &app, const QString &data, const QString &media, qint64 killAfter)
{
    AppSettings settings;
    settings.setRoots({});
    settings.setExcludedPaths({});
    settings.addRoot(media, "auto");
    Library lib(&settings, data + "/data", data + "/cache");
    QElapsedTimer t;
    QObject::connect(&lib, &Library::scanningChanged, &app, [&]() {
        if (lib.scanning())
            return;
        printf("%lld\n", static_cast<long long>(t.nsecsElapsed() / 1000));
        app.quit();
    });
    if (killAfter >= 0)
        std::thread([killAfter]() {
            std::this_thread::sleep_for(std::chrono::microseconds(killAfter));
            (void)raise(SIGKILL);
        }).detach();
    t.start();
    lib.rescan();
    QTimer::singleShot(20000, &app, []() { QCoreApplication::exit(2); });
    return QCoreApplication::exec();
}
} // namespace

class TstInterruptedScan : public QObject {
    Q_OBJECT
    QTemporaryDir m_data, m_media;

    // Runs a whole scan and gives how long it took in microseconds, or -1 when it failed. With killAfter: 0 when it died.
    qint64 scan(qint64 killAfter = -1)
    {
        QProcess p;
        p.setProcessChannelMode(QProcess::ForwardedErrorChannel);
        p.start(QCoreApplication::applicationFilePath(), {"--scan", m_data.path(), m_media.path(), QString::number(killAfter)});
        if (!p.waitForFinished(30000))
            return -1;
        if (p.exitStatus() == QProcess::CrashExit)
            return killAfter >= 0 ? 0 : -1;
        return p.exitCode() == 0 ? p.readAllStandardOutput().trimmed().toLongLong() : -1;
    }

private slots:
    void watchedTitlesSurvive()
    {
        for (int i = 0; i < kTitles; ++i) {
            const QString folder = m_media.filePath(QStringLiteral("a/Title %1 (1990)").arg(i));
            QVERIFY(QDir().mkpath(folder));
            QFile f(folder + QStringLiteral("/Title.%1.1990.mkv").arg(i));
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write(QByteArray(200 * 1024 + i, char('a' + i % 26)));
        }
        QVERIFY(scan() > 0);
        const QString library = m_data.filePath("data/library.sqlite");
        {
            Database db;
            QVERIFY(db.open(library));
            QCOMPARE(db.scalar("SELECT COUNT(*) FROM items").toInt(), kTitles);
            db.write("UPDATE items SET watched=1, position=42, favorite=1");
        }
        // How long a scan takes when every file has moved.
        QVERIFY(QDir().rename(m_media.filePath("a"), m_media.filePath("b")));
        const qint64 whole = scan();
        QVERIFY(whole > 0);
        int killed = 0;

        for (int k = 0; k < kKills; ++k) {
            QVERIFY(QDir().rename(m_media.filePath(k % 2 ? "a" : "b"), m_media.filePath(k % 2 ? "b" : "a")));
            killed += scan(whole * k / kKills) == 0;
            QVERIFY(scan() > 0);
            Database db;
            QVERIFY(db.open(library));
            QCOMPARE(db.scalar("PRAGMA integrity_check").toString(), QStringLiteral("ok"));
            QCOMPARE(db.scalar("SELECT COUNT(*) FROM items WHERE missing=0").toInt(), kTitles);
            QCOMPARE(db.scalar("SELECT COUNT(*) FROM items WHERE missing=0 AND watched=1 AND position=42 AND favorite=1").toInt(),
                     kTitles);
        }
        QVERIFY2(killed > kKills / 2, qPrintable(QString::number(killed)));
    }
};

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QStandardPaths::setTestModeEnabled(true);
    const QStringList args = QCoreApplication::arguments();
    if (args.size() == 5 && args.at(1) == "--scan")
        return scanOnce(app, args.at(2), args.at(3), args.at(4).toLongLong());
    TstInterruptedScan test;
    return QTest::qExec(&test, argc, argv);
}
#include "tst_interruptedscan.moc"
