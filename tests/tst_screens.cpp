#include <QAbstractItemModel>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QImage>
#include <QJSValue>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickWindow>
#include <QRandomGenerator>
#include <QScopeGuard>
#include <QSettings>
#include <QSignalSpy>
#include <QSqlDatabase>
#include <QSqlQuery>
#include <QStandardPaths>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QTest>
#include <QThreadPool>
#include <memory>

#include "About.h"
#include "ArtImageProvider.h"
#include "FakeTmdb.h"
#include "LibraryHelpers.h"
#include "MediaControls.h"
#include "SeekImageProvider.h"
#include "core/AppSettings.h"
#include "core/Backup.h"
#include "core/DisplayInfo.h"
#include "core/Library.h"
#include "core/PhoneEntry.h"
#include "core/QrCode.h"
#include "input/CecDevice.h"
#include "input/FocusFollow.h"
#include "input/KeyInjector.h"
#include "player/TrailerResolver.h"
#include "subs/OpenSubtitlesClient.h"

namespace {
QStringList qmlWarnings;
QtMessageHandler before = nullptr;
void collect(QtMsgType type, const QMessageLogContext &context, const QString &message)
{
    if (type != QtDebugMsg && type != QtInfoMsg && message.contains(QLatin1String(".qml:")))
        qmlWarnings.append(message);
    before(type, context, message);
}

class SoundsStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool suppressed MEMBER m_suppressed)
public:
    using QObject::QObject;
    Q_INVOKABLE void input() { }
    Q_INVOKABLE void play(const QString &) { }
    Q_INVOKABLE void notify(const QString &) { }

private:
    bool m_suppressed = false;
};

class InhibitorStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool active MEMBER m_active NOTIFY activeChanged)
public:
    using QObject::QObject;
signals:
    void activeChanged();

private:
    bool m_active = false;
};

class GamepadStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool connected MEMBER m_connected CONSTANT)
    Q_PROPERTY(QString name MEMBER m_name CONSTANT)
    Q_PROPERTY(QString style MEMBER m_style CONSTANT)
public:
    using QObject::QObject;

private:
    bool m_connected = true;
    QString m_name = QStringLiteral("Steam Deck"), m_style = QStringLiteral("deck");
};

class UpdatesStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool supported MEMBER supported CONSTANT)
    Q_PROPERTY(QString state MEMBER state NOTIFY changed)
    Q_PROPERTY(QString version MEMBER version NOTIFY changed)
    Q_PROPERTY(int progress MEMBER progress NOTIFY changed)
public:
    using QObject::QObject;
    Q_INVOKABLE void check() { ++checks; }
    Q_INVOKABLE void install()
    {
        ++installs;
        become("asking");
    }
    void become(const QString &to, const QString &result = {})
    {
        state = to;
        emit changed();
        if (!result.isEmpty())
            emit finished(result);
    }
    bool supported = true;
    QString state, version = QStringLiteral("1.0.0-alpha.2");
    int progress = 0, checks = 0, installs = 0;
signals:
    void changed();
    void finished(const QString &result);
};

// The real Main.qml on a real library, as main.cpp starts it.
class App {
public:
    explicit App(const QTemporaryDir &data, bool gaming = false)
        : library(&settings, data.path() + "/data", data.path() + "/cache")
        , cec(&keys)
        , opensubs(&settings)
        , displayInfo(&settings)
        , backup(data.path() + "/data", data.path() + "/cache", QSettings().fileName())
        , about(&settings)
    {
        QQmlContext *c = engine.rootContext();
        const QList<QPair<const char *, QObject *>> objects{
            {"settings", &settings},     {"about", &about},       {"displayInfo", &displayInfo},
            {"library", &library},       {"phoneEntry", &phone},  {"qr", &qr},
            {"backup", &backup},         {"gamepad", &gamepad},   {"cec", &cec},
            {"keyInjector", &keys},      {"sounds", &sounds},     {"inhibitor", &inhibitor},
            {"opensubs", &opensubs},     {"trailers", &trailers}, {"updates", &updates},
            {"seekFrames", &seekFrames},
        };
        for (const auto &[name, object] : objects)
            c->setContextProperty(QLatin1String(name), object);
        c->setContextProperty("mediaControls", &mediaControls);
        c->setContextProperty("appName", "Vaata");
        c->setContextProperty("appVersion", "1.0");
        c->setContextProperty("gamingMode", gaming);
        for (const char *no : {"startGallery", "startFullScreen", "launchedFromSteam"})
            c->setContextProperty(QLatin1String(no), false);
        engine.addImageProvider(QStringLiteral("art"), new ArtImageProvider(&library));
        engine.addImageProvider(QStringLiteral("seek"), new SeekImageProvider(&seekFrames));
        engine.addImportPath(QStringLiteral(VAATA_QMLTEST_DIR));
        scan(library);
        engine.loadFromModule("Vaata", "Main");
        window = engine.rootObjects().isEmpty() ? nullptr : qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());
        if (window && QTest::qWaitForWindowExposed(window)) {
            window->requestActivate();
            (void)QTest::qWaitForWindowActive(window);
        }
    }
    QObject *find(const QString &type, const QObject *in = nullptr) const
    {
        const QList<QObject *> all = (in ? in : window)->findChildren<QObject *>();
        for (QObject *o : all)
            if (QString::fromLatin1(o->metaObject()->className()).startsWith(type + QLatin1String("_QMLTYPE")))
                return o;
        return nullptr;
    }
    QQuickItem *page() const
    {
        const QList<QObject *> all = window->findChildren<QObject *>();
        for (QObject *o : all)
            if (o->inherits("QQuickStackView"))
                return qvariant_cast<QQuickItem *>(o->property("currentItem"));
        return nullptr;
    }
    bool at(const QString &type) const
    {
        const QQuickItem *p = page();
        return p && p->hasActiveFocus() && QString::fromLatin1(p->metaObject()->className()).startsWith(type + "_QMLTYPE");
    }
    void press(Qt::Key key, int times = 1) const
    {
        for (int i = 0; i < times; ++i)
            QTest::keyClick(window, key);
    }
    void type(const QString &text) const
    {
        for (const QChar c : text)
            QTest::keyClick(window, c.toLatin1());
    }
    void call(const char *function, const QVariantList &args = {}) const
    {
        QJSValueList js;
        QJSEngine *e = qjsEngine(window);
        for (const QVariant &a : args)
            js << e->toScriptValue(a);
        const QJSValue r = e->newQObject(window).property(QLatin1String(function)).callWithInstance(e->newQObject(window), js);
        QQmlEngine::setObjectOwnership(window, QQmlEngine::CppOwnership);
        QVERIFY2(!r.isError(), qPrintable(r.toString()));
    }
    QString focusText() const
    {
        const QQuickItem *i = window->activeFocusItem();
        return i ? i->property("text").toString() : QString();
    }

    bool pressUntil(Qt::Key key, const QString &text) const
    {
        for (int i = 0; i < 12 && focusText() != text; ++i) {
            press(key);
            QTest::qWait(20);
        }
        return focusText() == text;
    }

    AppSettings settings;
    Library library;
    KeyInjector keys;
    FocusFollow follow;
    CecDevice cec;
    OpenSubtitlesClient opensubs;
    TrailerResolver trailers;
    SeekFrames seekFrames;
    DisplayInfo displayInfo;
    PhoneEntry phone;
    QrCode qr;
    Backup backup;
    About about;
    SoundsStub sounds;
    InhibitorStub inhibitor;
    MediaControls mediaControls{QDBusConnection(QStringLiteral("none"))};
    GamepadStub gamepad;
    UpdatesStub updates;
    QQmlApplicationEngine engine;
    QQuickWindow *window = nullptr;
};
} // namespace

class TstScreens : public QObject {
    Q_OBJECT
    static QVariant value(const QObject *o, const char *name)
    {
        const QVariant v = o->property(name);
        return v.canConvert<QJSValue>() ? v.value<QJSValue>().toVariant() : v;
    }
    static int idOf(const QObject *o, const char *name) { return value(o, name).toMap().value("id").toInt(); }
    QTemporaryDir m_config;
    std::unique_ptr<QTemporaryDir> m_data, m_media;

