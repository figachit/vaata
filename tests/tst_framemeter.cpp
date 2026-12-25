#include <QJsonObject>
#include <QTest>

#include "FrameMeter.h"

class TstFrameMeter : public QObject {
    Q_OBJECT

private slots:
    // 98 frames on time at 60 Hz, one two refreshes long and one long hitch.
    void countsLateFrames()
    {
        QList<double> gaps(98, 16.7);
        gaps << 33.3 << 120.0;
        const QJsonObject s = FrameMeter::summary(gaps, 1000.0 / 60);
        QCOMPARE(s["frames"].toInt(), 100);
        QCOMPARE(s["median"].toDouble(), 16.7);
        QCOMPARE(s["p99"].toDouble(), 33.3);
        QCOMPARE(s["worst"].toDouble(), 120.0);
        QCOMPARE(s["missed"].toInt(), 2);
    }
    void noFrames() { QCOMPARE(FrameMeter::summary({}, 16.7)["frames"].toInt(), 0); }
};

QTEST_GUILESS_MAIN(TstFrameMeter)
#include "tst_framemeter.moc"
