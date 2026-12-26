#pragma once

#include <QObject>

// Async: a missing screen saver service (gamescope) must not stall the UI.
class ScreenInhibitor : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
public:
    using QObject::QObject;
    ~ScreenInhibitor() override;

    bool active() const { return m_wanted; }
    void setActive(bool on);

signals:
    void activeChanged();

private:
    void sync();

    bool m_wanted = false;
    bool m_held = false; // 0 is a valid cookie
    bool m_pending = false;
    uint m_cookie = 0;
};