    void addMedia() const
    {
        write(m_media->path(), "Heat (1995).mkv", 'h');
        write(m_media->path(), "Alien (1979).mkv", 'a');
        write(m_media->path(), "Dark/Season 1/Dark.S01E01.mkv", '1');
        write(m_media->path(), "Dark/Season 1/Dark.S01E02.mkv", '2');
        write(m_media->path(), "Dark/Season 2/Dark.S02E01.mkv", '3');
        useMedia();
    }
    void useMedia() const
    {
        AppSettings s;
        s.addRoot(m_media->path(), "auto");
        s.setSetupDone(true);
    }

private slots:
    void initTestCase()
    {
        QStandardPaths::setTestModeEnabled(true);
        QCoreApplication::setOrganizationName(QStringLiteral("vaata-tests"));
        QSettings::setPath(QSettings::NativeFormat, QSettings::UserScope, m_config.path());
        for (const char *f : {"Regular", "Medium", "SemiBold", "Bold"})
            QVERIFY(QFontDatabase::addApplicationFont(QStringLiteral(VAATA_FONTS_DIR "/Inter-%1.ttf").arg(QLatin1String(f)))
                    >= 0);
        before = qInstallMessageHandler(collect);
    }
    void init()
    {
        QSettings().clear();
        m_data = std::make_unique<QTemporaryDir>();
        m_media = std::make_unique<QTemporaryDir>();
        qmlWarnings.clear();
    }
    void cleanup() { QVERIFY2(qmlWarnings.isEmpty(), qPrintable(qmlWarnings.join('\n'))); }
    void cleanupTestCase() { qInstallMessageHandler(before); }

    void filmPlaysAndResumes()
    {
        addMedia();
        App a(*m_data);
        QVERIFY(a.window);
        QTRY_VERIFY(a.at("Home"));
        const int heat = card(a.library, "Heat").value("id").toInt();
        a.call("openDetails", {"movie", heat});
        QTRY_VERIFY(a.at("Details"));
        QTRY_COMPARE(a.focusText(), QStringLiteral("Play"));
        a.press(Qt::Key_Return);
        QTRY_VERIFY(a.at("Player"));
        QObject *mpv = a.find("MpvItem");
        QCOMPARE(mpv->property("loads").toStringList(), QStringList{m_media->filePath("Heat (1995).mkv") + " 0"});
        QVERIFY(a.inhibitor.property("active").toBool());
        QCOMPARE(a.mediaControls.now().value("title").toString(), QStringLiteral("Heat"));
        mpv->setProperty("duration", 1000);
        QMetaObject::invokeMethod(mpv, "fileLoaded");
        mpv->setProperty("position", 400);
        QTRY_VERIFY(a.find("Osd")->property("shown").toBool());
        a.press(Qt::Key_Escape);
        QVERIFY(a.at("Player"));
        a.press(Qt::Key_Escape);
        QTRY_VERIFY(a.at("Details"));
        QTRY_VERIFY(!a.inhibitor.property("active").toBool());
        QVERIFY(a.mediaControls.now().isEmpty());
        QCOMPARE(a.library.playInfo(heat).value("position").toDouble(), 400.0);
        QTRY_COMPARE(a.focusText(), QStringLiteral("Resume 6:40"));
    }

    void showOpensOnTheNextEpisode()
    {
        addMedia();
        App a(*m_data);
        const int show = card(a.library, "Dark").value("id").toInt();
        const int first = a.library.details("show", show).value("playId").toInt(), second = a.library.nextEpisode(first);
        a.library.setWatched("episode", first, true);
        a.call("openDetails", {"show", show});
        QTRY_VERIFY(a.at("Details"));
        a.press(Qt::Key_Down, 2);
        QObject *page = a.page();
        QTRY_COMPARE(idOf(page, "focusedEpisode"), second);
        a.press(Qt::Key_PageDown);
        QTRY_COMPARE(page->property("seasonIndex").toInt(), 1);
        a.press(Qt::Key_PageUp);
        QTRY_COMPARE(page->property("seasonIndex").toInt(), 0);
        a.press(Qt::Key_F2);
        QTRY_VERIFY(a.library.details("show", show).value("playId").toInt() == a.library.nextEpisode(second));
        a.press(Qt::Key_Return);
        QTRY_VERIFY(a.at("Player"));
        a.press(Qt::Key_MediaNext);
        const QStringList loads = a.find("MpvItem")->property("loads").toStringList();
        QCOMPARE(loads.size(), 2);
        QVERIFY(loads.last().contains("S02E01"));
    }

    void theGridFillsRowByRow_data()
    {
        QTest::addColumn<bool>("still");
        QTest::newRow("while it slides") << false;
        QTest::newRow("at once with Reduce motion") << true;
    }
    void theGridFillsRowByRow()
    {
        QFETCH(const bool, still);
        for (int i = 0; i < 80; ++i)
            write(m_media->path(), QStringLiteral("Film %1 (19%2).mkv").arg(i).arg(i % 60 + 40), char('a' + i % 26));
        useMedia();
        App a(*m_data);
        a.settings.setReduceMotion(still);
        a.window->resize(1280, 800);
        QTRY_VERIFY(a.at("Home"));
        const auto *grid = qvariant_cast<QQuickItem *>(a.page()->property("grid"));
        const QSignalSpy added(value(grid, "model").value<QAbstractItemModel *>(), &QAbstractItemModel::rowsInserted);
        QMetaObject::invokeMethod(a.page(), "enterBrowse", Q_ARG(QVariant, QStringLiteral("all")));
        QTRY_VERIFY(!added.isEmpty());
        // A change in the library meanwhile.
        QMetaObject::invokeMethod(a.page(), "loadGrid", Q_ARG(QVariant, false));
        QTRY_COMPARE(grid->property("count").toInt(), 80);
        const int columns = grid->property("columns").toInt();
        QCOMPARE(added.first().at(2).toInt() + 1, still ? 80 : columns);
        if (!still)
            QCOMPARE(added.at(1).at(2).toInt() + 1, 2 * columns);
        QCOMPARE(grid->property("currentIndex").toInt(), 0);
    }

    void theTopCoversLoadFirst_data()
    {
        QTest::addColumn<bool>("downloaded");
        QTest::newRow("beside the film") << false;
        QTest::newRow("from TMDB") << true;
    }
    void theTopCoversLoadFirst()
    {
        QFETCH(const bool, downloaded);
        QThreadPool *pool = QThreadPool::globalInstance();
        const auto threads = qScopeGuard([pool, n = pool->maxThreadCount()]() { pool->setMaxThreadCount(n); });
        pool->setMaxThreadCount(2);
        const QString cover = m_data->filePath("cover.jpg"), images = m_data->path() + "/cache/images";
        // Noise, so it takes a while to decode.
        QImage noise(800, 1200, QImage::Format_RGB32);
        QRandomGenerator(1).fillRange(reinterpret_cast<quint32 *>(noise.bits()), noise.sizeInBytes() / 4);
        QVERIFY(noise.save(cover));
        QVERIFY(QDir().mkpath(images));
        for (int i = 0; i < 40; ++i) {
            const QString name = QStringLiteral("Film %1 (1990)").arg(i, 2, 10, QLatin1Char('0'));
            write(m_media->path(), name + '/' + name + ".mkv", char('a' + i % 26));
            QVERIFY(QFile::copy(cover,
                                downloaded ? QStringLiteral("%1/w342_%2.jpg").arg(images).arg(i)
                                           : m_media->filePath(name + "/poster.jpg")));
        }
        useMedia();
        App a(*m_data);
        if (downloaded) {
            QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
            QVERIFY(
                q.exec("UPDATE items SET meta_state=1, poster_path='/' || CAST(substr(guess_title, 6) AS INTEGER) || '.jpg'"));
            a.library.setWatched("movie", card(a.library, "Film 39").value("id").toInt(), true);
        }
        a.window->resize(1280, 800);
        QTRY_VERIFY(a.at("Home"));
        QTest::qWait(500);
        QMetaObject::invokeMethod(a.page(), "enterBrowse", Q_ARG(QVariant, QStringLiteral("all")));
        auto *grid = qvariant_cast<QQuickItem *>(a.page()->property("grid"));
        const int columns = grid->property("columns").toInt();
        QList<int> order;
        bool loading = false;
        const auto look = [&]() {
            loading = false;
            for (int i = 0; i < 40; ++i) {
                QQuickItem *cell = nullptr;
                QMetaObject::invokeMethod(grid, "itemAtIndex", Q_RETURN_ARG(QQuickItem *, cell), Q_ARG(int, i));
                const auto parts = cell ? cell->findChildren<QQuickItem *>() : QList<QQuickItem *>();
                for (const QQuickItem *part : parts) {
                    if (!part->property("shownSource").isValid())
                        continue;
                    loading = loading || part->property("status").toInt() == 2;
                    if (part->property("shown").toBool() && !order.contains(i))
                        order.append(i);
                }
            }
            return order.size() >= 3 * columns;
        };
        QElapsedTimer t;
        t.start();
        while (!look() && t.elapsed() < 10000)
            QTest::qWait(1);
        QStringList seen;
        for (const int i : std::as_const(order))
            seen << QString::number(i);
        int last = 0;
        for (int i = 0; i < columns; ++i) {
            QVERIFY2(order.contains(i), qPrintable(seen.join(' ')));
            last = qMax(last, int(order.indexOf(i)));
        }
        // The threads take the first requests before the rest has come.
        QVERIFY2(last < columns + 2 * pool->maxThreadCount(), qPrintable(seen.join(' ')));
        // Closing the app sooner leaks what is still being decoded.
        QTRY_VERIFY(look() && !loading);
    }

