#include "MpvItem.h"
#include "MpvNode.h"
#include "core/DiscInfo.h"
#include "core/JoinedFilm.h"

#include <QCoreApplication>
#include <QGuiApplication>
#include <QLocale>
#include <QOpenGLContext>
#include <QOpenGLFramebufferObject>
#include <QQuickOpenGLUtils>
#include <QQuickWindow>
#include <QThreadPool>
#include <QtConcurrentRun>
#include <mpv/client.h>
#include <mpv/render_gl.h>

#include <cmath>

#if __has_include(<QtGui/qguiapplication_platform.h>)
#include <QtGui/qguiapplication_platform.h>
#endif

namespace {

void *getProcAddress(void *, const char *name)
{
    QOpenGLContext *ctx = QOpenGLContext::currentContext();
    return ctx ? reinterpret_cast<void *>(ctx->getProcAddress(QByteArray(name))) : nullptr;
}

void onRedraw(void *ctx)
{
    QMetaObject::invokeMethod(static_cast<MpvItem *>(ctx), "doUpdate", Qt::QueuedConnection);
}

class MpvRenderer : public QQuickFramebufferObject::Renderer {
public:
    explicit MpvRenderer(MpvItem *item)
        : m_item(item)
        , m_mpv(item->handle())
    {
    }

    // The renderer owns the core: its context must be freed first, and the item may be gone.
    ~MpvRenderer() override
    {
        if (m_ctx)
            mpv_render_context_free(m_ctx);
        mpv_terminate_destroy(m_mpv);
    }

    QOpenGLFramebufferObject *createFramebufferObject(const QSize &size) override
    {
        if (!m_ctx) {
            mpv_opengl_init_params glInit{getProcAddress, nullptr};
            mpv_render_param params[4] = {
                {MPV_RENDER_PARAM_API_TYPE, const_cast<char *>(MPV_RENDER_API_TYPE_OPENGL)},
                {MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, &glInit},
                {MPV_RENDER_PARAM_INVALID, nullptr},
                {MPV_RENDER_PARAM_INVALID, nullptr},
            };
#if defined(QT_FEATURE_xcb) && QT_CONFIG(xcb)
            if (auto *x11 = qGuiApp->nativeInterface<QNativeInterface::QX11Application>())
                params[2] = {MPV_RENDER_PARAM_X11_DISPLAY, x11->display()};
#endif
#if QT_CONFIG(wayland)
            if (auto *wl = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>())
                params[2] = {MPV_RENDER_PARAM_WL_DISPLAY, wl->display()};
#endif
            if (mpv_render_context_create(&m_ctx, m_mpv, params) < 0) {
                qWarning("Failed to initialise mpv OpenGL render context");
                m_ctx = nullptr;
            }
            m_item->setRenderContext(m_ctx);
            if (m_ctx)
                mpv_render_context_set_update_callback(m_ctx, onRedraw, m_item);
        }
        return QQuickFramebufferObject::Renderer::createFramebufferObject(size);
    }

    void render() override
    {
        if (!m_ctx)
            return;
        QOpenGLFramebufferObject *fbo = framebufferObject();
        mpv_opengl_fbo mpfbo{static_cast<int>(fbo->handle()), fbo->width(), fbo->height(), 0};
        int flipY = 0;
        mpv_render_param params[] = {
            {MPV_RENDER_PARAM_OPENGL_FBO, &mpfbo},
            {MPV_RENDER_PARAM_FLIP_Y, &flipY},
            {MPV_RENDER_PARAM_INVALID, nullptr},
        };
        mpv_render_context_render(m_ctx, params);
        QQuickOpenGLUtils::resetOpenGLState();
    }

private:
    MpvItem *m_item;
    mpv_handle *m_mpv;
    mpv_render_context *m_ctx = nullptr;
};

} // namespace

