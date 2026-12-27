#include "FocusFollow.h"

#include <QGuiApplication>
#include <QKeyEvent>
#include <QQuickItem>
#include <QQuickWindow>

namespace {
constexpr int kRecheckMs = 40;

QQuickItem *focusedView(const QQuickWindow *window)
{
    for (QQuickItem *i = window->activeFocusItem(); i; i = i->parentItem())
        if (i->inherits("QQuickItemView"))
            return i->property("highlightFollowsCurrentItem").toBool() ? i : nullptr;
    return nullptr;
}

QQuickItem *itemOf(const QQuickItem *view, const char *name)
{
    return qvariant_cast<QQuickItem *>(view->property(name));
}

bool isArrow(int key)
{
    return key == Qt::Key_Up || key == Qt::Key_Down || key == Qt::Key_Left || key == Qt::Key_Right;
}
} // namespace

FocusFollow::FocusFollow(QObject *parent)
    : QObject(parent)
{
    m_check.setSingleShot(true);
    connect(&m_check, &QTimer::timeout, this, &FocusFollow::check);
    m_scroll.setEasingCurve(QEasingCurve::OutCubic);
    qApp->installEventFilter(this);
}

bool FocusFollow::eventFilter(QObject *obj, QEvent *event)
{
    if (!obj->isWindowType())
        return QObject::eventFilter(obj, event);
    switch (event->type()) {
    case QEvent::KeyPress:
        if (auto *window = qobject_cast<QQuickWindow *>(obj); window && isArrow(static_cast<QKeyEvent *>(event)->key()))
            arrow(window);
        break;
    case QEvent::Wheel:
    case QEvent::MouseButtonPress:
    case QEvent::TouchBegin:
        // The hand wins over the keys.
        m_check.stop();
        m_scroll.stop();
        break;
    default: break;
    }
    return QObject::eventFilter(obj, event);
}

void FocusFollow::arrow(QQuickWindow *window)
{
    QQuickItem *view = focusedView(window);
    const int index = view ? view->property("currentIndex").toInt() : -1;
    if (view && view->property("flicking").toBool())
        QMetaObject::invokeMethod(view, "cancelFlick");
    // Once the list has had the key.
    QTimer::singleShot(0, this, [this, window = QPointer(window), was = QPointer(view), index]() {
        m_view = window ? focusedView(window) : nullptr;
        if (!m_view)
            return;
        if (m_view == was && m_view->property("currentIndex").toInt() == index) {
            bringIntoView(m_view);
            return;
        }
        m_scroll.stop();
        m_check.start(kRecheckMs);
    });
}

void FocusFollow::check()
{
    if (!m_view)
        return;
    const QQuickItem *item = itemOf(m_view, "currentItem");
    const QQuickItem *highlight = itemOf(m_view, "highlightItem");
    // Qt's own travel is still on its way.
    if (item && highlight && (highlight->position() - item->position()).manhattanLength() > 1) {
        m_check.start(kRecheckMs);
        return;
    }
    bringIntoView(m_view);
}

void FocusFollow::bringIntoView(QQuickItem *view)
{
    const QQuickItem *item = itemOf(view, "currentItem");
    if (!item)
        return;
    const auto number = [view](const char *name) { return view->property(name).toReal(); };
    const bool across = view->inherits("QQuickListView") && view->property("orientation").toInt() == Qt::Horizontal;
    const qreal size = across ? view->width() : view->height();
    const qreal start = across ? item->x() : item->y();
    const qreal end = start + (across ? item->width() : item->height());
    const bool ranged = view->property("highlightRangeMode").toInt() != 0;
    const qreal from = ranged ? number("preferredHighlightBegin") : 0;
    const qreal to = ranged ? number("preferredHighlightEnd") : size;
    const qreal now = number(across ? "contentX" : "contentY");
    const qreal origin = number(across ? "originX" : "originY");
    const qreal least = origin - number(across ? "leftMargin" : "topMargin");
    const qreal most
        = origin + number(across ? "contentWidth" : "contentHeight") + number(across ? "rightMargin" : "bottomMargin") - size;
    qreal there = qMin(qMax(now, end - to), start - from);
    there = qMax(least, qMin(there, most));
    if (qAbs(there - now) < 1)
        return;
    const QByteArray name = across ? "contentX" : "contentY";
    if (m_scroll.state() == QAbstractAnimation::Running && m_scroll.targetObject() == view
        && qAbs(m_scroll.endValue().toReal() - there) < 1)
        return;
    m_scroll.stop();
    m_scroll.setTargetObject(view);
    m_scroll.setPropertyName(name);
    m_scroll.setDuration(qMax(0, view->property("highlightMoveDuration").toInt()));
    m_scroll.setStartValue(now);
    m_scroll.setEndValue(there);
    m_scroll.start();
}
