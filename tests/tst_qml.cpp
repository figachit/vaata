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
#include <QSettings>
#include <QTemporaryDir>
#include <QThreadPool>
#include <QVariantMap>
#include <QWindow>
#include <QtQuickTest>
#include <algorithm>
#include <cstdlib>
#include <memory>

#include "LayoutAudit.h"
#include "core/AppSettings.h"
#include "core/JoinedFilm.h"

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
    Q_PROPERTY(QStringList opened MEMBER m_opened NOTIFY changed)
    Q_PROPERTY(QString pickerTitle MEMBER m_pickerTitle NOTIFY changed)
    Q_PROPERTY(QString pickerPath MEMBER m_pickerPath NOTIFY changed)
    Q_PROPERTY(QString confirmTitle MEMBER m_confirmTitle NOTIFY changed)
    Q_PROPERTY(QString confirmMessage MEMBER m_confirmMessage NOTIFY changed)
    Q_PROPERTY(double volume MEMBER m_volume NOTIFY changed)
    Q_PROPERTY(bool muted MEMBER m_muted NOTIFY changed)
    Q_PROPERTY(bool showRemaining MEMBER m_showRemaining NOTIFY changed)
    Q_PROPERTY(bool volumeButton MEMBER m_volumeButton NOTIFY changed)
    Q_PROPERTY(QObject *playbackOwner MEMBER m_playbackOwner NOTIFY changed)
    Q_PROPERTY(QJSValue confirmChoices READ confirmChoices NOTIFY changed)
    Q_PROPERTY(QJSValue confirmOptions READ confirmOptions NOTIFY changed)
    Q_PROPERTY(QString confirmClosed MEMBER m_confirmClosed NOTIFY changed)
public:
    using QObject::QObject;
    Q_INVOKABLE bool hoverAt(QObject *) const { return m_hoverAll; }
    QJSValue confirmChoices() const { return m_confirmChoices; }
    QJSValue confirmOptions() const { return m_confirmOptions; }
    Q_INVOKABLE void confirmDone(const QString &title)
    {
        m_confirmClosed = title;
        emit changed();
    }
    Q_INVOKABLE void keyMissed(const QVariant &) { ++m_missed; }
    Q_INVOKABLE int missed() const { return m_missed; }
    Q_INVOKABLE void resetMissed() { m_missed = 0; }
    Q_INVOKABLE void toast(const QString &text, int = 0)
    {
        m_lastToast = text;
        emit changed();
    }
    Q_INVOKABLE void makeRoom(bool) { }
    Q_INVOKABLE void toggleFullScreen() { }
    Q_INVOKABLE void startPlayer(int id, double position) { open(QStringLiteral("player %1 %2").arg(id).arg(position)); }
    Q_INVOKABLE void openArtwork(const QString &type, int id, const QString &title)
    {
        open(QStringLiteral("artwork %1 %2 %3").arg(type).arg(id).arg(title));
    }
    Q_INVOKABLE void openIdentify(const QString &type, int id, const QString &title, int year)
    {
        open(QStringLiteral("identify %1 %2 %3 %4").arg(type).arg(id).arg(title).arg(year));
    }
    Q_INVOKABLE void openFileInfoLoading(const QString &title) { open("loading " + title); }
    Q_INVOKABLE void openFileInfo(const QString &title, const QVariantMap &info)
    {
        open(QStringLiteral("info %1 %2").arg(title, info.value("size").toString()));
    }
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
                             const QJSValue &options = {})
    {
        m_confirmTitle = title;
        m_confirmMessage = message;
        m_confirmChoices = choices;
        m_confirmOptions = options;
        emit changed();
    }
signals:
    void changed();