MpvItem::MpvItem(QQuickItem *parent)
    : QQuickFramebufferObject(parent)
{

    m_mpv = mpv_create();
    if (!m_mpv)
        qFatal("Could not create mpv context");

    auto opt = [this](const char *k, const char *v) { mpv_set_option_string(m_mpv, k, v); };
    opt("vo", "libmpv");
    opt("hwdec", "auto-safe");
    opt("keep-open", "yes");
    opt("idle", "yes");
    opt("input-default-bindings", "no");
    opt("input-vo-keyboard", "no");
    opt("osc", "no");
    opt("osd-level", "0");
    opt("ytdl", "no");
    opt("config", "no");
    opt("load-scripts", "no");
    opt("audio-display", "no");
    // The name in the system's volume mixer.
    opt("audio-client-name", "Vaata");
    opt("title", "${media-title}");
    opt("sub-file-paths", "subs:Subs:subtitles:Subtitles:Sub:sub");
    opt("demuxer-max-bytes", "150MiB");
    opt("cache", "auto");
    opt("hr-seek", "default");
    // Only filters video marked interlaced.
    opt("deinterlace", "auto");
    opt("tone-mapping", "auto");
    opt("target-colorspace-hint", "no");
    opt("screenshot-directory", "~~desktop/");
    opt("sub-fonts-dir", QByteArray(QCoreApplication::applicationDirPath().toUtf8() + "/../share/vaata/fonts").constData());

    if (mpv_initialize(m_mpv) < 0)
        qFatal("Could not initialise mpv");
    m_sideKinds = MpvNode::sideKinds(m_mpv);

    mpv_observe_property(m_mpv, 0, "time-pos", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "duration", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "pause", MPV_FORMAT_FLAG);
    mpv_observe_property(m_mpv, 0, "paused-for-cache", MPV_FORMAT_FLAG);
    // On a slow drive a jump stalls here, not in the cache.
    mpv_observe_property(m_mpv, 0, "seeking", MPV_FORMAT_FLAG);
    mpv_observe_property(m_mpv, 0, "eof-reached", MPV_FORMAT_FLAG);
    mpv_observe_property(m_mpv, 0, "track-list", MPV_FORMAT_NODE);
    mpv_observe_property(m_mpv, 0, "chapter-list", MPV_FORMAT_NODE);
    mpv_observe_property(m_mpv, 0, "chapter", MPV_FORMAT_INT64);
    mpv_observe_property(m_mpv, 0, "sid", MPV_FORMAT_STRING);
    mpv_observe_property(m_mpv, 0, "aid", MPV_FORMAT_STRING);
    mpv_observe_property(m_mpv, 0, "sub-delay", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "speed", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "hwdec-current", MPV_FORMAT_STRING);

    mpv_request_log_messages(m_mpv, qEnvironmentVariableIsSet("VAATA_MPV_DEBUG") ? "v" : "warn");
    mpv_set_wakeup_callback(m_mpv, MpvItem::onWakeup, this);
}

MpvItem::~MpvItem()
{
    mpv_set_wakeup_callback(m_mpv, nullptr, nullptr);
    if (m_gl)
        mpv_render_context_set_update_callback(m_gl, nullptr, nullptr);
    // Else the renderer owns it (see ~MpvRenderer).
    if (!m_rendererCreated)
        mpv_terminate_destroy(m_mpv);
    m_mpv = nullptr;
}

QQuickFramebufferObject::Renderer *MpvItem::createRenderer() const
{
    window()->setPersistentGraphics(true);
    window()->setPersistentSceneGraph(true);
    m_rendererCreated = true;
    return new MpvRenderer(const_cast<MpvItem *>(this));
}

void MpvItem::doUpdate()
{
    update();
}

void MpvItem::onWakeup(void *ctx)
{
    QMetaObject::invokeMethod(static_cast<MpvItem *>(ctx), "onMpvEvents", Qt::QueuedConnection);
}

void MpvItem::onMpvEvents()
{
    while (m_mpv) {
        mpv_event *ev = mpv_wait_event(m_mpv, 0);
        if (ev->event_id == MPV_EVENT_NONE)
            break;
        switch (ev->event_id) {
        case MPV_EVENT_PROPERTY_CHANGE: {
            auto *p = static_cast<mpv_event_property *>(ev->data);
            handlePropertyChange(p->name, p->format, p->data);
            break;
        }
        case MPV_EVENT_LOG_MESSAGE: {
            auto *m = static_cast<mpv_event_log_message *>(ev->data);
            qInfo().noquote() << "mpv[" << m->prefix << "]" << QString::fromUtf8(m->text).trimmed();
            break;
        }
        case MPV_EVENT_START_FILE: m_loaded = false; break;
        case MPV_EVENT_FILE_LOADED:
            m_loaded = true;
            emit fileLoaded();
            break;
        case MPV_EVENT_END_FILE: {
            m_loaded = false;
            auto *e = static_cast<mpv_event_end_file *>(ev->data);
            QString reason;
            switch (e->reason) {
            case MPV_END_FILE_REASON_EOF: reason = "eof"; break;
            case MPV_END_FILE_REASON_STOP: reason = "stop"; break;
            case MPV_END_FILE_REASON_ERROR: reason = QString("error: ") + mpv_error_string(e->error); break;
            default: reason = "other"; break;
            }
            emit endFile(reason);
            break;
        }
        default: break;
        }
    }
}

