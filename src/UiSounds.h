#pragma once

#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QString>
#include <QTimer>

class QSoundEffect;
class AppSettings;

class UiSounds : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool suppressed READ suppressed WRITE setSuppressed NOTIFY suppressedChanged)

public:
    explicit UiSounds(AppSettings *settings, QObject *parent = nullptr);

    Q_INVOKABLE void play(const QString &cue);
    Q_INVOKABLE void notify(const QString &cue);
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
