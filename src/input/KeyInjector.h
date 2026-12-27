#pragma once

#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QPointF>
#include <QSet>
#include <QTimer>

// In Desktop Mode Steam also sends keyboard keys for a gamepad press; the second of the two is dropped.
class KeyInjector : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString inputMode READ inputMode NOTIFY inputModeChanged)
    Q_PROPERTY(bool mouseActive READ mouseActive NOTIFY mouseActiveChanged)
    Q_PROPERTY(bool asleep READ asleep WRITE setAsleep NOTIFY asleepChanged)
public:
    explicit KeyInjector(QObject *parent = nullptr);

    void press(int key, bool repeatable, const QString &mode, const QString &holder);
    static bool isRepeatable(int key);
    void release(int key, const QString &holder);
    void releaseAll(const QString &holder);

    Q_SIGNAL void keyPressed(int key);

    Q_INVOKABLE void tap(int key);

    Q_INVOKABLE void spaceAsEnter(bool press, bool autoRepeat);

    // After a hold: the rest of the press must not act in what opened.
    Q_INVOKABLE void consumeHeld();

    QString inputMode() const { return m_inputMode; }
    Q_SIGNAL void inputModeChanged();
    bool mouseActive() const { return m_mouseActive; }
    Q_SIGNAL void mouseActiveChanged();
    bool asleep() const { return m_asleep; }
    void setAsleep(bool asleep);
    Q_SIGNAL void asleepChanged();
    Q_INVOKABLE void noteMouse() { setMouseActive(true); }
    Q_INVOKABLE void hideCursor(bool hide);

    // Read from the window, as a popup's items take the pointer from the page's.
    Q_SIGNAL void pointerMoved(const QPointF &pos);
    Q_SIGNAL void pointerPressed(const QPointF &pos);

protected:
    bool eventFilter(QObject *obj, QEvent *event) override;

private:
    void send(int key, bool press, bool autorepeat);
    void setInputMode(const QString &mode);
    void setMouseActive(bool active);
    bool pointerEvent(QEvent *event);
    bool swallowed(int key);
    bool m_asleep = false;
    bool m_wakingClick = false;
    bool m_mouseActive = false;
    bool m_spaceAsEnter = false;
    QPointF m_lastPointer{-100, -100};
    bool m_cursorHidden = false;
    QString m_inputMode = "gamepad";
    QHash<int, QTimer *> m_repeat;
    QHash<int, QSet<QString>> m_holders;
    QElapsedTimer m_clock;
    QHash<int, qint64> m_lastInjected;
    QHash<int, qint64> m_lastReal;
    QSet<int> m_droppedReal;
    QHash<int, qint64> m_swallow;
    QHash<int, qint64> m_realDown;
    QSet<int> m_silent;
};
