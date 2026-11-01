#pragma once

#include <QHash>
#include <QObject>
#include <QTimer>

class KeyInjector;

// Reads game controllers through SDL3 (including the Steam Input virtual
// pad in Gaming Mode) and turns them into key presses:
//   A=Return  B=Escape  X=F2  Y=F1  Start=Menu  Back/View=F3
//   LB/RB=PageUp/PageDown  LT/RT=AudioRewind/AudioForward
//   D-pad and left stick=arrows
class GamepadSdl : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool connected READ connected NOTIFY connectedChanged)
    Q_PROPERTY(QString name READ name NOTIFY connectedChanged)
    // "steamdeck", "xbox", "playstation", "nintendo" or "generic" - used for
    // button glyphs.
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
    // Steam exposes a virtual pad *and* the physical controller stays visible
    // to SDL (hidraw). When the virtual one exists, use only that, otherwise
    // every press arrives twice.
    bool accepts(quint32 instanceId) const;

    KeyInjector *m_keys;
    QTimer m_timer;
    bool m_ok = false;
    int m_count = 0;
    QString m_name;
    QString m_style = "generic";
    QHash<int, int> m_axisKey; // axis group -> key currently held by that axis
    QHash<quint32, bool> m_pads; // instance id -> is Steam virtual gamepad
};
