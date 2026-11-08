#include <QTest>

#include "core/MatchScore.h"

// The confidence score that decides whether a TMDB result is taken. Each case
// is a file's title/year against a result.
class TstMatchScore : public QObject {
    Q_OBJECT
private slots:
    void decisions_data()
    {
        QTest::addColumn<QString>("want");
        QTest::addColumn<int>("wantYear");
        QTest::addColumn<QString>("name");
        QTest::addColumn<QString>("original");
        QTest::addColumn<int>("year");
        QTest::addColumn<int>("rank");
        QTest::addColumn<bool>("accepted");
        QTest::addColumn<int>("expected");

        QTest::newRow("same title and year") << "Heat" << 1995 << "Heat" << "Heat" << 1995 << 0 << true << 100;
        QTest::newRow("same title, no year in the name") << "Gilda" << 0 << "Gilda" << "Gilda" << 1946 << 0 << true << 80;
        QTest::newRow("original title matches") << "Golod" << 2008 << "Hunger" << "Golod" << 2008 << 0 << true << 100;
        QTest::newRow("festival year, one off") << "Black Bear" << 2021 << "Black Bear" << "Black Bear" << 2020 << 0 << true << 90;
        QTest::newRow("article and punctuation") << "Innocents" << 2021 << "The Innocents" << "De uskyldige" << 2021 << 0
                                                 << true << 100;
        QTest::newRow("same title, other year (a remake)")
            << "Solaris" << 1972 << "Solaris" << "Solaris" << 2002 << 0 << false << 60;
        QTest::newRow("unrelated popular result") << "Smiley Face" << 2007 << "Face/Off" << "Face/Off" << 1997 << 0
                                                  << false << 18;
        QTest::newRow("home video") << "VID 20230514 181203" << 0 << "Vid" << "Vid" << 2019 << 0 << false << 38;
    }
    void decisions()
    {
        QFETCH(QString, want);
        QFETCH(int, wantYear);
        QFETCH(QString, name);
        QFETCH(QString, original);
        QFETCH(int, year);
        QFETCH(int, rank);
        QFETCH(bool, accepted);
        QFETCH(int, expected);
        const int s = MatchScore::score(want, wantYear, name, original, year, rank);
        QCOMPARE(s, expected);
        QCOMPARE(s >= MatchScore::kAccept, accepted);
    }
};

QTEST_GUILESS_MAIN(TstMatchScore)
#include "tst_matchscore.moc"
