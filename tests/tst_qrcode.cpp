#include <utility>

#include <QTest>

#include "core/QrCode.h"

class TstQrCode : public QObject {
    Q_OBJECT
    QrCode qr;

private slots:
    void shortTextIsASmallCode()
    {
        const int n = qr.modules("http://192.168.1.20:48211/aB3dE");
        QVERIFY2(n >= 21 && n <= 41 && (n - 17) % 4 == 0, qPrintable(QString::number(n)));
    }

    void emptyText()
    {
        QCOMPARE(qr.modules(""), 0);
        QVERIFY(qr.pathData("").isEmpty());
    }

    void tooLongTextGivesNothing()
    {
        const QString huge(5000, QLatin1Char('x'));
        QCOMPARE(qr.modules(huge), 0);
        QVERIFY(qr.pathData(huge).isEmpty());
    }

    void deterministic() { QCOMPARE(qr.pathData("http://10.0.0.2:5000/x"), qr.pathData("http://10.0.0.2:5000/x")); }

    // The three corner finder squares are dark along their outer ring.
    void finderSquares()
    {
        const QString d = qr.pathData("http://10.0.0.2:5000/x");
        const int n = qr.modules("http://10.0.0.2:5000/x");
        for (const auto &xy : {std::pair{0, 0}, std::pair{6, 0}, std::pair{0, 6}, std::pair{n - 1, 0}, std::pair{0, n - 1}})
            QVERIFY2(d.contains(QStringLiteral("M%1 %2h1v1h-1z").arg(xy.first).arg(xy.second)),
                     qPrintable(QStringLiteral("%1,%2").arg(xy.first).arg(xy.second)));
    }
};

QTEST_GUILESS_MAIN(TstQrCode)
#include "tst_qrcode.moc"
