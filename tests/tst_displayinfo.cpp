#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

#include "core/DisplayInfo.h"

// Handheld or TV, worked out from a copy of the kernel's display connectors made here.
class TstDisplayInfo : public QObject {
    Q_OBJECT

    static void connector(const QTemporaryDir &root, const QString &name, const QString &status, const QString &enabled,
                          int widthCm = 0, int heightCm = 0)
    {
        const QString dir = root.filePath("class/drm/card0-" + name);
        QVERIFY(QDir().mkpath(dir));
        const auto put = [&](const QString &file, const QByteArray &data) {
            QFile f(dir + "/" + file);
            QVERIFY(f.open(QIODevice::WriteOnly));
            f.write(data);
        };
        put("status", status.toUtf8() + "\n");
        put("enabled", enabled.toUtf8() + "\n");
        if (widthCm > 0) {
            QByteArray edid(128, '\0');
            const char head[] = "\x00\xff\xff\xff\xff\xff\xff\x00";
            edid.replace(0, 8, QByteArray(head, 8));
            edid[21] = char(widthCm);
            edid[22] = char(heightCm);
            put("edid", edid);
        }
    }

private slots:
    void onlyThePanelIsAHandheld()
    {
        QTemporaryDir root;
        connector(root, "eDP-1", "connected", "enabled", 10, 15);
        connector(root, "DP-1", "disconnected", "disabled");
        const auto outs = DisplayInfo::readOutputs(root.path());
        QCOMPARE(outs.size(), 2);
        QVERIFY(outs[1].internal); // sorted by name: DP-1, eDP-1
        QCOMPARE(outs[1].widthCm, 10);
        QCOMPARE(outs[1].heightCm, 15);
        QVERIFY(!DisplayInfo::classify(outs, QSize(1920, 1080)).tv); // not the screen size that decides
        QVERIFY(DisplayInfo::classify(outs, QSize(1920, 1080)).certain);
    }

    void anExternalScreenAloneIsATv()
    {
        QTemporaryDir root;
        connector(root, "eDP-1", "connected", "disabled", 10, 15);
        connector(root, "HDMI-A-1", "connected", "enabled", 121, 68);
        const auto v = DisplayInfo::classify(DisplayInfo::readOutputs(root.path()), QSize(1280, 800));
        QVERIFY(v.tv); // even at the Deck's own resolution
        QVERIFY(v.certain);
        QVERIFY(v.reason.contains("HDMI-A-1"));
    }

    void aSleepingPanelStillCountsAsPresent()
    {
        QTemporaryDir root; // a handheld at 1080p with its screen blanked: enabled reads "disabled"
        connector(root, "eDP-1", "connected", "disabled", 10, 15);
        connector(root, "DP-1", "disconnected", "disabled");
        const auto v = DisplayInfo::classify(DisplayInfo::readOutputs(root.path()), QSize(1920, 1080));
        QVERIFY(!v.tv);
        QVERIFY(v.certain);
    }

    void aBoxWithoutAPanelIsATvEvenAsleep()
    {
        QTemporaryDir root;
        connector(root, "HDMI-A-1", "connected", "disabled", 121, 68);
        const auto v = DisplayInfo::classify(DisplayInfo::readOutputs(root.path()), QSize(1280, 800));
        QVERIFY(v.tv);
        QVERIFY(v.certain);
    }

    void bothConnectedAndUnclearIsAGuessFromTheScreenSize()
    {
        for (const char *state : { "enabled", "disabled" }) { // both showing, or both asleep
            QTemporaryDir root;
            connector(root, "eDP-1", "connected", state);
            connector(root, "DP-1", "connected", state);
            const auto outs = DisplayInfo::readOutputs(root.path());
            const auto deck = DisplayInfo::classify(outs, QSize(1280, 800));
            QVERIFY(!deck.tv);
            QVERIFY(!deck.certain);
            QVERIFY(DisplayInfo::classify(outs, QSize(1920, 1080)).tv);
        }
    }

    void noInformationFallsBackToTheScreenSize()
    {
        const auto outs = DisplayInfo::readOutputs(QStringLiteral("/nonexistent"));
        QVERIFY(outs.isEmpty());
        QVERIFY(!DisplayInfo::classify(outs, QSize(1280, 800)).tv);
        QVERIFY(DisplayInfo::classify(outs, QSize(3840, 2160)).tv);
        QVERIFY(!DisplayInfo::classify(outs, QSize(3840, 2160)).certain);
    }

    void edidWithoutASizeIsNotGuessed()
    {
        QTemporaryDir root;
        connector(root, "HDMI-A-1", "connected", "enabled", 16, 0); // byte 22 = 0: an aspect ratio, not a size
        QCOMPARE(DisplayInfo::readOutputs(root.path()).constFirst().widthCm, 0);
    }

    void describesAnOutput()
    {
        QCOMPARE(DisplayInfo::describe({ "eDP-1", true, true, true, 10, 15 }), QStringLiteral("eDP-1: in use, 10 × 15 cm"));
        QCOMPARE(DisplayInfo::describe({ "DP-1", false, false, false, 0, 0 }), QStringLiteral("DP-1: not connected"));
        QCOMPARE(DisplayInfo::describe({ "HDMI-A-1", true, false, false, 0, 0 }), QStringLiteral("HDMI-A-1: connected, off"));
    }
};

QTEST_GUILESS_MAIN(TstDisplayInfo)
#include "tst_displayinfo.moc"
