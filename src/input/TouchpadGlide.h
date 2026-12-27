#pragma once

#include <QList>
#include <QObject>
#include <QPointF>
#include <QPointer>
#include <array>

class QQuickItem;
class QWheelEvent;
class QWindow;

class GlideSpeed {
public:
    void add(const QPointF &delta, qint64 ms);
    QPointF at(qint64 ms) const;
    void reset() { m_count = 0; }

private:
    struct Move {
        QPointF delta;
        qint64 ms = 0;
    };
    std::array<Move, 32> m_moves;
    int m_next = 0;
    int m_count = 0;
};

// Qt Quick stops a view dead when the fingers lift, and Linux sends no glide of its own.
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
    bool m_systemGlides = false;
    bool m_scrolling = false;
    QList<QPointer<QQuickItem>> m_gliding;
};
