#pragma once

#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QString>
#include <QTimer>

class QSoundEffect;
class AppSettings;

// Short interface sounds (the `sounds` context property). QML names a cue ("move", "open", "toggle-on"); each is a WAV in share/kinazala/sounds. A cue without a file is silent.
//
// Cues from one press are gathered and the most telling one plays. Cues that follow input are dropped unless input came just before, so a self-refreshing page stays quiet. The player suppresses them unless paused.
class UiSounds : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool suppressed READ suppressed WRITE setSuppressed NOTIFY suppressedChanged)

public:
    explicit UiSounds(AppSettings *settings, QObject *parent = nullptr);

    // A cue answering the user's input (moves, presses, toggles, pages).
    Q_INVOKABLE void play(const QString &cue);
    // A cue for something that happened by itself (a drive left, a toast):
    // plays without recent input. A toast right after a press stays quiet.
    Q_INVOKABLE void notify(const QString &cue);
    // Any key, button or click: what play() waits for.
    Q_INVOKABLE void input();

    bool suppressed() const { return m_suppressed; }
    void setSuppressed(bool s);
    Q_SIGNAL void suppressedChanged();

private:
    void queue(const QString &cue);
    void flush();
    QSoundEffect *effect(const QString &cue);

    AppSettings *m_settings;
    QString m_dir;
    QHash<QString, QSoundEffect *> m_effects;
    QString m_pending;
    QTimer m_gather;
    QElapsedTimer m_clock;
    qint64 m_lastInput = -1000000;
    qint64 m_lastPlayed = -1000000;
    QString m_lastCue;
    bool m_suppressed = false;
};
