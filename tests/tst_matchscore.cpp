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
        QTest::newRow("festival year, one off")
            << "Black Bear" << 2021 << "Black Bear" << "Black Bear" << 2020 << 0 << true << 90;
        QTest::newRow("article and punctuation")
            << "Innocents" << 2021 << "The Innocents" << "De uskyldige" << 2021 << 0 << true << 100;
        QTest::newRow("same title, other year (a remake)")
            << "Solaris" << 1972 << "Solaris" << "Solaris" << 2002 << 0 << false << 60;
        QTest::newRow("unrelated popular result")
            << "Smiley Face" << 2007 << "Face/Off" << "Face/Off" << 1997 << 0 << false << 18;
        QTest::newRow("accents") << "Amelie" << 2001 << "Amélie" << "Le Fabuleux Destin d'Amélie Poulain" << 2001 << 0 << true
                                 << 98;
        QTest::newRow("letters without an accent mark")
            << "Smultronstallet Osterbro Strasse" << 1957 << "Smultronstället Østerbro Straße"
            << "" << 1957 << 0 << true << 98;
        QTest::newRow("roman number") << "Rocky 2" << 1979 << "Rocky II" << "Rocky II" << 1979 << 0 << true << 98;
        QTest::newRow("roman letter") << "Rocky 5" << 1990 << "Rocky V" << "Rocky V" << 1990 << 0 << true << 98;
        QTest::newRow("number word") << "Ocean's 11" << 2001 << "Ocean's Eleven" << "Ocean's Eleven" << 2001 << 0 << true << 98;
        QTest::newRow("dropped apostrophe") << "Charlottes Web" << 2006 << "Charlotte's Web" << "Charlotte's Web" << 2006 << 0
                                            << true << 98;
        QTest::newRow("dropped hyphen") << "Spiderman" << 2002 << "Spider-Man" << "Spider-Man" << 2002 << 0 << true << 98;
        QTest::newRow("raised number") << "Alien 3" << 1992 << "Alien³" << "Alien³" << 1992 << 0 << true << 98;
        QTest::newRow("a letter that starts a title is no number") << "10" << 2022 << "X" << "X" << 2022 << 0 << false << 40;
        QTest::newRow("other number") << "Rocky 2" << 1979 << "Rocky III" << "Rocky III" << 1979 << 0 << false << 58;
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

    void shortTitles_data()
    {
        QTest::addColumn<QString>("want");
        QTest::addColumn<QString>("full");
        QTest::addColumn<bool>("isShort");
        QTest::newRow("colon") << "Borat" << "Borat: Cultural Learnings of America" << true;
        QTest::newRow("or, bracket") << "Birdman" << "Birdman or (The Unexpected Virtue of Ignorance)" << true;
        QTest::newRow("or, colon") << "Dr Strangelove" << "Dr. Strangelove or: How I Learned to Stop Worrying" << true;
        QTest::newRow("accent") << "Leon" << "Léon: The Professional" << true;
        QTest::newRow("dash") << "Mission Impossible" << "Mission: Impossible - Fallout" << true;
        QTest::newRow("only a first word") << "Heat" << "Heat Wave" << false;
        QTest::newRow("or inside a title") << "Truth" << "Truth or Dare" << false;
        QTest::newRow("hyphen") << "Spider" << "Spider-Man" << false;
        QTest::newRow("same title") << "Heat" << "Heat" << false;
        QTest::newRow("no title") << "" << ": Subtitle" << false;
    }
    void shortTitles()
    {
        QFETCH(QString, want);
        QFETCH(QString, full);
        QTEST(MatchScore::isShortTitle(want, full), "isShort");
    }

    void lengths_data()
    {
        QTest::addColumn<double>("file");
        QTest::addColumn<int>("film");
        QTest::addColumn<bool>("tooShort");
        QTest::addColumn<bool>("fits");
        QTest::newRow("clip") << 2.0 << 170 << true << false;
        QTest::newRow("just under half") << 84.9 << 170 << true << false;
        QTest::newRow("half") << 85.0 << 170 << false << true;
        QTest::newRow("longer cut") << 200.0 << 170 << false << true;
        QTest::newRow("short film") << 30.0 << 29 << false << true;
        QTest::newRow("much longer than the film") << 40.0 << 5 << false << false;
        QTest::newRow("file's length unknown") << 0.0 << 170 << false << false;
        QTest::newRow("film's length unknown") << 2.0 << 0 << false << false;
    }
    void lengths()
    {
        QFETCH(double, file);
        QFETCH(int, film);
        QTEST(MatchScore::tooShort(file, film), "tooShort");
        QTEST(MatchScore::fits(file, film), "fits");
    }
};

QTEST_GUILESS_MAIN(TstMatchScore)
#include "tst_matchscore.moc"