    void arrowBringsTheFocusedCoverBack()
    {
        for (int i = 0; i < 40; ++i)
            write(m_media->path(), QStringLiteral("Film %1 (19%2).mkv").arg(i).arg(i + 40), char('a' + i));
        useMedia();
        App a(*m_data);
        a.window->resize(1280, 800);
        QTRY_VERIFY(a.at("Home"));
        QMetaObject::invokeMethod(a.page(), "enterBrowse", Q_ARG(QVariant, QStringLiteral("all")));
        auto *grid = qvariant_cast<QQuickItem *>(a.page()->property("grid"));
        QTRY_COMPARE(grid->property("count").toInt(), 40);
        const auto inView = [grid]() {
            const auto *cover = qvariant_cast<QQuickItem *>(grid->property("currentItem"));
            const double top = cover->y() - grid->property("contentY").toDouble();
            return top >= 0 && top + cover->height() <= grid->height();
        };
        grid->forceActiveFocus();
        grid->setProperty("currentIndex", 39);
        QTRY_VERIFY(inView());
        for (const Qt::Key key : {Qt::Key_Down, Qt::Key_Right}) {
            QTest::qWait(300);
            grid->setProperty("contentY", grid->property("contentY").toDouble() - 400);
            QVERIFY(!inView());
            a.press(key);
            QTRY_VERIFY(inView());
            QCOMPARE(grid->property("currentIndex").toInt(), 39);
        }
    }

    void firstStartSetsUp()
    {
        const QByteArray home = qgetenv("HOME");
        const auto back = qScopeGuard([&]() {
            qputenv("HOME", home);
            qunsetenv("VAATA_TMDB_BASE");
        });
        qputenv("HOME", m_media->path().toUtf8());
        write(m_media->path(), "Videos/Heat (1995).mkv", 'h');
        const FakeTmdb tmdb;
        qputenv("VAATA_TMDB_BASE", tmdb.base());
        App a(*m_data);
        QObject *setup = a.find("SetupWizard");
        QTRY_VERIFY(setup->property("shown").toBool());
        QTRY_COMPARE(a.focusText(), QStringLiteral("Get started"));
        a.press(Qt::Key_Return);
        QCOMPARE(setup->property("name").toString(), QStringLiteral("distance"));
        QVERIFY(a.pressUntil(Qt::Key_Down, "Continue"));
        a.press(Qt::Key_Return);
        QCOMPARE(setup->property("name").toString(), QStringLiteral("folders"));
        QVERIFY(!setup->property("canGo").toBool());
        // By name: the first place may be a real drive of this machine.
        const QString videos = m_media->filePath("Videos");
        QMetaObject::invokeMethod(setup, "toggle", QVariant(videos));
        QVERIFY(a.pressUntil(Qt::Key_Down, "Continue"));
        a.press(Qt::Key_Return);
        QCOMPARE(setup->property("name").toString(), QStringLiteral("tmdb"));
        QCOMPARE(a.settings.roots().size(), 1);
        QCOMPARE(a.settings.roots().first().toMap().value("path").toString(), videos);
        QVERIFY(!setup->property("canGo").toBool());
        // This machine may have no address a phone can reach.
        setup->setProperty("typing", false);
        QObject *panel = a.find("PhonePanel", setup);
        panel->setProperty("hintAfter", 50);
        QVERIFY(a.phone.startOn(QHostAddress::LocalHost));
        QCOMPARE(panel->property("status").toString(), QStringLiteral("Waiting for your phone on the same Wi-Fi"));
        QTRY_VERIFY(panel->property("status").toString().contains(QString::number(a.phone.port())));
        QTcpSocket phone;
        phone.connectToHost(QHostAddress::LocalHost, quint16(a.phone.port()));
        phone.write("GET " + QUrl(a.phone.url()).path().toUtf8() + " HTTP/1.1\r\n\r\n");
        QTRY_VERIFY(panel->property("status").toString().startsWith(QStringLiteral("Phone connected")));
        a.phone.stop();
        emit a.phone.received("0123456789abcdef0123456789abcdef", {});
        QTRY_VERIFY(setup->property("canGo").toBool());
        QTRY_COMPARE(a.focusText(), QStringLiteral("Continue"));
        a.press(Qt::Key_Return);
        QCOMPARE(setup->property("name").toString(), QStringLiteral("subs"));
        a.press(Qt::Key_F1);
        QCOMPARE(setup->property("name").toString(), QStringLiteral("updates"));
        QTRY_COMPARE(a.focusText(), QStringLiteral("Allow updates"));
        a.press(Qt::Key_Return);
        QCOMPARE(a.updates.installs, 1);
        QCOMPARE(a.focusText(), QStringLiteral("Waiting for your answer"));
        a.settings.setUpdatesAllowed("yes");
        a.updates.become("current", "nothing");
        QTRY_COMPARE(a.focusText(), QStringLiteral("Finish"));
        a.press(Qt::Key_Return);
        QCOMPARE(a.updates.installs, 1);
        QCOMPARE(setup->property("name").toString(), QStringLiteral("done"));
        QVERIFY(!a.settings.setupDone());
        QTRY_COMPARE(a.focusText(), QStringLiteral("Open library"));
        a.press(Qt::Key_Return);
        QVERIFY(a.settings.setupDone());
        QTRY_VERIFY(a.at("Home"));
        QTRY_VERIFY(!card(a.library, "Heat").isEmpty());
    }

    void homeOpensWhatIsFocused()
    {
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        QObject *home = a.page();
        a.press(Qt::Key_Right);
        const int id = idOf(home, "focusedCard");
        QVERIFY(id > 0);
        a.press(Qt::Key_Return);
        QTRY_VERIFY(a.at("Details"));
        QCOMPARE(a.page()->property("itemId").toInt(), id);
        a.press(Qt::Key_Escape);
        QTRY_VERIFY(a.at("Home"));
        QCOMPARE(idOf(home, "focusedCard"), id);
        a.press(Qt::Key_PageDown);
        QTRY_VERIFY(home->property("browsing").toBool());
        QCOMPARE(home->property("tab").toString(), QStringLiteral("all"));
        a.press(Qt::Key_PageDown);
        QTRY_COMPARE(home->property("tab").toString(), QStringLiteral("unwatched"));
        a.press(Qt::Key_Escape);
        QTRY_VERIFY(!home->property("browsing").toBool());
        QObject *dialog = a.find("ConfirmDialog");
        a.press(Qt::Key_Escape);
        QTRY_VERIFY(dialog->property("shown").toBool());
        a.press(Qt::Key_Escape);
        QTRY_VERIFY(!dialog->property("shown").toBool());
        QTRY_VERIFY(a.at("Home"));
    }

    static QStringList titlesInRow(const QObject *home)
    {
        QStringList out;
        for (const QVariant &v : value(home, "featured").toList())
            if (v.toMap().value("type") != "more")
                out.append(v.toMap().value("title").toString());
        out.sort();
        return out;
    }
    static QStringList tabsOf(const QObject *home)
    {
        QStringList out;
        for (const QVariant &v : value(home, "tabs").toList())
            out.append(v.toMap().value("id").toString());
        return out;
    }

    void menuLeadsEverywhere()
    {
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        const QObject *home = a.page(), *menu = a.find("SideMenu");
        const auto open = [menu]() { return menu->property("shown").toBool(); };
        QCOMPARE(home->property("section").toString(), QStringLiteral("movies"));
        QCOMPARE(titlesInRow(home), (QStringList{"Alien", "Heat"}));

        a.press(Qt::Key_F3);
        QTRY_COMPARE(a.focusText(), QStringLiteral("Movies"));
        a.press(Qt::Key_Up);
        QCOMPARE(a.focusText(), QStringLiteral("Search"));
        a.press(Qt::Key_Down, 2);
        QCOMPARE(a.focusText(), QStringLiteral("Series"));
        a.press(Qt::Key_Return);
        QVERIFY(!open());
        QTRY_COMPARE(home->property("section").toString(), QStringLiteral("shows"));
        QCOMPARE(titlesInRow(home), QStringList{"Dark"});
        QTRY_COMPARE(home->property("rowIn").toReal(), 1.0);
        QTRY_VERIFY(idOf(home, "focusedCard") > 0);
        QCOMPARE(a.settings.homeSection(), QStringLiteral("shows"));

        a.press(Qt::Key_Left);
        QTRY_COMPARE(a.focusText(), QStringLiteral("Series"));
        a.press(Qt::Key_Down);
        QCOMPARE(a.focusText(), QStringLiteral("Settings"));
        a.press(Qt::Key_Return);
        QTRY_VERIFY(a.at("Settings"));
        a.press(Qt::Key_Escape);
        QTRY_VERIFY(a.at("Home"));

        for (const Qt::Key key : {Qt::Key_Escape, Qt::Key_F3, Qt::Key_Right}) {
            a.press(Qt::Key_F3);
            QTRY_VERIFY(open());
            a.press(key);
            QVERIFY(!open());
            QTRY_VERIFY(a.at("Home"));
        }
        a.press(Qt::Key_F3);
        QTRY_VERIFY(open());
        a.press(Qt::Key_F1);
        QTRY_VERIFY(a.at("Search"));
    }

