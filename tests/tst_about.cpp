#include "About.h"

#include <QFile>
#include <QRegularExpression>
#include <QTest>
#include <clocale>

class TestAbout : public QObject {
    Q_OBJECT
private:
    About m_about;

    QVariantMap credit(const QString &name) const
    {
        const QVariantList all = m_about.credits();
        for (const QVariant &v : all)
            if (v.toMap().value("name").toString() == name)
                return v.toMap();
        return {};
    }

private slots:
    void initTestCase() { std::setlocale(LC_NUMERIC, "C"); } // libmpv requires it

    void runtimeVersions()
    {
        static const QRegularExpression number(QStringLiteral("^\\d+\\.\\d+"));
        QCOMPARE(m_about.qtVersion(), QString::fromLatin1(qVersion()));
        QVERIFY2(number.match(m_about.mpvVersion()).hasMatch(), qPrintable(m_about.mpvVersion()));
        QVERIFY2(!m_about.ffmpegVersion().isEmpty(), "FFmpeg version");
        QVERIFY(!m_about.ffmpegVersion().startsWith('n'));
        QVERIFY2(number.match(credit("SQLite").value("version").toString()).hasMatch(), "SQLite version");
    }

    void everyCreditHasALicense()
    {
        for (const char *name :
             {"mpv", "FFmpeg", "Qt", "SDL", "libass", "libplacebo", "libdvdread", "libdvdnav", "libbluray", "libudfread",
              "uchardet", "libXpresent", "libdisplay-info", "yt-dlp", "SQLite", "Inter", "Tabler Icons", "UI SFX"})
            QVERIFY2(!credit(QLatin1String(name)).value("license").toString().isEmpty(), name);
    }

    // The bundled libraries' versions are written down in About.cpp: they must say what the manifest builds.
    void bundledVersionsMatchTheManifest()
    {
        QFile file(QStringLiteral(KINAZALA_MANIFEST));
        QVERIFY(file.open(QIODevice::ReadOnly));
        const QString manifest = QString::fromUtf8(file.readAll());
        static const QRegularExpression module(QStringLiteral("^  - name: (\\S+)$(.*?)(?=^  - name: |\\z)"),
                                               QRegularExpression::MultilineOption
                                                   | QRegularExpression::DotMatchesEverythingOption);
        static const QRegularExpression version(QStringLiteral("(?:tag: \\D*|releases/download/)(\\d[\\d.]*)"));
        int checked = 0;
        for (auto it = module.globalMatch(manifest); it.hasNext();) {
            const auto m = it.next();
            const QString name = m.captured(1);
            if (name == "kinazala" || name == "mpv") // the app itself; mpv's version is read from the library
                continue;
            const QVariantMap entry = credit(name);
            QVERIFY2(!entry.isEmpty(), qPrintable("no credit for " + name));
            QCOMPARE(entry.value("version").toString(), version.match(m.captured(2)).captured(1));
            ++checked;
        }
        QCOMPARE(checked, 10);
    }
};

QTEST_GUILESS_MAIN(TestAbout)

#include "tst_about.moc"
