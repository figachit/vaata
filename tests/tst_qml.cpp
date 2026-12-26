// Copies of the real QML files from VAATA_QMLTEST_DIR (see CMakeLists.txt), with stand-ins for the app's objects.
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QImage>
#include <QKeyEvent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickAsyncImageProvider>
#include <QQuickItem>
#include <QThreadPool>
#include <QVariantMap>
#include <QWindow>
#include <QtQuickTest>
#include <algorithm>
#include <cstdlib>

#include "LayoutAudit.h"

namespace {
// hoverAll: the pointer is over whatever asks.
class AppStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(double holdKeyAt MEMBER m_holdKeyAt)
    Q_PROPERTY(bool hintsShown MEMBER m_hintsShown NOTIFY changed)
    Q_PROPERTY(bool builtinKeyboard MEMBER m_builtinKeyboard NOTIFY changed)
    Q_PROPERTY(QVariantList mouseHints MEMBER m_mouseHints NOTIFY changed)
    Q_PROPERTY(QVariant mouseHintsOwner MEMBER m_mouseHintsOwner NOTIFY changed)
    Q_PROPERTY(bool pointerShown MEMBER m_hoverAll NOTIFY changed)
    Q_PROPERTY(bool hoverAll MEMBER m_hoverAll NOTIFY changed)
    Q_PROPERTY(QString lastToast MEMBER m_lastToast NOTIFY changed)
    Q_PROPERTY(int backs MEMBER m_backs NOTIFY changed)
    Q_PROPERTY(QString pickerTitle MEMBER m_pickerTitle NOTIFY changed)
    Q_PROPERTY(QString pickerPath MEMBER m_pickerPath NOTIFY changed)
    Q_PROPERTY(QString confirmTitle MEMBER m_confirmTitle NOTIFY changed)
    Q_PROPERTY(QString confirmMessage MEMBER m_confirmMessage NOTIFY changed)
    Q_PROPERTY(QJSValue confirmChoices READ confirmChoices NOTIFY changed)
public:
    using QObject::QObject;
    Q_INVOKABLE bool hoverAt(QObject *) const { return m_hoverAll; }
    QJSValue confirmChoices() const { return m_confirmChoices; }
    Q_INVOKABLE void keyMissed(const QVariant &) { ++m_missed; }
    Q_INVOKABLE int missed() const { return m_missed; }
    Q_INVOKABLE void resetMissed() { m_missed = 0; }
    Q_INVOKABLE void toast(const QString &text)
    {
        m_lastToast = text;
        emit changed();
    }
    Q_INVOKABLE void steamKeyboardShown(bool) { }
    Q_INVOKABLE void back()
    {
        ++m_backs;
        emit changed();
    }
    Q_INVOKABLE void openFolderPicker(const QVariantMap &props)
    {
        m_pickerTitle = props.value("title").toString();
        m_pickerPath = props.value("path").toString();
        emit changed();
    }
    Q_INVOKABLE void leaveTitlePage() { back(); }
    Q_INVOKABLE void confirm(const QString &title, const QString &message, const QJSValue &choices, const QJSValue & = {},
                             const QJSValue & = {})
    {
        m_confirmTitle = title;
        m_confirmMessage = message;
        m_confirmChoices = choices;
        emit changed();
    }
signals:
    void changed();

private:
    QString m_lastToast, m_pickerTitle, m_pickerPath;
    int m_backs = 0;
    double m_holdKeyAt = 0;
    bool m_hintsShown = false;
    bool m_builtinKeyboard = false;
    QVariantList m_mouseHints;
    QVariant m_mouseHintsOwner;
    bool m_hoverAll = true;
    int m_missed = 0;
    QString m_confirmTitle;
    QString m_confirmMessage;
    QJSValue m_confirmChoices;
};

class LibraryStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(QStringList calls MEMBER m_calls NOTIFY changed)
    Q_PROPERTY(bool custom MEMBER m_custom NOTIFY changed)
    Q_PROPERTY(QString tmdbKeyStatus MEMBER m_tmdbKeyStatus NOTIFY changed)