    // The steps on the way to a section, and whether its title was there from the start.
    static QList<int> stepsTo(const App &a, const char *section, bool &titled)
    {
        QObject *home = a.page();
        QMetaObject::invokeMethod(home, "goSection", Q_ARG(QVariant, QString::fromLatin1(section)));
        QList<int> out;
        titled = true;
        for (QElapsedTimer t; !t.isValid() || t.elapsed() < 3000; QTest::qWait(4)) {
            if (!t.isValid())
                t.start();
            const int step = qRound(home->property("rowStep").toReal()), sign = (step > 0) - (step < 0);
            if (sign != 0 && (out.isEmpty() || out.last() != sign))
                out.append(sign);
            const bool there = home->property("section").toString() == QLatin1String(section);
            if (there && value(home, "infoCard").toMap().isEmpty())
                titled = false;
            if (there && home->property("rowIn").toReal() == 1 && step == 0)
                return out;
        }
        out.append(99);
        return out;
    }
    void aSectionStepsInTheOrderOfTheMenu()
    {
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        // The title must not wait for a backdrop that takes long to load.
        const QString big = m_data->filePath("big.png");
        QVERIFY(QImage(6000, 3400, QImage::Format_RGB32).save(big));
        QSqlQuery q(QSqlDatabase::database(QStringLiteral("vaata")));
        QVERIFY(q.exec(QStringLiteral("UPDATE shows SET fanart='%1'").arg(big)));
        QTRY_VERIFY(idOf(a.page(), "infoCard") > 0);
        bool titled = false;
        QCOMPARE(stepsTo(a, "shows", titled), (QList<int>{-1, 1}));
        QVERIFY(titled);
        QCOMPARE(stepsTo(a, "movies", titled), (QList<int>{1, -1}));
        QVERIFY(titled);
        a.settings.setReduceMotion(true);
        QCOMPARE(stepsTo(a, "shows", titled), QList<int>{});
        QVERIFY(titled);
    }

    void aPressOnTheWayGoesToTheNewSection_data()
    {
        QTest::addColumn<int>("wait");
        for (const int wait : {0, 40, 80, 200})
            QTest::addRow("%d ms", wait) << wait;
    }
    void aPressOnTheWayGoesToTheNewSection()
    {
        QFETCH(int, wait);
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        const QObject *home = a.page();
        const auto go = [&a](Qt::Key way, const QString &name) {
            a.press(Qt::Key_F3);
            a.press(way);
            QTRY_COMPARE(a.focusText(), name);
            a.press(Qt::Key_Return);
        };
        // Once there and back: a change in the library would load the covers by itself.
        go(Qt::Key_Down, QStringLiteral("Series"));
        QTRY_COMPARE(home->property("rowIn").toReal(), 1.0);
        QTRY_COMPARE(home->property("section").toString(), QStringLiteral("shows"));
        QTest::qWait(1500);
        go(Qt::Key_Up, QStringLiteral("Movies"));
        QTest::qWait(wait);
        a.press(Qt::Key_Down);
        QTRY_VERIFY(home->property("browsing").toBool());
        QTRY_COMPARE(home->property("rowIn").toReal(), 1.0);
        QCOMPARE(home->property("section").toString(), QStringLiteral("movies"));
        QCOMPARE(home->property("gridTab").toString(), QStringLiteral("movies/all"));
    }

    void theMenuKeepsItsFocusWhenTheLibraryChanges()
    {
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        const QObject *home = a.page(), *menu = a.find("SideMenu");
        QTRY_VERIFY(idOf(home, "focusedCard") > 0);
        const auto total = [home]() { return home->property("sectionTotal").toInt(); };
        const int before = total(), film = idOf(home, "focusedCard");
        a.press(Qt::Key_F3);
        QTRY_COMPARE(a.focusText(), QStringLiteral("Movies"));
        a.library.setHidden(QStringLiteral("movie"), film, true);
        QTRY_COMPARE(total(), before - 1);
        QCOMPARE(a.focusText(), QStringLiteral("Movies"));
        a.press(Qt::Key_Down);
        QCOMPARE(a.focusText(), QStringLiteral("Series"));

        const QVariantList shows = a.library.browse(QStringLiteral("shows"), QStringLiteral("title"));
        for (const QVariant &v : shows)
            a.library.setHidden(QStringLiteral("show"), v.toMap().value("id").toInt(), true);
        QTRY_COMPARE(a.focusText(), QStringLiteral("Settings"));
        QVERIFY(menu->property("shown").toBool());
    }

    static const QObject *panelWithFocus(const App &a)
    {
        for (const QQuickItem *i = a.window->activeFocusItem(); i; i = i->parentItem())
            for (const char *type : {"SideMenu", "GridOptions", "AddTab", "TextDialog", "ConfirmDialog"})
                if (const QObject *panel = a.find(type); panel && value(panel, "card").value<QQuickItem *>() == i)
                    return panel;
        return nullptr;
    }
    static void hideMovies(App &a, bool hidden)
    {
        for (const int id : {1, 2})
            a.library.setHidden(QStringLiteral("movie"), id, hidden);
    }
    static void openPanel(const App &a, const QString &name)
    {
        a.press(Qt::Key_Down);
        QTRY_VERIFY(a.page()->property("browsing").toBool());
        if (name == "edit" || name == "name")
            a.press(Qt::Key_Right);
        if (name == "menu")
            a.press(Qt::Key_F3);
        else if (name == "add" || name == "own")
            QMetaObject::invokeMethod(a.page(), "openAddTab");
        else if (name == "quit")
            a.call("confirmQuit");
        else
            a.press(Qt::Key_F2);
        QTRY_VERIFY(panelWithFocus(a));
        if (name != "own" && name != "name")
            return;
        const QObject *first = panelWithFocus(a);
        a.press(Qt::Key_Up);
        a.press(Qt::Key_Return);
        QTRY_VERIFY(panelWithFocus(a) && panelWithFocus(a) != first);
    }
    void aPanelStaysWhenItsSectionGoes_data()
    {
        QTest::addColumn<QString>("name");
        for (const char *name : {"menu", "sort", "edit", "add", "own", "name", "quit"})
            QTest::newRow(name) << QString::fromLatin1(name);
    }
    void aPanelStaysWhenItsSectionGoes()
    {
        QFETCH(const QString, name);
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        const QObject *home = a.page();
        QTRY_VERIFY(idOf(home, "focusedCard") > 0);
        openPanel(a, name);
        if (QTest::currentTestFailed())
            return;
        const QObject *panel = panelWithFocus(a);
        const auto sections = [home]() { return value(home, "sections").toList().size(); };
        const auto gone = [&](bool hidden) {
            hideMovies(a, hidden);
            QTRY_COMPARE(sections(), hidden ? 1 : 2);
            QTest::qWait(50);
            QCOMPARE(panelWithFocus(a), panel);
            QCOMPARE(home->property("section").toString(), QStringLiteral("movies"));
        };
        gone(true);
        gone(false);
        gone(true);
        while (panelWithFocus(a)) {
            const QObject *top = panelWithFocus(a);
            a.press(Qt::Key_Escape);
            QTRY_VERIFY(panelWithFocus(a) != top);
        }
        QTRY_COMPARE(home->property("section").toString(), QStringLiteral("shows"));
        QCOMPARE(titlesInRow(home), QStringList{"Dark"});
        QVERIFY(!home->property("browsing").toBool());
        QTRY_VERIFY(idOf(home, "focusedCard") > 0);
        QVERIFY(!a.settings.tabs("movies").last().toMap().value("id").toString().startsWith("t"));
    }
    void aPanelStillWorksWhenItsSectionIsGone()
    {
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        QObject *home = a.page();
        QTRY_VERIFY(idOf(home, "focusedCard") > 0);
        const auto section = [home]() { return home->property("section").toString(); };
        const auto gone = [&](bool hidden) {
            hideMovies(a, hidden);
            QTRY_COMPARE(value(home, "sections").toList().size(), hidden ? 1 : 2);
        };
        const auto back = [&]() {
            QTRY_COMPARE(section(), QStringLiteral("shows"));
            gone(false);
            QMetaObject::invokeMethod(home, "goSection", Q_ARG(QVariant, QStringLiteral("movies")));
            QTRY_COMPARE(section(), QStringLiteral("movies"));
            QTRY_COMPARE(home->property("rowIn").toReal(), 1.0);
        };
        const QVariantList shows = a.settings.tabs("shows");

        openPanel(a, "name");
        gone(true);
        QObject *dialog = a.find("TextDialog");
        QVERIFY(value(dialog, "board").value<QObject *>()->setProperty("text", QStringLiteral("Seen")));
        QVERIFY(QMetaObject::invokeMethod(dialog, "finish", Q_ARG(QVariant, true)));
        a.press(Qt::Key_Escape);
        back();
        const auto named = [&]() {
            const QVariantList tabs = a.settings.tabs("movies");
            return std::any_of(tabs.cbegin(), tabs.cend(), [](const QVariant &t) { return t.toMap().value("name") == "Seen"; });
        };
        QVERIFY(named());

        a.settings.setTabs(QStringLiteral("movies"), a.settings.tabs("movies").mid(0, 1));
        openPanel(a, "add");
        const QObject *panel = a.find("AddTab");
        const QVariantMap idea = value(panel, "ideas").toList().value(0).toMap();
        QVERIFY(!idea.isEmpty());
        gone(true);
        a.press(Qt::Key_Return);
        back();
        QCOMPARE(a.settings.tabs("movies").last().toMap().value("opts").toMap(), idea.value("opts").toMap());
        QCOMPARE(a.settings.tabs("shows"), shows);

        openPanel(a, "menu");
        gone(true);
        QTRY_COMPARE(a.focusText(), QStringLiteral("Settings"));
        a.press(Qt::Key_Up);
        QCOMPARE(a.focusText(), QStringLiteral("Series"));
        a.press(Qt::Key_Return);
        QTRY_COMPARE(section(), QStringLiteral("shows"));
        QTRY_COMPARE(home->property("rowIn").toReal(), 1.0);
        QCOMPARE(titlesInRow(home), QStringList{"Dark"});
    }