void MpvItem::handlePropertyChange(const char *name, int format, void *data)
{
    const QByteArray n(name);
    const bool has = format != MPV_FORMAT_NONE && data;
    auto dbl = [&]() { return has ? *static_cast<double *>(data) : 0.0; };
    auto flag = [&]() { return has && *static_cast<int *>(data); };
    auto str = [&]() { return has ? QString::fromUtf8(*static_cast<char **>(data)) : QString(); };

    if (n == "time-pos") {
        m_position = dbl();
        const bool jumped = std::abs(m_position - m_emittedPosition) > 1.0;
        if (jumped || !m_positionClock.isValid() || m_positionClock.elapsed() >= 250) {
            m_emittedPosition = m_position;
            m_positionClock.start();
            emit positionChanged();
        }
    } else if (n == "duration") {
        m_duration = dbl();
        emit durationChanged();
    } else if (n == "pause") {
        m_paused = flag();
        if (m_emittedPosition != m_position) {
            m_emittedPosition = m_position;
            emit positionChanged();
        }
        emit pausedChanged();
    } else if (n == "paused-for-cache") {
        m_buffering = flag();
        emit bufferingChanged();
    } else if (n == "seeking") {
        m_seeking = flag();
        emit seekingChanged();
    } else if (n == "eof-reached") {
        m_eof = flag();
        emit eofChanged();
    } else if (n == "track-list") {
        m_tracks = has ? MpvNode::toVariant(static_cast<mpv_node *>(data)).toList() : QVariantList();
        emit tracksChanged();
        // mpv drops a video it can't decode and plays the sound over a black screen.
        if (m_loaded && MpvNode::videoDropped(m_tracks)) {
            m_loaded = false;
            emit endFile(QStringLiteral("error: the video can't be decoded"));
        }
    } else if (n == "chapter-list") {
        m_chapters = has ? MpvNode::toVariant(static_cast<mpv_node *>(data)).toList() : QVariantList();
        emit chaptersChanged();
    } else if (n == "chapter") {
        m_chapter = has ? int(*static_cast<int64_t *>(data)) : -1;
        emit chapterChanged();
    } else if (n == "sid") {
        m_sid = str();
        emit sidChanged();
    } else if (n == "aid") {
        m_aid = str();
        emit aidChanged();
    } else if (n == "sub-delay") {
        m_subDelay = dbl();
        emit subDelayChanged();
    } else if (n == "speed") {
        m_speed = has ? dbl() : 1.0;
        emit speedChanged();
    } else if (n == "hwdec-current" && has) {
        qInfo().noquote() << "video decoding:" << (str() == "no" ? QStringLiteral("software") : "hardware, " + str());
    }
}

QVariantList MpvItem::tracks() const
{
    return JoinedFilm::tracksOf(m_tracks, m_fileTracks, m_fileIndex);
}

void MpvItem::setFileTracks(const QVariantList &tracks)
{
    if (m_fileTracks == tracks)
        return;
    m_fileTracks = tracks;
    emit tracksChanged();
}

void MpvItem::setFileIndex(int index)
{
    if (m_fileIndex == index)
        return;
    m_fileIndex = index;
    if (!m_fileTracks.isEmpty())
        emit tracksChanged();
}

void MpvItem::setPaused(bool p)
{
    setProp("pause", p);
}

void MpvItem::setRenderContext(mpv_render_context *ctx)
{
    m_gl = ctx;
    QMetaObject::invokeMethod(this, ctx ? "onRenderReady" : "onRenderFailed", Qt::QueuedConnection);
}

// Without a render context nothing can play: an error, not a black screen forever.
void MpvItem::onRenderFailed()
{
    if (!std::exchange(m_pendingPath, QString()).isEmpty())
        emit endFile(QStringLiteral("error: video output unavailable"));
}

void MpvItem::onRenderReady()
{
    m_renderReady = true;
    if (!m_pendingPath.isEmpty()) {
        const QString path = std::exchange(m_pendingPath, QString());
        loadFile(path, m_pendingStart);
    }
}

void MpvItem::loadFile(const QString &path, double start)
{
    if (!m_renderReady) {
        m_pendingPath = path;
        m_pendingStart = start;
        update(); // so the renderer gets created
        return;
    }
    const int load = ++m_load;
    const QString url = DiscInfo::playPath(path);
    if (!DiscInfo::isDisc(url)) {
        MpvNode::load(m_mpv, url, start);
        setProp("pause", false);
        return;
    }
    command({"stop"});
    // Not the global pool: a scan can fill it.
    static QThreadPool pool;
    QtConcurrent::run(&pool, DiscInfo::filesBeside, url, m_sideKinds)
        .then(this, [this, load, url, start](const DiscInfo::SideFiles &beside) {
            if (load != m_load)
                return;
            if (beside.refused)
                qWarning() << "A subtitle or audio file beside the disc can't be read:" << url;
            MpvNode::load(m_mpv, url, start, beside);
            setProp("pause", false);
        });
}

void MpvItem::stop()
{
    ++m_load;
    command({"stop"});
}

void MpvItem::seek(double seconds, bool absolute)
{
    command({"seek", seconds, absolute ? "absolute" : "relative"});
}

void MpvItem::command(const QVariantList &args)
{
    MpvNode::command(m_mpv, args);
}

void MpvItem::setProp(const QString &name, const QVariant &value)
{
    MpvNode::Builder b(value);
    mpv_set_property_async(m_mpv, 0, name.toUtf8().constData(), MPV_FORMAT_NODE, b.node());
}

QString MpvItem::languageName(const QString &code)
{
    return MpvNode::languageName(code);
}

QString MpvItem::trackName(const QString &lang, const QString &title)
{
    return MpvNode::trackName(lang, title);
}