private:
    void open(const QString &what)
    {
        m_opened.append(what);
        emit changed();
    }
    QStringList m_opened;
    QString m_lastToast, m_pickerTitle, m_pickerPath;
    double m_volume = 100;
    bool m_muted = false;
    bool m_showRemaining = true;
    bool m_volumeButton = true;
    QObject *m_playbackOwner = nullptr;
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
    QJSValue m_confirmChoices, m_confirmOptions;
    QString m_confirmClosed;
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
    Q_PROPERTY(bool playing MEMBER m_playing NOTIFY changed)
    Q_INVOKABLE bool saveProgress(int id, double position, double duration)
    {
        record(QStringLiteral("saveProgress %1 %2 %3").arg(id).arg(position).arg(duration));
        return true;
    }
    Q_INVOKABLE void saveTrackPrefs(int id, const QString &sid, const QString &aid, double delay, const QString &file)
    {
        record(QStringLiteral("saveTrackPrefs %1 %2 %3 %4 %5").arg(id).arg(sid, aid).arg(delay).arg(file));
    }
    Q_INVOKABLE void recordSession(int id, double, bool completed)
    {
        record(QStringLiteral("recordSession %1 %2").arg(id).arg(completed ? "true" : "false"));
    }
    Q_INVOKABLE void requestSegments(int id) { record(QStringLiteral("requestSegments %1").arg(id)); }
    Q_INVOKABLE void requestJoined(int id) { record(QStringLiteral("requestJoined %1").arg(id)); }
    Q_INVOKABLE void requestCrop(int id) { record(QStringLiteral("requestCrop %1").arg(id)); }
    Q_INVOKABLE void setFill(int id, bool fill) { record(QStringLiteral("setFill %1 %2").arg(id).arg(fill ? "true" : "false")); }
    Q_INVOKABLE void rescan() { record(QStringLiteral("rescan")); }
    Q_INVOKABLE QVariantMap fileState(int id) const { return m_answers.value(key("file", "item", id)).toMap(); }
    Q_INVOKABLE QString chapterThumb(const QString &, double) const { return {}; }
    Q_INVOKABLE QString sameTrack(const QVariantList &files, const QString &type, int from, int to, const QString &id) const
    {
        return JoinedFilm::sameTrack(files, type, from, to, id);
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
    Q_INVOKABLE void removeTitle(const QString &type, int id) { record(key("removeTitle", type, id)); }
    Q_INVOKABLE void deleteTitle(const QString &type, int id, const QStringList &confirmed)
    {
        record(key("deleteTitle", type, id) + ' ' + confirmed.join(','));
    }
    Q_INVOKABLE void hideWhileDeleting(const QString &type, int id) { record(key("hideWhileDeleting", type, id)); }
    Q_INVOKABLE void setWatched(const QString &type, int id, bool watched)
    {
        record(QStringLiteral("setWatched %1 %2 %3").arg(type).arg(id).arg(watched ? "true" : "false"));
    }
    Q_INVOKABLE void toggleFavorite(const QString &type, int id)
    {
        record(QStringLiteral("toggleFavorite %1 %2").arg(type).arg(id));
    }
    Q_INVOKABLE void toggleEpisodeFavorite(int id) { record(QStringLiteral("toggleEpisodeFavorite %1").arg(id)); }
    Q_INVOKABLE void requestFileInfo(int id) { record(QStringLiteral("requestFileInfo %1").arg(id)); }
    Q_INVOKABLE void refreshTitle(const QString &type, int id) { record(QStringLiteral("refreshTitle %1 %2").arg(type).arg(id)); }
signals:
    void changed();
    void deleteProgress(const QString &type, int id, int done, int total);
    void titleDeleted(const QString &type, int id, bool ok);
    void fileInfoReady(int itemId, const QVariantMap &info);
    void artworkOptionsReady(const QVariantMap &options);
    void artworkImported(const QString &kind, const QString &error);
    void artworkReset();
    void artworkPreviewReady(const QString &thumbUrl, const QString &source);
    void revisionChanged();
    void frameTaken(int itemId, const QString &url);
    void segmentsFound(int itemId, const QVariantMap &found);
    void joinedReady(int itemId, const QVariantMap &film);
    void cropFound(int itemId, const QString &crop);
    void chapterThumbReady(const QString &videoPath, double seconds, const QString &url);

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
    bool m_playing = false;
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
    void keyPressed(int key);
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
    Q_PROPERTY(bool suppressed MEMBER m_suppressed)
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
    bool m_suppressed = false;
    QStringList m_played;
};

class CecStub : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;
signals:
    void tvTurnedOff();
};

class InhibitorStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool active MEMBER m_active)
public:
    using QObject::QObject;

private:
    bool m_active = false;
};

class TrailersStub : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE void resolve(const QString &) { }
    Q_INVOKABLE void cancel() { }