    void theMenuHidesHomesHints()
    {
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        a.press(Qt::Key_Down, 2);
        QTRY_VERIFY(a.page()->property("browsing").toBool());
        const QObject *menu = a.find("SideMenu"), *own = a.find("HintBar", menu), *hints = nullptr;
        const QList<QObject *> all = a.page()->findChildren<QObject *>();
        for (const QObject *o : all)
            if (value(o, "inDialog") == QVariant(false))
                hints = o;
        const QObject *tabs = a.find("CategoryBar", a.page());
        QVERIFY(own && hints && tabs);
        a.window->setProperty("hintsShown", true);
        QVERIFY(hints->property("shown").toBool());
        QVERIFY(tabs->property("glyphsShown").toBool());
        a.press(Qt::Key_F3);
        QTRY_VERIFY(menu->property("shown").toBool());
        QVERIFY(own->property("shown").toBool());
        QVERIFY(!hints->property("shown").toBool());
        QVERIFY(!tabs->property("glyphsShown").toBool());
        a.press(Qt::Key_Escape);
        QTRY_VERIFY(hints->property("shown").toBool());
    }

    void aHeldLeftStopsAtTheFirstTitle()
    {
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        const QObject *menu = a.find("SideMenu");
        const auto hold = [&a](Qt::Key key) {
            QKeyEvent e(QEvent::KeyPress, key, Qt::NoModifier, QString(), true);
            QCoreApplication::sendEvent(a.window, &e);
        };
        a.press(Qt::Key_Right);
        for (int i = 0; i < 4; ++i)
            hold(Qt::Key_Left);
        QCOMPARE(a.page()->property("lastRowIndex").toInt(), 0);
        QVERIFY(!menu->property("shown").toBool());
        a.press(Qt::Key_Down, 2);
        auto *grid = qvariant_cast<QQuickItem *>(a.page()->property("grid"));
        QTRY_VERIFY(grid->hasActiveFocus());
        hold(Qt::Key_Left);
        QVERIFY(!menu->property("shown").toBool());
        a.press(Qt::Key_Left);
        QTRY_VERIFY(menu->property("shown").toBool());
        a.press(Qt::Key_Escape);
        QTRY_VERIFY(grid->hasActiveFocus());

        a.press(Qt::Key_Up);
        hold(Qt::Key_Left);
        QTRY_COMPARE(a.focusText(), QStringLiteral("Movies"));
        hold(Qt::Key_Left);
        QVERIFY(!menu->property("shown").toBool());
        a.press(Qt::Key_Left);
        QTRY_VERIFY(menu->property("shown").toBool());
    }

    void anEmptyLibraryStillLeadsToSettings()
    {
        AppSettings().setSetupDone(true);
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        a.press(Qt::Key_F3);
        QTRY_COMPARE(a.focusText(), QStringLiteral("Settings"));
        a.press(Qt::Key_Up);
        QCOMPARE(a.focusText(), QStringLiteral("Settings"));
        a.press(Qt::Key_Return);
        QTRY_VERIFY(a.at("Settings"));
    }

    void aSectionWithoutTitlesGoesAway()
    {
        addMedia();
        AppSettings().setHomeSection("shows");
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        const QObject *home = a.page();
        QCOMPARE(home->property("section").toString(), QStringLiteral("shows"));
        const int show = card(a.library, "Dark").value("id").toInt();
        for (const int season : {1, 2})
            a.library.setSeasonWatched(show, season, true);
        // Nothing to feature, but it is not an empty library.
        QTRY_COMPARE(titlesInRow(home), QStringList());
        QCOMPARE(value(home, "featured").toList().size(), 1);
        QVERIFY(!a.find("EmptyState")->property("visible").toBool());
        a.press(Qt::Key_Return);
        QTRY_VERIFY(home->property("browsing").toBool());
        a.library.setHidden("show", show, true);
        QTRY_COMPARE(home->property("section").toString(), QStringLiteral("movies"));
        QVERIFY(!home->property("browsing").toBool());
        QTRY_VERIFY(idOf(home, "focusedCard") > 0);
        QCOMPARE(a.settings.homeSection(), QStringLiteral("shows"));
    }

    void tabsAreAddedChangedAndRemoved()
    {
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        const QObject *home = a.page();
        const QStringList start{"all", "unwatched", "short"};
        QCOMPARE(tabsOf(home), start);
        a.library.toggleFavorite("movie", card(a.library, "Heat").value("id").toInt());
        QTRY_COMPARE(tabsOf(home), (QStringList{"all", "favorites", "unwatched", "short"}));
        a.library.toggleFavorite("movie", card(a.library, "Heat").value("id").toInt());
        QTRY_COMPARE(tabsOf(home), start);

        const auto openAdd = [&]() {
            a.press(Qt::Key_Right, 5);
            a.press(Qt::Key_Return);
            QTRY_VERIFY(a.find("AddTab")->property("shown").toBool());
        };
        a.press(Qt::Key_Down);
        QTRY_VERIFY(home->property("browsing").toBool());
        openAdd();
        // Nothing to suggest here: only "Choose filters yourself".
        a.press(Qt::Key_Return);
        QObject *panel = a.find("GridOptions");
        QTRY_VERIFY(panel->property("shown").toBool());
        QCOMPARE(tabsOf(home), start + QStringList{"t1"});
        a.press(Qt::Key_Escape);
        QTRY_COMPARE(tabsOf(home), start);
        QVERIFY(!panel->property("shown").toBool());

        openAdd();
        a.press(Qt::Key_Return);
        QTRY_VERIFY(panel->property("shown").toBool());
        // Favorites has nothing here, but the tab must not go while it is being made.
        a.press(Qt::Key_Left);
        QTest::qWait(200);
        QCOMPARE(tabsOf(home), start + QStringList{"t1"});
        QCOMPARE(home->property("tab").toString(), QStringLiteral("t1"));
        a.press(Qt::Key_Left);
        a.press(Qt::Key_Escape);
        QTRY_COMPARE(home->property("tab").toString(), QStringLiteral("t1"));
        QCOMPARE(a.settings.tabs("movies").last().toMap().value("opts").toMap(), (QVariantMap{{"show", "watched"}}));

        a.press(Qt::Key_F2);
        QTRY_VERIFY(panel->property("shown").toBool());
        a.press(Qt::Key_Up);
        a.press(Qt::Key_Return);
        QObject *dialog = a.find("TextDialog");
        QTRY_VERIFY(dialog->property("shown").toBool());
        QObject *board = value(dialog, "board").value<QObject *>();
        QTRY_COMPARE(board->property("text").toString(), QStringLiteral("Watched"));
        QVERIFY(board->setProperty("text", QStringLiteral(" Seen ")));
        QVERIFY(QMetaObject::invokeMethod(dialog, "finish", Q_ARG(QVariant, true)));
        QTRY_COMPARE(value(home, "tabs").toList().last().toMap().value("name").toString(), QStringLiteral("Seen"));
        QObject *rows = value(panel, "rowList").value<QObject *>();
        QMetaObject::invokeMethod(rows, "focusRow", Q_ARG(QVariant, rows->property("count").toInt() - 1));
        a.press(Qt::Key_Return);
        QTRY_COMPARE(tabsOf(home), start);
        QTRY_COMPARE(home->property("tab").toString(), QStringLiteral("short"));
        QTRY_VERIFY(a.at("Home"));
    }

