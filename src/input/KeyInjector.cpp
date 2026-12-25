#include "KeyInjector.h"

#include <QGuiApplication>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QTouchEvent>
#include <QWindow>
#include <utility>

namespace {
constexpr int kRepeatDelayMs = 380;
constexpr int kRepeatIntervalMs = 90;
constexpr qint64 kDuplicateWindowMs = 150;
constexpr qint64 kStaleDownMs = 1000;
} // namespace

KeyInjector::KeyInjector(QObject *parent)
    : QObject(parent)
{
    m_clock.start();
    qApp->installEventFilter(this);
}

bool KeyInjector::eventFilter(QObject *obj, QEvent *event)
{
    if (obj->isWindowType() && pointerEvent(event))
        return QObject::eventFilter(obj, event);
    if (event->type() != QEvent::KeyPress && event->type() != QEvent::KeyRelease)
        return QObject::eventFilter(obj, event);
    auto *ke = static_cast<QKeyEvent *>(event);
    if (m_asleep && event->type() == QEvent::KeyPress && obj->isWindowType()) {
        // A key that was already down when it came up doesn't end it. The press is spent, with its repeats and with the
        // same press read again through Steam's keyboard.
        if (!ke->isAutoRepeat()) {
            m_swallow.insert(ke->key(), m_clock.elapsed());
            setAsleep(false);
        }
        return true;
    }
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
    if (event->type() == QEvent::KeyRelease) {
        if (!ke->isAutoRepeat()) {
            m_realDown.remove(key);
            m_swallow.remove(key); // (the release itself goes on)
        }
        return !ke->isAutoRepeat() ? m_droppedReal.remove(key) : m_droppedReal.contains(key);
    }
    const qint64 now = m_clock.elapsed();
    if (swallowed(key))
        return true;
    if (ke->isAutoRepeat())
        return m_droppedReal.contains(key);
    // A press of a key that is still down is a repeat, even where the platform does not say so (Steam's keyboard):
    // pass it on flagged, so a held Space or Enter acts once. (A release is always seen within a second or so; a longer
    // gap means one was lost.)
    if (m_realDown.contains(key) && now - m_realDown.value(key) < kStaleDownMs) {
        m_realDown.insert(key, now);
        if (m_droppedReal.contains(key))
            return true; // (the gamepad's own repeat timer is the one that counts)
        QCoreApplication::postEvent(obj, new QKeyEvent(QEvent::KeyPress, key, ke->modifiers(), ke->text(), true, ke->count()));
        return true;
    }
    m_realDown.insert(key, now);
    if (now - m_lastInjected.value(key, -kDuplicateWindowMs - 1) <= kDuplicateWindowMs) {
        m_droppedReal.insert(key);
        return true;
    }
    m_lastReal.insert(key, now);
    setInputMode("keyboard");
    return false;
}

void KeyInjector::setAsleep(bool asleep)
{
    if (asleep == m_asleep)
        return;
    m_asleep = asleep;
    emit asleepChanged();
}

// True when the event was a pointer event (it is never swallowed: the items still get it).
void KeyInjector::hideCursor(bool hide)
{
    if (hide == m_cursorHidden)
        return;
    m_cursorHidden = hide;
    if (hide)
        QGuiApplication::setOverrideCursor(Qt::BlankCursor);
    else
        QGuiApplication::restoreOverrideCursor();
}

bool KeyInjector::pointerEvent(QEvent *event)
{
    switch (event->type()) {
    case QEvent::MouseMove: {
        const QPointF p = static_cast<QMouseEvent *>(event)->scenePosition();
        // Qt also sends moves when content slides under a resting cursor: only real movement counts.
        if (qAbs(p.x() - m_lastPointer.x()) + qAbs(p.y() - m_lastPointer.y()) < 3)
            return true;
        m_lastPointer = p;
        setAsleep(false);
        setMouseActive(true);
        emit pointerMoved(p);
        return true;
    }
    case QEvent::MouseButtonPress: {
        const QPointF p = static_cast<QMouseEvent *>(event)->scenePosition();
        m_wakingClick = m_asleep;
        setAsleep(false);
        setMouseActive(true);
        emit pointerPressed(p);
        return true;
    }
    case QEvent::MouseButtonRelease: {
        const Qt::MouseButton b = static_cast<QMouseEvent *>(event)->button();
        if (!std::exchange(m_wakingClick, false) && (b == Qt::RightButton || b == Qt::BackButton))
            tap(Qt::Key_Escape);
        return true;
    }
    case QEvent::TouchBegin: {
        const auto *t = static_cast<QTouchEvent *>(event);
        setAsleep(false);
        setMouseActive(true);
        emit pointerPressed(t->points().isEmpty() ? QPointF() : t->points().first().scenePosition());
        return true;
    }
    default: return false;
    }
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

// True for a press of a spent key; each one keeps it spent a little longer (a lost release must not leave it spent).
bool KeyInjector::swallowed(int key)
{
    auto it = m_swallow.find(key);
    if (it == m_swallow.end())
        return false;
    const qint64 now = m_clock.elapsed();
    if (now - it.value() >= kStaleDownMs) {
        m_swallow.remove(key);
        return false;
    }
    it.value() = now;
    return true;
}

void KeyInjector::consumeHeld()
{
    const qint64 now = m_clock.elapsed();
    for (int key : {int(Qt::Key_Space), int(Qt::Key_Return), int(Qt::Key_Enter)})
        if ((m_realDown.contains(key) && now - m_realDown.value(key) < kStaleDownMs) || m_repeat.contains(key))
            m_swallow.insert(key, now);
}

void KeyInjector::send(int key, bool press, bool autorepeat)
{
    if (press && swallowed(key))
        return;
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
    auto holders = m_holders.find(key);
    if (holders == m_holders.end() || !holders->remove(holder))
        return;
    if (!holders->isEmpty())
        return; // someone else still holds it
    m_holders.remove(key);
    m_swallow.remove(key);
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

void KeyInjector::spaceAsEnter(bool press, bool autoRepeat)
{
    if (!press && !m_spaceAsEnter)
        return;
    // A held key's repeats come as release and press pairs: only the real release ends it.
    if (press || !autoRepeat)
        m_spaceAsEnter = press;
    send(Qt::Key_Return, press, autoRepeat);
}

void KeyInjector::tap(int key)
{
    send(key, true, false);
    send(key, false, false);
}
