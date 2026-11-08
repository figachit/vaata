#pragma once

#include <QObject>

// Keeps the screen awake while video plays (org.freedesktop.ScreenSaver).
// Calls are asynchronous: a missing or slow screen saver service (as under
// gamescope) must not stall the UI on every pause.
class ScreenInhibitor : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
public:
    using QObject::QObject;
    ~ScreenInhibitor() override;

    // What was asked for; the D-Bus calls follow it.
    bool active() const { return m_wanted; }
    void setActive(bool on);

signals:
    void activeChanged();

private:
    void sync();

    bool m_wanted = false;
    bool m_held = false; // an inhibit cookie is held (0 is a valid cookie)
    bool m_pending = false; // an Inhibit call is waiting for its reply
    uint m_cookie = 0;
};
