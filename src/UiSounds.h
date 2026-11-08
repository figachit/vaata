#pragma once

#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QString>
#include <QTimer>

class QSoundEffect;
class AppSettings;

// Short interface sounds (the `sounds` context property). QML names a cue
// ("move", "open", "toggle-on", …); each is a WAV in share/kinazala/sounds,
// so a sound set is swapped by replacing files. A cue without a file is
// silent.
//
// One press can raise several cues (A on a toggle: "activate", then
// "toggle-on"); they are gathered for a moment and only the most telling
// one plays. Cues that follow the user's input are dropped unless a key,
// button or click came just before, so a page refreshing itself stays
// quiet. The player suppresses them unless paused.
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
