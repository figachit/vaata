#pragma once

#include <QObject>

// Keeps the screen awake while video plays (org.freedesktop.ScreenSaver).
class ScreenInhibitor : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
public:
    using QObject::QObject;
    ~ScreenInhibitor() override { setActive(false); }

    bool active() const { return m_cookie != 0; }
    void setActive(bool on);

signals:
    void activeChanged();

private:
    uint m_cookie = 0;
};
