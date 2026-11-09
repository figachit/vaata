#include "KeyInjector.h"

#include <QGuiApplication>
#include <QKeyEvent>
#include <QWindow>

namespace {
constexpr int kRepeatDelayMs = 380;
constexpr int kRepeatIntervalMs = 90;
constexpr qint64 kDuplicateWindowMs = 150;
} // namespace

KeyInjector::KeyInjector(QObject *parent)
    : QObject(parent)
{
    m_clock.start();
    qApp->installEventFilter(this);
}

bool KeyInjector::eventFilter(QObject *obj, QEvent *event)
{
    if (event->type() != QEvent::KeyPress && event->type() != QEvent::KeyRelease)
        return QObject::eventFilter(obj, event);
    auto *ke = static_cast<QKeyEvent *>(event);
    if (event->type() == QEvent::KeyPress && !ke->isAutoRepeat() && obj->isWindowType())
        emit keyPressed(ke->key());
    // Our synthetic events carry no native scan code; real keyboards do.
    if (ke->nativeScanCode() == 0)
        return QObject::eventFilter(obj, event);
    // Decide once, when the event reaches the window; a swallowed event never
    // gets forwarded to the items.
    if (!obj->isWindowType())
        return QObject::eventFilter(obj, event);

    const int key = ke->key();
    if (event->type() == QEvent::KeyRelease)
        return !ke->isAutoRepeat() ? m_droppedReal.remove(key) : m_droppedReal.contains(key);
    const qint64 now = m_clock.elapsed();
    if (ke->isAutoRepeat())
        return m_droppedReal.contains(key);
    if (now - m_lastInjected.value(key, -kDuplicateWindowMs - 1) <= kDuplicateWindowMs) {
        m_droppedReal.insert(key);
        return true;
    }
    m_lastReal.insert(key, now);
    setInputMode("keyboard");
    return false;
}

void KeyInjector::setMouseActive(bool active)
{
    if (m_mouseActive != active) {
        m_mouseActive = active;
        emit mouseActiveChanged();
    }
}

void KeyInjector::setInputMode(const QString &mode)
{
    setMouseActive(false);
    if (m_inputMode != mode) {
        m_inputMode = mode;
        emit inputModeChanged();
    }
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
    QCoreApplication::postEvent(
        w, new QKeyEvent(press ? QEvent::KeyPress : QEvent::KeyRelease, key, Qt::NoModifier, text, autorepeat));
}

bool KeyInjector::isRepeatable(int key)
{
    switch (key) {
    case Qt::Key_Up:
    case Qt::Key_Down:
    case Qt::Key_Left:
    case Qt::Key_Right:
    case Qt::Key_PageUp:
    case Qt::Key_PageDown:
    case Qt::Key_AudioRewind:
    case Qt::Key_AudioForward: return true;
    default: return false;
    }
}

void KeyInjector::press(int key, bool repeatable, const QString &mode, const QString &holder)
{
    m_holders[key].insert(holder);
    if (m_repeat.contains(key))
        return; // already down: one more holder
    const qint64 now = m_clock.elapsed();
    if (now - m_lastReal.value(key, -kDuplicateWindowMs - 1) <= kDuplicateWindowMs) {
        // The keyboard path already delivered this press (Steam desktop layout).
        // Track it as held without sending, so the release is swallowed too.
        m_repeat.insert(key, nullptr);
        m_silent.insert(key);
        return;
    }
    m_lastInjected.insert(key, now);
    setInputMode(mode);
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

void KeyInjector::release(int key, const QString &holder)
{
    const auto holders = m_holders.find(key);
    if (holders == m_holders.end() || !holders->remove(holder))
        return;
    if (!holders->isEmpty())
        return; // someone else still holds it
    m_holders.erase(holders);
    if (!m_repeat.contains(key))
        return;
    if (QTimer *t = m_repeat.take(key)) {
        t->stop(); // no repeat after the release
        t->deleteLater();
    }
    if (m_silent.remove(key))
        return;
    send(key, false, false);
}

void KeyInjector::releaseAll(const QString &holder)
{
    const auto keys = m_holders.keys();
    for (int k : keys)
        release(k, holder);
}

void KeyInjector::tap(int key)
{
    send(key, true, false);
    send(key, false, false);
}
