#pragma once

#include <QList>
#include <QObject>
#include <QPointF>
#include <QPointer>
#include <array>

class QQuickItem;
class QWheelEvent;
class QWindow;

// The speed of a scroll's last moments, from its moves and their times.
class GlideSpeed {
public:
    void add(const QPointF &delta, qint64 ms);
    // Pixels per second over the last 100 ms. Zero on an axis that was too slow to glide, and for both when the last
    // move is older than 80 ms (the fingers rested before lifting).
    QPointF at(qint64 ms) const;
    void reset() { m_count = 0; }

private:
    struct Move {
        QPointF delta;
        qint64 ms = 0;
    };
    std::array<Move, 32> m_moves; // a ring: more than 100 ms of any touchpad
    int m_next = 0;
    int m_count = 0;
};

// Inertia for touchpad scrolling. Qt Quick drags a view along with the fingers and stops it dead when they lift (only a
// mouse wheel gets a glide), and Linux sends no glide of its own: when a scroll ends with speed, this flicks the views
// it was moving. Reads the window's events; the only one it keeps back is a repeated end of a scroll during a glide.
class TouchpadGlide : public QObject {
    Q_OBJECT
public:
    explicit TouchpadGlide(QObject *parent = nullptr);

protected:
    bool eventFilter(QObject *obj, QEvent *event) override;

private:
    bool wheel(QWindow *window, const QWheelEvent *event);
    void stop();

    GlideSpeed m_speed;
    bool m_systemGlides = false; // this gesture came with its own momentum
    bool m_scrolling = false; // a gesture has started and not ended
    QList<QPointer<QQuickItem>> m_gliding;
};
