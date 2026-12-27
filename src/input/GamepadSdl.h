#pragma once

#include <QHash>
#include <QObject>
#include <QTimer>

class KeyInjector;

class GamepadSdl : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool connected READ connected NOTIFY connectedChanged)
    Q_PROPERTY(QString name READ name NOTIFY connectedChanged)
    Q_PROPERTY(QString style READ style NOTIFY connectedChanged)

public:
    GamepadSdl(KeyInjector *keys, QObject *parent = nullptr);
    ~GamepadSdl() override;

    bool connected() const { return m_count > 0; }
    QString name() const { return m_name; }
    QString style() const { return m_style; }

signals:
    void connectedChanged();

private:
    void poll();
    void setAxisKey(int axisGroup, int key);
    // Steam's virtual pad and the real one both show: every press would arrive twice.
    bool accepts(quint32 instanceId) const;

    KeyInjector *m_keys;
    QTimer m_timer;
    bool m_ok = false;
    int m_count = 0;
    QString m_name;
    QString m_style = "generic";
    QHash<int, int> m_axisKey;
    QHash<quint32, bool> m_pads;
};