public:
    using QObject::QObject;
    Q_INVOKABLE void artworkOptions(const QString &, int) { }
    Q_INVOKABLE void cancelArtworkOptions() { }
    Q_INVOKABLE QString previewFor(const QString &) const { return {}; }
    Q_INVOKABLE bool hasCustomArtwork(const QString &, int) const { return m_custom; }
    Q_INVOKABLE void setArtwork(const QString &type, int id, const QString &kind, const QString &path)
    {
        m_custom = true;
        record(QStringLiteral("setArtwork %1 %2 %3 %4").arg(type).arg(id).arg(kind, path));
    }
    Q_INVOKABLE void useArtworkFile(const QString &type, int id, const QString &kind, const QString &file)
    {
        record(QStringLiteral("useArtworkFile %1 %2 %3 %4").arg(type).arg(id).arg(kind, file));
    }
    Q_INVOKABLE void importArtwork(const QString &, int, const QString &, const QString &) { }
    Q_INVOKABLE QVariantList listImages(const QString &) { return {}; }
    Q_INVOKABLE QVariantList listDirs(const QString &path)
    {
        return {QVariantMap{{"name", "a"}, {"path", path + "/a"}}, QVariantMap{{"name", "b"}, {"path", path + "/b"}}};
    }
    Q_INVOKABLE QVariantList quickLocations() { return {QVariantMap{{"icon", "home"}, {"name", "Home"}, {"path", "/home/u"}}}; }
    Q_INVOKABLE void resetArtwork(const QString &type, int id)
    {
        m_custom = false;
        record(QStringLiteral("resetArtwork %1 %2").arg(type).arg(id));
    }
    Q_PROPERTY(QVariantMap facets MEMBER m_facets NOTIFY changed)
    Q_INVOKABLE QVariantMap gridFacets(const QString &) const { return m_facets; }
    // A C++ list, as the real search() gives: to QML it is not a JS array.
    Q_INVOKABLE QVariantList search(const QString &, const QString & = {}) const
    {
        return {QVariantMap{{"type", "movie"}, {"id", 1}, {"title", "Heat"}},
                QVariantMap{{"type", "movie"}, {"id", 2}, {"title", "Alien"}}};
    }
    Q_INVOKABLE void requestFrame(int itemId) { record(QStringLiteral("requestFrame %1").arg(itemId)); }
    Q_INVOKABLE void markSeen(const QString &type, int id) { record(QStringLiteral("markSeen %1 %2").arg(type).arg(id)); }
    Q_INVOKABLE void setSeasonWatched(int showId, int season, bool watched)
    {
        record(QStringLiteral("setSeasonWatched %1 %2 %3").arg(showId).arg(season).arg(watched ? "true" : "false"));
    }
    Q_PROPERTY(QVariantMap answers MEMBER m_answers NOTIFY changed)
    Q_INVOKABLE QVariantMap details(const QString &type, int id) const
    {
        return m_answers.value(key("details", type, id)).toMap();
    }
    Q_INVOKABLE QVariantMap removalInfo(const QString &type, int id) const
    {
        return m_answers.value(key("removal", type, id)).toMap();
    }
    Q_INVOKABLE QVariantMap playInfo(int id) const { return m_answers.value(key("play", "item", id)).toMap(); }
    Q_INVOKABLE void setHidden(const QString &type, int id, bool hidden)
    {
        record(QStringLiteral("setHidden %1 %2 %3").arg(type).arg(id).arg(hidden ? "true" : "false"));
    }
    Q_INVOKABLE bool removeTitle(const QString &type, int id, bool files, const QStringList &confirmed = {})
    {
        record(QStringLiteral("removeTitle %1 %2 %3 %4").arg(type).arg(id).arg(files ? "true" : "false", confirmed.join(',')));
        return true;
    }
    Q_INVOKABLE void refreshTitle(const QString &type, int id) { record(QStringLiteral("refreshTitle %1 %2").arg(type).arg(id)); }
signals:
    void changed();
    void fileInfoReady(int itemId, const QVariantMap &info);
    void artworkOptionsReady(const QVariantMap &options);
    void artworkImported(const QString &kind, const QString &error);
    void artworkReset();
    void artworkPreviewReady(const QString &thumbUrl, const QString &source);
    void revisionChanged();
    void frameTaken(int itemId, const QString &url);

private:
    void record(const QString &call)
    {
        m_calls.append(call);
        emit changed();
    }
    static QString key(const char *what, const QString &type, int id)
    {
        return QStringLiteral("%1 %2 %3").arg(QLatin1String(what), type).arg(id);
    }
    QVariantMap m_answers;
    QStringList m_calls;
    bool m_custom = false;
    QString m_tmdbKeyStatus = QStringLiteral("valid");
    QVariantMap m_facets;
};

// QML's TestCase cannot mark a key as a repeat.
class KeySenderStub : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE void send(int key, bool press, bool autoRepeat)
    {
        QWindow *w = QGuiApplication::focusWindow();
        if (!w)
            return;
        const QString text = key == Qt::Key_Space ? QStringLiteral(" ") : QString();
        QKeyEvent e(press ? QEvent::KeyPress : QEvent::KeyRelease, key, Qt::NoModifier, text, autoRepeat);
        QCoreApplication::sendEvent(w, &e);
    }
};

class KeyInjectorStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool mouseActive MEMBER m_mouseActive NOTIFY changed)
    Q_PROPERTY(QString inputMode MEMBER m_inputMode NOTIFY changed)
    Q_PROPERTY(QStringList spaced MEMBER m_spaced NOTIFY changed)
public:
    using QObject::QObject;
    Q_INVOKABLE void hideCursor(bool) { }
    Q_INVOKABLE void consumeHeld() { }
    Q_INVOKABLE void spaceAsEnter(bool press, bool autoRepeat)
    {
        m_spaced.append(QString::fromLatin1(press ? "press" : "release") + QLatin1String(autoRepeat ? " repeat" : ""));
        emit changed();
    }
    Q_INVOKABLE void noteMouse()
    {
        m_mouseActive = true;
        emit changed();
    }
signals:
    void changed();
    void pointerPressed(const QPointF &pos);
    void pointerMoved(const QPointF &pos);

private:
    bool m_mouseActive = false;
    QString m_inputMode = QStringLiteral("keyboard");
    QStringList m_spaced;
};

class GamepadStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString style MEMBER m_style CONSTANT)
public:
    using QObject::QObject;

private:
    QString m_style = QStringLiteral("deck");
};

class SoundsStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(QStringList played MEMBER m_played CONSTANT)
public:
    using QObject::QObject;
    Q_INVOKABLE void input() { ++m_inputs; }
    Q_INVOKABLE void play(const QString &name) { m_played.append(name); }
    Q_INVOKABLE int inputs() const { return m_inputs; }
    Q_INVOKABLE void reset()
    {
        m_inputs = 0;
        m_played.clear();
    }

private:
    int m_inputs = 0;
    QStringList m_played;
};

class SettingsStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(int coverColumns MEMBER m_columns NOTIFY changed)
    Q_PROPERTY(bool coverTitles MEMBER m_titles NOTIFY changed)
    Q_PROPERTY(bool autoplayNext MEMBER m_autoplayNext NOTIFY changed)
    Q_PROPERTY(bool skipIntro MEMBER m_skipIntro NOTIFY changed)
    Q_PROPERTY(bool findIntros MEMBER m_findIntros NOTIFY changed)
public:
    using QObject::QObject;
    Q_INVOKABLE QVariantMap gridOptions(const QString &category) const { return m_grid.value(category).toMap(); }
    Q_INVOKABLE void setGridOptions(const QString &category, const QVariantMap &options)
    {
        m_grid.insert(category, options);
        emit gridOptionsChanged();
    }
    Q_INVOKABLE void forgetGridOptions() { m_grid.clear(); }
signals:
    void changed();
    void gridOptionsChanged();

private:
    QVariantMap m_grid;
    int m_columns = 0;
    bool m_titles = true;
    bool m_autoplayNext = false;
    bool m_skipIntro = false;
    bool m_findIntros = true;
};

// A pixel is off when a channel differs by more than 40. The average catches a faint fill over a wide area.
class GoldenStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(double tolerance MEMBER m_tolerance CONSTANT)
    Q_PROPERTY(double meanTolerance MEMBER m_meanTolerance CONSTANT)
public:
    using QObject::QObject;
    // One folder per run: the dev and ci builds may run at once.
    Q_INVOKABLE QString tempPath(const QString &name) const
    {
        const QString dir = QDir::temp().filePath(QStringLiteral("vaata-goldens-%1").arg(QCoreApplication::applicationPid()));
        QDir().mkpath(dir);
        return QDir(dir).filePath(name + QStringLiteral(".png"));
    }
    Q_INVOKABLE double offShare(const QString &a, const QString &b) const { return diff(a, b).off; }
    Q_INVOKABLE double meanDiff(const QString &a, const QString &b) const { return diff(a, b).mean; }
    Q_INVOKABLE QVariantMap check(const QString &actual, const QString &name) const
    {
        const QString path = QDir(QStringLiteral(VAATA_GOLDENS_DIR)).filePath(name + QStringLiteral(".png"));
        const bool update = qEnvironmentVariableIntValue("VAATA_UPDATE_GOLDENS") == 1;
        if (update || !QFile::exists(path)) {
            QDir().mkpath(QStringLiteral(VAATA_GOLDENS_DIR));
            QFile::remove(path);
            const bool written = QFile::copy(actual, path);
            return {
                {QStringLiteral("ok"), update && written},
                {QStringLiteral("off"), 0.0},
                {QStringLiteral("message"),
                 written ? QStringLiteral("written %1: look at it").arg(path) : QStringLiteral("could not write %1").arg(path)}};
        }
        const Diff d = diff(actual, path);
        const bool ok = d.off >= 0 && d.off <= m_tolerance && d.mean <= m_meanTolerance;
        return {{QStringLiteral("ok"), ok},
                {QStringLiteral("off"), d.off},
                {QStringLiteral("message"),
                 d.off < 0 ? QStringLiteral("%1: a picture could not be read (%2)").arg(name, actual)
                           : QStringLiteral("%1: %2 % of pixels off, %3 on average (picture at %4)")
                                 .arg(name)
                                 .arg(d.off * 100, 0, 'f', 2)
                                 .arg(d.mean, 0, 'f', 2)
                                 .arg(actual)}};
    }

