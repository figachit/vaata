#pragma once

#include <QElapsedTimer>
#include <QList>
#include <QMutex>
#include <QObject>
#include <QPointer>
#include <QQuickWindow>

// Times the frames a window shows, for the script steps `measure` and `measured` (scripts/bench.py). While it measures it
// asks for a new frame after each one, so a gap between two is a late frame and not a still screen.
class FrameMeter : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;
    void start(QQuickWindow *window);
    // Stops, and gives what it saw as one line of JSON.
    QByteArray stop(const QString &label);

    // The JSON's numbers from the gaps between frames (ms) at a refresh interval: a frame is missed when it took more than
    // one and a half.
    static QJsonObject summary(QList<double> gaps, double interval);

private:
    void frameShown(); // on the render thread

    QPointer<QQuickWindow> m_window;
    QMutex m_mutex;
    QElapsedTimer m_clock;
    QList<double> m_gaps;
};
