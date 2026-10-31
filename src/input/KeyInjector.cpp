#include "KeyInjector.h"

#include <QGuiApplication>
#include <QKeyEvent>
#include <QWindow>

namespace {
constexpr int kRepeatDelayMs = 380;
constexpr int kRepeatIntervalMs = 90;
}

KeyInjector::KeyInjector(QObject *parent)
    : QObject(parent)
{
}

void KeyInjector::send(int key, bool press, bool autorepeat)
{
    QWindow *w = QGuiApplication::focusWindow();
    if (!w) {
        const auto windows = QGuiApplication::topLevelWindows();
        if (windows.isEmpty())
            return;
        w = windows.first();
    }
    QString text;
    if (key == Qt::Key_Return)
        text = "\r";
    else if (key == Qt::Key_Space)
        text = " ";
    QCoreApplication::postEvent(w, new QKeyEvent(press ? QEvent::KeyPress : QEvent::KeyRelease, key,
                                                 Qt::NoModifier, text, autorepeat));
}

void KeyInjector::press(int key, bool repeatable)
{
    if (m_repeat.contains(key))
        return;
    send(key, true, false);
    if (!repeatable) {
        m_repeat.insert(key, nullptr);
        return;
    }
    auto *t = new QTimer(this);
    t->setInterval(kRepeatDelayMs);
    connect(t, &QTimer::timeout, this, [this, t, key]() {
        t->setInterval(kRepeatIntervalMs);
        send(key, true, true);
    });
    t->start();
    m_repeat.insert(key, t);
}

void KeyInjector::release(int key)
{
    if (!m_repeat.contains(key))
        return;
    if (QTimer *t = m_repeat.take(key))
        t->deleteLater();
    send(key, false, false);
}

void KeyInjector::releaseAll()
{
    const auto keys = m_repeat.keys();
    for (int k : keys)
        release(k);
}

void KeyInjector::tap(int key)
{
    send(key, true, false);
    send(key, false, false);
}