    void theChosenTabIsAlwaysInView()
    {
        addMedia();
        QVariantList tabs{QVariantMap{{"id", "all"}}};
        for (int i = 1; i < 15; ++i)
            tabs.append(QVariantMap{
                {"id", QStringLiteral("t%1").arg(i)}, {"name", QString(i * 3, 'w')}, {"opts", QVariantMap{{"under", 60}}}});
        AppSettings().setTabs("movies", tabs);
        AppSettings().setTextSize("largest");
        App a(*m_data);
        a.window->resize(1280, 800);
        QTRY_VERIFY(a.at("Home"));
        const QObject *home = a.page(), *bar = a.find("CategoryBar");
        const auto *view = value(bar, "tabsView").value<QQuickItem *>();
        const auto *button = value(home, "newBtn").value<QQuickItem *>();
        const auto inView = [&]() {
            const auto *row = value(view, "contentItem").value<QQuickItem *>()->childItems().constFirst();
            for (const QQuickItem *pill : row->childItems()) {
                if (!pill->property("sel").toBool())
                    continue;
                // With the ring of a hold, drawn outside the tab.
                const auto rings = pill->findChildren<QQuickItem *>();
                const auto ring = std::find_if(rings.cbegin(), rings.cend(),
                                               [](const QQuickItem *i) { return i->property("holdTime").isValid(); });
                if (ring == rings.cend())
                    return false;
                const double out = -2 * (*ring)->property("x0").toDouble();
                const QRectF drawn
                    = pill->mapRectToItem(view, QRectF(0, 0, pill->width(), pill->height())).adjusted(-out, -out, out, out);
                return out > 0 && QRectF(-0.5, -0.5, view->width() + 1, view->height() + 1).contains(drawn);
            }
            return false;
        };
        a.press(Qt::Key_Down);
        QTRY_VERIFY(home->property("browsing").toBool());
        const auto *menu = value(home, "menuBox").value<QQuickItem *>();
        for (const Qt::Key key : {Qt::Key_PageDown, Qt::Key_PageUp})
            for (int i = 0; i < 14; ++i) {
                a.press(key);
                QCOMPARE(home->property("tabIndex").toInt(), key == Qt::Key_PageDown ? i + 1 : 13 - i);
                QTRY_VERIFY2(inView(), qPrintable(QString::number(i)));
                QVERIFY(view->x() >= menu->x() + menu->width());
                QVERIFY(button->mapToScene({}).x() >= view->x() + view->width());
            }
    }
    void theNewCollectionButtonIsInTheCorner_data()
    {
        QTest::addColumn<int>("tabs");
        for (const int tabs : {1, 4, 6, 14})
            QTest::newRow(qPrintable(QString::number(tabs))) << tabs;
    }
    void theNewCollectionButtonIsInTheCorner()
    {
        QFETCH(const int, tabs);
        addMedia();
        QVariantList own{QVariantMap{{"id", "all"}}};
        for (int i = 1; i < tabs; ++i)
            own.append(
                QVariantMap{{"id", QStringLiteral("t%1").arg(i)}, {"name", "Collection"}, {"opts", QVariantMap{{"under", 60}}}});
        AppSettings().setTabs("movies", own);
        App a(*m_data);
        a.window->resize(1280, 800);
        QTRY_VERIFY(a.at("Home"));
        const auto *view = value(a.find("CategoryBar"), "tabsView").value<QQuickItem *>();
        const auto *menu = value(a.page(), "menuBox").value<QQuickItem *>();
        const auto *button = value(a.page(), "newBtn").value<QQuickItem *>();
        const auto shown = [&]() { return button->isVisible() && button->parentItem()->opacity() == 1; };
        const auto left = [&]() { return button->mapToScene({}).x(); };
        const auto inTheCorner = [&]() {
            return button->mapToScene({}).y() == menu->y() && qAbs(left() + button->width() - (1280 - menu->x())) < 1;
        };
        QVERIFY(!button->isVisible());
        a.press(Qt::Key_Down);
        QTRY_VERIFY(shown());
        QCOMPARE(button->width(), button->height());
        QVERIFY(inTheCorner());
        const double x = view->x(), width = view->width();
        a.press(Qt::Key_Right, tabs);
        QTRY_COMPARE(a.focusText(), QStringLiteral("New collection"));
        QTRY_COMPARE(button->width(), button->property("openWidth").toDouble());
        QVERIFY(button->width() > 2 * button->height());
        QVERIFY(inTheCorner());
        QCOMPARE(view->x(), x);
        QCOMPARE(view->width(), width);
        QVERIFY(left() >= view->x() + view->width());

        // A scan must not take the focus away.
        const int before = a.library.revision();
        a.library.setHidden(QStringLiteral("movie"), 1, true);
        QTRY_VERIFY(a.library.revision() > before);
        QTest::qWait(50);
        QCOMPARE(a.focusText(), QStringLiteral("New collection"));
        a.press(Qt::Key_Left);
        QTRY_COMPARE(button->width(), button->height());
        a.press(Qt::Key_Escape);
        QTRY_VERIFY(!button->isVisible());
    }

    void theNewCollectionButtonTakesEveryKey_data()
    {
        QTest::addColumn<int>("key");
        QTest::addColumn<QString>("focus");
        QTest::newRow("up") << int(Qt::Key_Up) << "featured";
        QTest::newRow("escape") << int(Qt::Key_Escape) << "featured";
        QTest::newRow("down") << int(Qt::Key_Down) << "tabs";
        QTest::newRow("left") << int(Qt::Key_Left) << "tabs";
        QTest::newRow("right") << int(Qt::Key_Right) << "button";
    }
    void theNewCollectionButtonTakesEveryKey()
    {
        QFETCH(const int, key);
        QFETCH(const QString, focus);
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        const auto *button = value(a.page(), "newBtn").value<QQuickItem *>();
        const auto *tabs = value(a.find("CategoryBar"), "tabsItem").value<QQuickItem *>();
        const auto *featured = qobject_cast<QQuickItem *>(a.find("ImmersiveRow"));
        a.press(Qt::Key_Down);
        QTRY_VERIFY(tabs->hasActiveFocus());
        a.press(Qt::Key_Right, 9);
        QTRY_VERIFY(button->hasActiveFocus());
        a.press(Qt::Key(key));
        QTRY_VERIFY(a.page()->property("browsing").toBool() == (focus != QLatin1String("featured")));
        QTRY_VERIFY((focus == QLatin1String("featured")   ? featured
                         : focus == QLatin1String("tabs") ? tabs
                                                          : button)
                        ->hasActiveFocus());
    }

    void theNewCollectionButtonIsOffWhileItFades()
    {
        addMedia();
        App a(*m_data);
        a.window->resize(1280, 800);
        QTRY_VERIFY(a.at("Home"));
        const auto *button = value(a.page(), "newBtn").value<QQuickItem *>();
        const auto *featured = qobject_cast<QQuickItem *>(a.find("ImmersiveRow"));
        a.press(Qt::Key_Down);
        QTRY_COMPARE(button->parentItem()->opacity(), 1);
        a.press(Qt::Key_Escape);
        QVERIFY(button->isVisible());
        QTest::mouseClick(a.window, Qt::LeftButton, {},
                          button->mapToScene(QPointF(button->width() / 2, button->height() / 2)).toPoint());
        QTRY_VERIFY(!button->isVisible());
        QVERIFY(featured->hasActiveFocus());
    }

    void detailsButtonsDoWhatTheySay()
    {
        addMedia();
        App a(*m_data);
        const int heat = card(a.library, "Heat").value("id").toInt();
        a.call("openDetails", {"movie", heat});
        QTRY_VERIFY(a.at("Details"));
        QVERIFY(a.pressUntil(Qt::Key_Right, "Mark watched"));
        a.press(Qt::Key_Return);
        QCOMPARE(a.focusText(), QStringLiteral("Watched"));
        QVERIFY(a.library.details("movie", heat).value("watched").toBool());
        QVERIFY(a.pressUntil(Qt::Key_Right, "Add to favorites"));
        a.press(Qt::Key_Return);
        QCOMPARE(a.focusText(), QStringLiteral("Remove from favorites"));
        QVERIFY(a.library.details("movie", heat).value("favorite").toBool());
    }

    void searchFindsWhileTyping()
    {
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        a.type("ali");
        QTRY_VERIFY(a.at("Search"));
        QObject *grid = a.find("CoverGrid", a.page());
        QTRY_COMPARE(grid->property("count").toInt(), 1);
        for (int i = 0; i < 12 && !qobject_cast<QQuickItem *>(grid)->hasActiveFocus(); ++i)
            a.press(Qt::Key_Down);
        a.press(Qt::Key_Return);
        QTRY_VERIFY(a.at("Details"));
        QCOMPARE(a.page()->property("itemId").toInt(), card(a.library, "Alien").value("id").toInt());
        QCOMPARE(a.settings.recentSearches(), QStringList{"ali"});
    }

