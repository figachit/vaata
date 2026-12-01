#include "TouchpadGlide.h"

#include <QGuiApplication>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTimer>
#include <QWheelEvent>

namespace {
constexpr qint64 kWindowMs = 100;
constexpr qint64 kRestMs = 80;
constexpr qreal kMinSpeed = 200; // pixels per second
constexpr qreal kMaxSpeed = 8000;

qreal glideAxis(qreal speed)
{
    return qAbs(speed) < kMinSpeed ? 0 : qBound(-kMaxSpeed, speed, kMaxSpeed);
}

// The views under `at` (window coordinates) that this scroll is moving: the ones to flick on.
void movingViews(QQuickItem *item, const QPointF &at, QList<QPointer<QQuickItem>> &found)
{
    if (!item->isVisible())
        return;
    if (item->inherits("QQuickFlickable") && item->property("moving").toBool() && item->contains(item->mapFromScene(at)))
        found.append(item);
    const auto children = item->childItems();
    for (QQuickItem *child : children)
        movingViews(child, at, found);
}
} // namespace

void GlideSpeed::add(const QPointF &delta, qint64 ms)
{
    m_moves[m_next] = {delta, ms};
    m_next = (m_next + 1) % int(m_moves.size());
    m_count = qMin(m_count + 1, int(m_moves.size()));
}

QPointF GlideSpeed::at(qint64 ms) const
{
    const int size = int(m_moves.size());
    QPointF sum;
    qint64 first = 0;
    qint64 last = 0;
    // Newest first. The oldest move in the window only marks where the time starts.
    for (int i = 1; i <= m_count; ++i) {
        const Move &move = m_moves[(m_next - i + size) % size];
        if (ms - move.ms > kWindowMs)
            break;
        if (i == 1) {
            if (ms - move.ms > kRestMs)
                return {};
            last = move.ms;
        } else {
            sum += m_moves[(m_next - i + 1 + size) % size].delta;
        }
        first = move.ms;
    }
    if (last <= first)
        return {};
    const QPointF speed = sum * 1000.0 / qreal(last - first);
    return {glideAxis(speed.x()), glideAxis(speed.y())};
}

TouchpadGlide::TouchpadGlide(QObject *parent)
    : QObject(parent)
{
    qApp->installEventFilter(this);
}

bool TouchpadGlide::eventFilter(QObject *obj, QEvent *event)
{
    // A click needs nothing here: a gliding view takes it itself, stops, and keeps it from what is under the pointer.
    if (obj->isWindowType() && event->type() == QEvent::Wheel
        && wheel(static_cast<QWindow *>(obj), static_cast<QWheelEvent *>(event)))
        return true;
    return QObject::eventFilter(obj, event);
}

// True when the event must not reach the views.
bool TouchpadGlide::wheel(QWindow *window, const QWheelEvent *event)
{
    const auto now = qint64(event->timestamp());
    switch (event->phase()) {
    case Qt::ScrollBegin:
        stop();
        m_speed.reset();
        m_systemGlides = false;
        m_scrolling = true;
        break;
    case Qt::ScrollUpdate:
        m_scrolling = true;
        if (!event->pixelDelta().isNull())
            m_speed.add(event->pixelDelta(), now);
        break;
    case Qt::ScrollMomentum: m_systemGlides = true; break;
    case Qt::ScrollEnd: {
        // The end may be sent twice. A second one after the glide has started would stop it.
        if (!m_scrolling)
            return !m_gliding.isEmpty();
        m_scrolling = false;
        const QPointF speed = m_speed.at(now);
        m_speed.reset();
        auto *quick = qobject_cast<QQuickWindow *>(window);
        if (m_systemGlides || speed.isNull() || !quick)
            break;
        QList<QPointer<QQuickItem>> views;
        movingViews(quick->contentItem(), event->position(), views);
        // After the views have taken the end of the scroll themselves.
        QTimer::singleShot(0, this, [this, views, speed]() {
            for (const auto &view : views) {
                if (view && QMetaObject::invokeMethod(view, "flick", Q_ARG(qreal, speed.x()), Q_ARG(qreal, speed.y())))
                    m_gliding.append(view);
            }
        });
        break;
    }
    case Qt::NoScrollPhase: break; // a mouse wheel
    }
    return false;
}

void TouchpadGlide::stop()
{
    for (const auto &view : std::as_const(m_gliding)) {
        if (view)
            QMetaObject::invokeMethod(view, "cancelFlick");
    }
    m_gliding.clear();
}
