#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>

#include "core/AppSettings.h"
#include "core/DisplayInfo.h"
#include <QSettings>
#include <QStandardPaths>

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
    void initTestCase() { QStandardPaths::setTestModeEnabled(true); }

    // How far you sit: what you set wins, and Auto follows the screen check (Close or Couch, never Desk).
    void distanceFollowsTheSetting()
    {
        for (const bool tv : {false, true}) {
            QCOMPARE(DisplayInfo::distanceFor("close", tv), QStringLiteral("close"));
            QCOMPARE(DisplayInfo::distanceFor("desk", tv), QStringLiteral("desk"));
            QCOMPARE(DisplayInfo::distanceFor("couch", tv), QStringLiteral("couch"));
        }
    }

    void autoFollowsTheScreenCheck()
    {
        for (const QString &s : {QStringLiteral("auto"), QString(), QStringLiteral("nonsense")}) {
            QCOMPARE(DisplayInfo::distanceFor(s, true), QStringLiteral("couch"));
            QCOMPARE(DisplayInfo::distanceFor(s, false), QStringLiteral("close"));
        }
    }

    // The text scale is the distance's base plus the size's step, kept in range.
    void textScaleByDistanceAndSize()
    {
        QCOMPARE(DisplayInfo::textScaleFor("close", "default"), 1.0);
        QCOMPARE(DisplayInfo::textScaleFor("desk", "default"), 1.0);
        QCOMPARE(DisplayInfo::textScaleFor("couch", "default"), 1.1);
        QCOMPARE(DisplayInfo::textScaleFor("couch", "largest"), 1.3);
        QCOMPARE(DisplayInfo::textScaleFor("close", "smaller"), 0.9);
        QCOMPARE(DisplayInfo::textScaleFor("close", "larger"), 1.1);
        QCOMPARE(DisplayInfo::textScaleFor("close", "nonsense"), 1.0);
        QCOMPARE(DisplayInfo::textScaleFor("nowhere", "default"), 1.0);
        for (const QString &d : {QStringLiteral("close"), QStringLiteral("desk"), QStringLiteral("couch")}) {
            for (const QString &s :
                 {QStringLiteral("smaller"), QStringLiteral("default"), QStringLiteral("larger"), QStringLiteral("largest")}) {
                const double v = DisplayInfo::textScaleFor(d, s);
                QVERIFY2(v >= 0.8 && v <= 1.4, qPrintable(d + " " + s));
            }
        }
    }

    // Interface size was Auto, Default, Large or Larger (absolute); it is now a step from the distance's base, once.
    void oldTextSizesMigrate()
    {
        const QList<QPair<QString, QString>> cases{
            {"auto", "default"}, {"default", "default"}, {"large", "larger"}, {"larger", "largest"}};
        for (const auto &c : cases) {
            {
                QSettings raw;
                raw.setValue("ui/textSize", c.first);
                raw.remove("ui/textSizeMigrated");
            }
            AppSettings a;
            QCOMPARE(a.textSize(), c.second);
            AppSettings again; // a second start must not step "larger" up to "largest"
            QCOMPARE(again.textSize(), c.second);
        }
        {
            QSettings raw;
            raw.remove("ui/textSize");
            raw.remove("ui/textSizeMigrated");
        }
        AppSettings fresh;
        QCOMPARE(fresh.textSize(), QStringLiteral("default"));
    }

    // What the old Display setting held becomes the distance it meant, once.
    void oldDisplayValuesMigrate()
    {
        {
            AppSettings a;
            a.setDisplay("handheld");
        }
        {
            AppSettings b;
            QCOMPARE(b.display(), QStringLiteral("close"));
            b.setDisplay("tv");
        }
        {
            AppSettings c;
            QCOMPARE(c.display(), QStringLiteral("couch"));
            c.setDisplay("desk");
        }
        {
            AppSettings d;
            QCOMPARE(d.display(), QStringLiteral("desk"));
            d.setDisplay("auto");
        }
        {
            AppSettings e;
            QCOMPARE(e.display(), QStringLiteral("auto"));
        }
    }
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
        for (const char *state : {"enabled", "disabled"}) { // both showing, or both asleep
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
        QCOMPARE(DisplayInfo::describe({"eDP-1", true, true, true, 10, 15}), QStringLiteral("eDP-1: in use, 10 × 15 cm"));
        QCOMPARE(DisplayInfo::describe({"DP-1", false, false, false, 0, 0}), QStringLiteral("DP-1: not connected"));
        QCOMPARE(DisplayInfo::describe({"HDMI-A-1", true, false, false, 0, 0}), QStringLiteral("HDMI-A-1: connected, off"));
    }
};

QTEST_GUILESS_MAIN(TstDisplayInfo)
#include "tst_displayinfo.moc"