private:
    struct Diff {
        double off = -1;
        double mean = -1;
    };
    static Diff diff(const QString &a, const QString &b)
    {
        const QImage x = QImage(a).convertToFormat(QImage::Format_ARGB32);
        const QImage y = QImage(b).convertToFormat(QImage::Format_ARGB32);
        if (x.isNull() || y.isNull())
            return {};
        const int w = std::max(x.width(), y.width()), h = std::max(x.height(), y.height());
        const int ow = std::min(x.width(), y.width()), oh = std::min(x.height(), y.height());
        const qint64 outside = qint64(w) * h - qint64(ow) * oh;
        qint64 off = outside, sum = outside * 255;
        for (int row = 0; row < oh; ++row) {
            const auto *p = reinterpret_cast<const QRgb *>(x.constScanLine(row));
            const auto *q = reinterpret_cast<const QRgb *>(y.constScanLine(row));
            for (int col = 0; col < ow; ++col) {
                const int d = std::max({std::abs(qRed(p[col]) - qRed(q[col])), std::abs(qGreen(p[col]) - qGreen(q[col])),
                                        std::abs(qBlue(p[col]) - qBlue(q[col])), std::abs(qAlpha(p[col]) - qAlpha(q[col]))});
                off += d > 40 ? 1 : 0;
                sum += d;
            }
        }
        const double n = double(w) * h;
        return {double(off) / n, double(sum) / n};
    }
    double m_tolerance = 0.005;
    double m_meanTolerance = 1.0;
};

// As image://art does: made on another thread, handed over later.
class SlowResponse : public QQuickImageResponse {
public:
    explicit SlowResponse(const QSize &size)
    {
        QThreadPool::globalInstance()->start([this, size]() {
            m_image = QImage(size.width() > 0 ? size.width() : 400, 600, QImage::Format_RGB32);
            m_image.fill(Qt::darkCyan);
            emit finished();
        });
    }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_image); }

private:
    QImage m_image;
};
class SlowProvider : public QQuickAsyncImageProvider {
public:
    QQuickImageResponse *requestImageResponse(const QString &, const QSize &size) override { return new SlowResponse(size); }
};

class AuditStub : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE QStringList run(QQuickItem *root) const { return LayoutAudit::run(root); }
};

class Setup : public QObject {
    Q_OBJECT
public slots:
    void qmlEngineAvailable(QQmlEngine *engine)
    {
        engine->addImportPath(QStringLiteral(VAATA_QMLTEST_DIR));
        engine->addImageProvider(QStringLiteral("slow"), new SlowProvider);
        // Without the app's font every golden would fail with no hint why.
        for (const char *f : {"Regular", "Medium", "SemiBold", "Bold"}) {
            const QString path = QStringLiteral(VAATA_FONTS_DIR "/Inter-%1.ttf").arg(QLatin1String(f));
            if (QFontDatabase::addApplicationFont(path) < 0)
                qFatal("tst_qml: could not load the font %s", qPrintable(path));
        }
        engine->rootContext()->setContextProperty(QStringLiteral("audit"), new AuditStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("golden"), new GoldenStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("app"), new AppStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("launchedFromSteam"), false);
        engine->rootContext()->setContextProperty(QStringLiteral("sounds"), new SoundsStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("library"), new LibraryStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("settings"), new SettingsStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("keyInjector"), new KeyInjectorStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("gamepad"), new GamepadStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("keySender"), new KeySenderStub(engine));
    }
};
} // namespace

QUICK_TEST_MAIN_WITH_SETUP(vaata_qml, Setup)

#include "tst_qml.moc"
