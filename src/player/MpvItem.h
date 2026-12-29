#pragma once

#include "core/DiscInfo.h"

#include <QElapsedTimer>
#include <QQuickFramebufferObject>
#include <QVariant>
#include <QtQml/qqmlregistration.h>
#include <memory>

struct mpv_handle;
struct mpv_render_context;

// Held by the item and its renderer. A closed page drops the item first, a closed window the renderer.
struct MpvCore {
    Q_DISABLE_COPY_MOVE(MpvCore)
    MpvCore();
    ~MpvCore();
    mpv_handle *mpv = nullptr;
    mpv_render_context *gl = nullptr;
};

class MpvItem : public QQuickFramebufferObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(double position READ position NOTIFY positionChanged)
    Q_PROPERTY(double duration READ duration NOTIFY durationChanged)
    Q_PROPERTY(bool paused READ paused WRITE setPaused NOTIFY pausedChanged)
    Q_PROPERTY(bool buffering READ buffering NOTIFY bufferingChanged)
    Q_PROPERTY(bool seeking READ seeking NOTIFY seekingChanged)
    Q_PROPERTY(bool eof READ eof NOTIFY eofChanged)
    Q_PROPERTY(QVariantList tracks READ tracks NOTIFY tracksChanged)
    Q_PROPERTY(QVariantList fileTracks MEMBER m_fileTracks WRITE setFileTracks NOTIFY tracksChanged)
    Q_PROPERTY(int fileIndex MEMBER m_fileIndex WRITE setFileIndex NOTIFY tracksChanged)
    Q_PROPERTY(QVariantList chapters READ chapters NOTIFY chaptersChanged)
    Q_PROPERTY(int chapter READ chapter NOTIFY chapterChanged)
    Q_PROPERTY(QString sid READ sid NOTIFY sidChanged)
    Q_PROPERTY(QString aid READ aid NOTIFY aidChanged)
    Q_PROPERTY(double subDelay READ subDelay NOTIFY subDelayChanged)
    Q_PROPERTY(double speed READ speed NOTIFY speedChanged)

public:
    explicit MpvItem(QQuickItem *parent = nullptr);
    ~MpvItem() override;

    Renderer *createRenderer() const override;

    double position() const { return m_position; }
    double duration() const { return m_duration; }
    bool paused() const { return m_paused; }
    void setPaused(bool p);
    bool buffering() const { return m_buffering; }
    bool seeking() const { return m_seeking; }
    bool eof() const { return m_eof; }
    QVariantList tracks() const;
    void setFileTracks(const QVariantList &tracks);
    void setFileIndex(int index);
    QVariantList chapters() const { return m_chapters; }
    int chapter() const { return m_chapter; }
    QString sid() const { return m_sid; }
    QString aid() const { return m_aid; }
    double subDelay() const { return m_subDelay; }
    double speed() const { return m_speed; }

    Q_INVOKABLE void loadFile(const QString &path, double start);
    Q_INVOKABLE void command(const QVariantList &args);
    Q_INVOKABLE void setProp(const QString &name, const QVariant &value);
    Q_INVOKABLE void seek(double seconds, bool absolute = false);
    Q_INVOKABLE void togglePause() { setPaused(!m_paused); }
    Q_INVOKABLE void stop();

    Q_INVOKABLE static QString languageName(const QString &code);
    Q_INVOKABLE static QString trackName(const QString &lang, const QString &title);

    std::shared_ptr<MpvCore> core() const { return m_core; }
    // On the render thread.
    void renderContextMade(bool ok);

signals:
    void positionChanged();
    void durationChanged();
    void pausedChanged();
    void bufferingChanged();
    void seekingChanged();
    void eofChanged();
    void tracksChanged();
    void chaptersChanged();
    void chapterChanged();
    void sidChanged();
    void aidChanged();
    void subDelayChanged();
    void speedChanged();
    void fileLoaded();
    void endFile(const QString &reason);

private slots:
    void onMpvEvents();
    void doUpdate();
    void onRenderReady();
    void onRenderFailed();

private:
    static void onWakeup(void *ctx);
    void handlePropertyChange(const char *name, int format, void *data);

    std::shared_ptr<MpvCore> m_core = std::make_shared<MpvCore>();
    mpv_handle *m_mpv = m_core->mpv;
    bool m_renderReady = false;
    // loadFile() before the render context exists would fail to open the VO.
    QString m_pendingPath;
    double m_pendingStart = 0;
    int m_load = 0;
    DiscInfo::SideKinds m_sideKinds;

    double m_position = 0;
    // time-pos comes with every frame; a few times a second is enough.
    double m_emittedPosition = -1;
    QElapsedTimer m_positionClock;
    double m_duration = 0;
    bool m_paused = false;
    bool m_buffering = false;
    bool m_seeking = false;
    bool m_eof = false;
    bool m_loaded = false;
    QVariantList m_tracks;
    QVariantList m_fileTracks;
    int m_fileIndex = 0;
    QVariantList m_chapters;
    int m_chapter = -1;
    QString m_sid;
    QString m_aid;
    double m_subDelay = 0;
    double m_speed = 1;
};

class MpvRenderer : public QQuickFramebufferObject::Renderer {
    Q_DISABLE_COPY_MOVE(MpvRenderer)
public:
    explicit MpvRenderer(MpvItem *item);
    ~MpvRenderer() override;
    QOpenGLFramebufferObject *createFramebufferObject(const QSize &size) override;
    void render() override;

private:
    MpvItem *m_item;
    std::shared_ptr<MpvCore> m_core;
};
