#pragma once

#include <QObject>
#include <QPointer>
#include <QPropertyAnimation>
#include <QTimer>

class QQuickItem;
class QQuickWindow;

// Qt scrolls a list to its focused item only when the focus changes, and loses track of it while the list still moves.
class FocusFollow : public QObject {
    Q_OBJECT
public:
    explicit FocusFollow(QObject *parent = nullptr);

protected:
    bool eventFilter(QObject *obj, QEvent *event) override;

private:
    void arrow(QQuickWindow *window);
    void check();
    void bringIntoView(QQuickItem *view);

    QPointer<QQuickItem> m_view;
    QTimer m_check;
    QPropertyAnimation m_scroll;
};
