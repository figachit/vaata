#pragma once

#include <QElapsedTimer>
#include <QList>
#include <QMutex>
#include <QObject>
#include <QPointer>
#include <QQuickWindow>

// Asks for a new frame after each one, so a gap is a late frame, not a still screen.
class FrameMeter : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;
    void start(QQuickWindow *window);
    QByteArray stop(const QString &label);

    static QJsonObject summary(QList<double> gaps, double interval);

private:
    void frameShown(); // on the render thread

    QPointer<QQuickWindow> m_window;
    QMutex m_mutex;
    QElapsedTimer m_clock;
    QList<double> m_gaps;
};