    void aSettingIsTypedOrSentByPhone()
    {
        addMedia();
        const auto back = qScopeGuard([]() { qunsetenv("VAATA_TMDB_BASE"); });
        const FakeTmdb tmdb;
        qputenv("VAATA_TMDB_BASE", tmdb.base());
        App a(*m_data);
        a.call("openSettings");
        QTRY_VERIFY(a.at("Settings"));
        QObject *page = a.page(), *dialog = a.find("TextDialog", page), *board = value(dialog, "board").value<QObject *>();
        const auto *list = qobject_cast<QQuickItem *>(a.find("FormList", page));
        const auto shown = [dialog]() { return dialog->property("shown").toBool(); };
        const auto choose = [&](const QString &label) {
            const QVariantList sections = value(page, "sections").toList();
            for (int i = 0; i < sections.size(); ++i) {
                QMetaObject::invokeMethod(page, "goSection", Q_ARG(QVariant, i));
                const QVariantList rows = value(page, "current").toMap().value("rows").toList();
                for (int row = 0; row < rows.size(); ++row) {
                    if (rows[row].toMap().value("label").toString() != label)
                        continue;
                    a.press(Qt::Key_Right);
                    QTRY_VERIFY(list->hasActiveFocus());
                    a.press(Qt::Key_Down, row - list->property("currentIndex").toInt());
                    QTRY_COMPARE(list->property("currentIndex").toInt(), row);
                    a.press(Qt::Key_Return);
                    return;
                }
            }
        };
        choose(QStringLiteral("Audio languages"));
        QTRY_VERIFY(shown());
        QCOMPARE(board->property("text").toString(), a.settings.audioLanguages());
        QVERIFY(board->setProperty("text", QStringLiteral("de, en")));
        a.press(Qt::Key_Escape);
        QTRY_VERIFY(!shown() && list->hasActiveFocus());
        QCOMPARE(a.settings.audioLanguages(), QStringLiteral("en,eng"));
        a.press(Qt::Key_Return);
        QTRY_VERIFY(shown());
        QVERIFY(board->setProperty("text", QStringLiteral("de, en")));
        QVERIFY(QMetaObject::invokeMethod(dialog, "finish", Q_ARG(QVariant, true)));
        QCOMPARE(a.settings.audioLanguages(), QStringLiteral("de,en"));
        QTRY_VERIFY(list->hasActiveFocus());

        a.press(Qt::Key_Escape);
        choose(QStringLiteral("TMDB API key"));
        QTRY_VERIFY(shown());
        const auto usePhone = [&]() {
            dialog->setProperty("mode", QStringLiteral("phone"));
            QVERIFY(a.phone.startOn(QHostAddress::LocalHost));
        };
        usePhone();
        a.press(Qt::Key_Escape);
        QCOMPARE(dialog->property("mode").toString(), QStringLiteral("type"));
        QTRY_VERIFY(qobject_cast<QQuickItem *>(board)->hasActiveFocus());
        QVERIFY(shown());
        usePhone();
        emit a.phone.received(QStringLiteral("0123456789abcdef0123456789abcdef"), {});
        QCOMPARE(dialog->property("mode").toString(), QStringLiteral("got"));
        QCOMPARE(a.settings.tmdbKey(), QStringLiteral("0123456789abcdef0123456789abcdef"));
        QTRY_COMPARE(a.focusText(), QStringLiteral("Done"));
        a.press(Qt::Key_Return);
        QTRY_VERIFY(!shown() && list->hasActiveFocus());
        QCOMPARE(a.settings.tmdbKey(), QStringLiteral("0123456789abcdef0123456789abcdef"));
    }

    void everySettingCanBeReached()
    {
        addMedia();
        App a(*m_data);
        a.settings.setDeveloperMode(true);
        a.call("openSettings");
        QTRY_VERIFY(a.at("Settings"));
        QObject *page = a.page(), *list = a.find("FormList", page);
        const qsizetype sections = value(page, "sections").toList().size();
        QVERIFY(sections > 8);
        for (int i = 0; i < sections; ++i) {
            QTRY_COMPARE(page->property("section").toInt(), i);
            const qsizetype rows = value(page, "current").toMap().value("rows").toList().size();
            QVERIFY(rows > 0);
            a.press(Qt::Key_Right);
            QTRY_VERIFY(qobject_cast<QQuickItem *>(list)->hasActiveFocus());
            a.press(Qt::Key_Down, int(rows));
            QCOMPARE(list->property("currentIndex").toInt(), int(rows) - 1);
            a.press(Qt::Key_Escape);
            QTRY_VERIFY(!qobject_cast<QQuickItem *>(list)->hasActiveFocus());
            a.press(Qt::Key_Down);
        }
        a.press(Qt::Key_Escape);
        QTRY_VERIFY(a.at("Home"));
    }

    void pagesOpenAndClose_data()
    {
        QTest::addColumn<QByteArray>("function");
        QTest::addColumn<QVariantList>("args");
        QTest::addColumn<QString>("page");
        QTest::newRow("hidden") << QByteArray("openHidden") << QVariantList() << "HiddenTitles";
        QTest::newRow("removed") << QByteArray("openRemoved") << QVariantList() << "RemovedTitles";
        QTest::newRow("identify") << QByteArray("openIdentify") << QVariantList{"movie", 1, "Heat", 1995} << "Identify";
        QTest::newRow("artwork") << QByteArray("openArtwork") << QVariantList{"movie", 1, "Heat"} << "ArtworkPicker";
        QTest::newRow("folders") << QByteArray("openFolderPicker") << QVariantList() << "FolderPicker";
        QTest::newRow("backup") << QByteArray("openBackupFolder") << QVariantList() << "FolderPicker";
    }
    void pagesOpenAndClose()
    {
        QFETCH(const QByteArray, function);
        QFETCH(const QVariantList, args);
        QFETCH(const QString, page);
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        a.call(function.constData(), args);
        QTRY_VERIFY(a.at(page));
        for (int i = 0; i < 4 && !a.at("Home"); ++i) {
            a.press(Qt::Key_Escape);
            QTest::qWait(300);
        }
        QTRY_VERIFY(a.at("Home"));
    }

    void setupAsksForUpdatesOnlyWhereItCan_data()
    {
        QTest::addColumn<bool>("gaming");
        QTest::addColumn<QString>("allowed");
        QTest::addColumn<bool>("asks");
        QTest::newRow("desktop") << false << "" << true;
        QTest::newRow("gaming mode") << true << "" << false;
        QTest::newRow("allowed before") << false << "yes" << false;
        QTest::newRow("denied before") << false << "no" << false;
    }
    void setupAsksForUpdatesOnlyWhereItCan()
    {
        QFETCH(const bool, gaming);
        QFETCH(const QString, allowed);
        QFETCH(const bool, asks);
        addMedia();
        App a(*m_data, gaming);
        a.settings.setUpdatesAllowed(allowed);
        a.call("openSetup");
        QObject *setup = a.find("SetupWizard");
        QCOMPARE(value(setup, "steps").toList().contains("updates"), asks);
        if (!asks)
            return;
        setup->setProperty("step", 5);
        QMetaObject::invokeMethod(setup, "arrive");
        QTRY_COMPARE(a.focusText(), QStringLiteral("Allow updates"));
        a.press(Qt::Key_F1);
        QCOMPARE(setup->property("name").toString(), QStringLiteral("done"));
        QCOMPARE(a.updates.installs, 0);
        a.press(Qt::Key_Escape);
        a.press(Qt::Key_Return);
        a.updates.become("current", "failed");
        QTRY_COMPARE(a.focusText(), QStringLiteral("Finish"));
        a.press(Qt::Key_Escape);
        QCOMPARE(setup->property("name").toString(), QStringLiteral("subs"));
        a.press(Qt::Key_F1);
        QTRY_COMPARE(a.focusText(), QStringLiteral("Allow updates"));
        a.press(Qt::Key_Return);
        a.press(Qt::Key_Escape);
        QObject *there = a.window->activeFocusItem();
        a.updates.become("current", "failed");
        QTest::qWait(50);
        QCOMPARE(a.window->activeFocusItem(), there);
        a.press(Qt::Key_F1);
        QTRY_COMPARE(a.focusText(), QStringLiteral("Allow updates"));
        a.press(Qt::Key_Return);
        a.settings.setUpdatesAllowed("no");
        a.updates.become("current", "denied");
        QTRY_COMPARE(a.focusText(), QStringLiteral("Finish"));
        QVERIFY(!a.find("ConfirmDialog")->property("shown").toBool());
    }