signals:
    void resolved(const QString &key, const QString &video, const QString &audio, const QString &userAgent, const QString &error);
    void detailsResolved(const QString &key, const QVariantList &captions, const QVariantList &sizes, int height);
};

class MediaControlsStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap now MEMBER m_now)
    Q_PROPERTY(double position MEMBER m_position)
public:
    using QObject::QObject;
signals:
    void asked(const QString &action, double value);

private:
    QVariantMap m_now;
    double m_position = 0;
};

class SubtitleServiceStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool configured MEMBER m_configured NOTIFY changed)
    Q_PROPERTY(bool busy MEMBER m_busy NOTIFY changed)
    Q_PROPERTY(QStringList calls MEMBER m_calls NOTIFY changed)
public:
    using QObject::QObject;
    Q_INVOKABLE void search(const QString &path, const QString &title, int season, int episode)
    {
        m_calls.append(QStringLiteral("search %1 %2 %3 %4").arg(path, title).arg(season).arg(episode));
    }
    Q_INVOKABLE void download(int id, const QString &path, const QString &language)
    {
        m_calls.append(QStringLiteral("download %1 %2 %3").arg(id).arg(path, language));
    }
signals:
    void changed();
    void results(const QVariantList &items);
    void downloaded(const QString &path);
    void error(const QString &message);

private:
    bool m_configured = true;
    bool m_busy = false;
    QStringList m_calls;
};

class SettingsStub : public AppSettings {
    Q_OBJECT
public:
    SettingsStub() { reset(); }
    Q_INVOKABLE void reset()
    {
        QSettings().clear();
        setAutoplayNext(false);
    }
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

class SeekFramesStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString source MEMBER m_source NOTIFY changed)
    Q_PROPERTY(QStringList wants MEMBER m_wants NOTIFY changed)
public:
    using QObject::QObject;
    Q_INVOKABLE void want(const QString &path, double seconds, int)
    {
        m_wants << QStringLiteral("%1 %2").arg(path).arg(qRound(seconds));
        emit changed();
    }
    Q_INVOKABLE void clear()
    {
        m_source.clear();
        emit changed();
    }
    Q_INVOKABLE void close() { clear(); }
signals:
    void changed();

private:
    QString m_source;
    QStringList m_wants;
};
class SeekProvider : public QQuickImageProvider {
public:
    SeekProvider()
        : QQuickImageProvider(Image)
    {
    }
    QImage requestImage(const QString &, QSize *size, const QSize &) override
    {
        QImage img(160, 90, QImage::Format_RGB888);
        img.fill(QColor(40, 120, 200));
        *size = img.size();
        return img;
    }
};

class AuditStub : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE QStringList run(QQuickItem *root) const { return LayoutAudit::run(root); }
};

class Setup : public QObject {
    Q_OBJECT
    QTemporaryDir m_config;
    std::unique_ptr<SettingsStub> m_settings;

public slots:
    void applicationAvailable()
    {
        QCoreApplication::setOrganizationName(QStringLiteral("vaata-tests"));
        QSettings::setPath(QSettings::NativeFormat, QSettings::UserScope, m_config.path());
        m_settings = std::make_unique<SettingsStub>();
    }
    void qmlEngineAvailable(QQmlEngine *engine)
    {
        engine->addImportPath(QStringLiteral(VAATA_QMLTEST_DIR));
        engine->addImageProvider(QStringLiteral("slow"), new SlowProvider);
        engine->addImageProvider(QStringLiteral("seek"), new SeekProvider);
        engine->rootContext()->setContextProperty(QStringLiteral("seekFrames"), new SeekFramesStub(engine));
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
        engine->rootContext()->setContextProperty(QStringLiteral("settings"), m_settings.get());
        engine->rootContext()->setContextProperty(QStringLiteral("keyInjector"), new KeyInjectorStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("gamepad"), new GamepadStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("cec"), new CecStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("inhibitor"), new InhibitorStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("mediaControls"), new MediaControlsStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("trailers"), new TrailersStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("opensubs"), new SubtitleServiceStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("keySender"), new KeySenderStub(engine));
    }
};
} // namespace

QUICK_TEST_MAIN_WITH_SETUP(vaata_qml, Setup)

#include "tst_qml.moc"