    void noticeLeadsToTheUpdate()
    {
        addMedia();
        App a(*m_data);
        a.settings.setTmdbKey("key");
        QTRY_VERIFY(a.at("Home"));
        QObject *notices = a.find("HomeNotices");
        const auto pill = [&]() { return value(notices, "updateNotice").value<QObject *>(); };
        QVERIFY(!pill()->property("visible").toBool());
        a.updates.become("available");
        QTRY_VERIFY(pill()->property("visible").toBool());
        for (int i = 0; i < 4 && !pill()->property("activeFocus").toBool(); ++i)
            a.press(Qt::Key_Up);
        QVERIFY(pill()->property("activeFocus").toBool());
        a.press(Qt::Key_Return);
        QTRY_VERIFY(a.at("Settings"));
        QObject *list = a.find("FormList", a.page());
        QTRY_VERIFY(qobject_cast<QQuickItem *>(list)->hasActiveFocus());
        QCOMPARE(a.updates.installs, 0);
        a.press(Qt::Key_Return);
        QCOMPARE(a.updates.installs, 1);
        a.updates.become("available");
        a.press(Qt::Key_Escape);
        a.press(Qt::Key_Escape);
        QTRY_VERIFY(a.at("Home"));
        for (int i = 0; i < 4 && !pill()->property("activeFocus").toBool(); ++i)
            a.press(Qt::Key_Up);
        a.press(Qt::Key_Right);
        a.press(Qt::Key_Return);
        QTRY_VERIFY(!pill()->property("visible").toBool());
        QTRY_VERIFY(a.at("Home"));
        a.updates.version = QStringLiteral("1.0.0-alpha.3");
        a.updates.become("available");
        QTRY_VERIFY(pill()->property("visible").toBool());
    }

    void updateEndsWithTheRightQuestion_data()
    {
        QTest::addColumn<bool>("gaming");
        QTest::addColumn<QString>("allowed");
        QTest::addColumn<QString>("result");
        QTest::addColumn<QString>("title");
        QTest::newRow("installed") << true << "yes" << "installed" << "Update installed";
        QTest::newRow("gaming mode can't ask") << true << "" << "refused" << "Allow updates first";
        QTest::newRow("needs more access") << true << "yes" << "refused" << "Update in Discover";
        QTest::newRow("denied") << false << "no" << "denied" << "Update in Discover";
        QTest::newRow("failed") << false << "yes" << "failed" << "";
    }
    void updateEndsWithTheRightQuestion()
    {
        QFETCH(const bool, gaming);
        QFETCH(const QString, allowed);
        QFETCH(const QString, result);
        QFETCH(const QString, title);
        addMedia();
        App a(*m_data, gaming);
        QTRY_VERIFY(a.at("Home"));
        a.settings.setUpdatesAllowed(allowed);
        a.updates.become(result == "installed" ? "installed" : "available", result);
        QObject *dialog = a.find("ConfirmDialog");
        if (title.isEmpty()) {
            QTRY_VERIFY(a.find("Toast")->property("visible").toBool());
            QVERIFY(!dialog->property("shown").toBool());
            return;
        }
        QTRY_VERIFY(dialog->property("shown").toBool());
        QCOMPARE(dialog->property("title").toString(), title);
    }

    void closingWaitsForTheFilm()
    {
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        a.call("startPlayer", {card(a.library, "Heat").value("id").toInt(), 0});
        QTRY_VERIFY(a.at("Player"));
        QObject *dialog = a.find("ConfirmDialog");
        a.updates.become("installed", "installed");
        QTest::qWait(300);
        QVERIFY(!dialog->property("shown").toBool());
        for (int i = 0; i < 3 && a.at("Player"); ++i)
            a.press(Qt::Key_Escape);
        QTRY_VERIFY(dialog->property("shown").toBool());
        QTRY_COMPARE(a.focusText(), QStringLiteral("Close Vaata"));
        a.press(Qt::Key_Escape);
        QTRY_VERIFY(!dialog->property("shown").toBool());
        QTest::qWait(200);
        QVERIFY(!dialog->property("shown").toBool());
        a.call("openSettings", {"updates"});
        QTRY_VERIFY(a.at("Settings"));
        QTRY_VERIFY(qobject_cast<QQuickItem *>(a.find("FormList", a.page()))->hasActiveFocus());
        a.press(Qt::Key_Return);
        QTRY_VERIFY(dialog->property("shown").toBool());
        QCOMPARE(a.updates.installs, 0);
    }

    void deletingShowsHowFar()
    {
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        const int dark = card(a.library, "Dark").value("id").toInt();
        a.call("openDetails", {"show", dark});
        QTRY_VERIFY(a.at("Details"));
        QObject *actions = a.find("TitleActions"), *dialog = a.find("ConfirmDialog");
        QVERIFY(QMetaObject::invokeMethod(actions, "deleteMenu", QVariant("show"), QVariant(dark), QVariant("Dark")));
        QTRY_COMPARE(a.focusText(), QStringLiteral("Cancel"));
        QVERIFY(a.pressUntil(Qt::Key_Left, "Hold to delete"));

        QSignalSpy started(a.find("DialogActions", dialog), SIGNAL(picked(QVariant)));
        QSignalSpy gone(&a.library, &Library::titleDeleted);
        QTest::keyPress(a.window, Qt::Key_Return);
        QTRY_COMPARE(started.size(), 1);
        QTRY_COMPARE(gone.size(), 1);
        QTRY_VERIFY(!dialog->property("shown").toBool());
        QTest::keyRelease(a.window, Qt::Key_Return);
        QVERIFY(gone.first().at(2).toBool());
        QTRY_VERIFY(a.at("Home"));
        QVERIFY(!QFileInfo::exists(m_media->filePath("Dark")));

        const int heat = card(a.library, "Heat").value("id").toInt();
        a.call("openDetails", {"movie", heat});
        QTRY_VERIFY(a.at("Details"));
        actions->setProperty("deleting", QVariantMap{{"type", "movie"}, {"id", heat}, {"name", "Heat"}});
        actions->setProperty("filesTotal", 48);
        emit a.library.deleteProgress("movie", heat, 12, 48);
        QVERIFY(QMetaObject::invokeMethod(actions, "showProgress"));
        QTRY_COMPARE(a.focusText(), QStringLiteral("Hide"));
        QCOMPARE(dialog->property("title").toString(), QStringLiteral("Deleting “Heat”"));
        const QQuickItem *label = nullptr;
        for (const QQuickItem *i : dialog->findChildren<QQuickItem *>())
            if (i->property("text").toString() == "12 of 48 files")
                label = i;
        QVERIFY(label && label->isVisible());
        a.press(Qt::Key_Return);
        QTRY_VERIFY(!dialog->property("shown").toBool());
        QTRY_VERIFY(a.at("Home"));
    }

    void longMessageFits()
    {
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        auto *toast = qobject_cast<QQuickItem *>(a.find("Toast"));
        a.call("toast", {"Deleted"});
        const qreal low = toast->height();
        a.call("toast", {QStringLiteral("A long title ").repeated(20) + QStringLiteral("word").repeated(60)});
        QVERIFY2(toast->x() >= 0 && toast->width() <= a.window->width(), qPrintable(QString::number(toast->width())));
        QVERIFY(toast->height() > low);
    }

    void messageCutsOnlyTheTitle()
    {
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        auto *toast = qobject_cast<QQuickItem *>(a.find("Toast"));
        const auto shown = [&](const QString &message) {
            a.call("toast", {message});
            for (const QQuickItem *child : toast->childItems())
                if (child->property("text").isValid())
                    return child->property("text").toString();
            return QString();
        };
        QCOMPARE(shown("“Heat” deleted"), "“Heat” deleted");
        const qreal low = toast->height();
        const QString cut = shown("Couldn't delete “A “quoted” " + QStringLiteral("long title ").repeated(30) + "”. Try again.");
        QVERIFY2(cut.startsWith("Couldn't delete “A “quoted” long title ") && cut.endsWith("…”. Try again."), qPrintable(cut));
        QVERIFY2(!shown("“" + QStringLiteral("a ").repeated(400) + "” deleted").contains(" …"), "space before the ellipsis");
        QCOMPARE(toast->height(), low);
        QVERIFY2(toast->width() > a.window->width() * 0.4, qPrintable(QString::number(toast->width())));
        const auto *menu = a.page()->property("menuBtn").value<QQuickItem *>();
        QVERIFY(menu->mapToScene({a.page()->property("menuRoom").toReal(), 0}).x() < toast->x());
        const QString full = "“A long title” " + QStringLiteral("and a long rest ").repeated(20);
        QCOMPARE(shown(full), full);
        QVERIFY(toast->height() > low);
    }

    void missingVideoSaysSo()
    {
        addMedia();
        App a(*m_data);
        QTRY_VERIFY(a.at("Home"));
        const int heat = card(a.library, "Heat").value("id").toInt();
        QVERIFY(QFile::remove(m_media->filePath("Heat (1995).mkv")));
        a.call("startPlayer", {heat, 0});
        QObject *dialog = a.find("ConfirmDialog");
        QTRY_VERIFY(dialog->property("shown").toBool());
        QCOMPARE(dialog->property("title").toString(), QStringLiteral("Can't find this video"));
        QTRY_COMPARE(a.focusText(), QStringLiteral("Update library"));
        a.press(Qt::Key_Return);
        QTRY_VERIFY(card(a.library, "Heat").isEmpty());
        QVERIFY(!card(a.library, "Alien").isEmpty());
    }
};

QTEST_MAIN(TstScreens)
#include "tst_screens.moc"
