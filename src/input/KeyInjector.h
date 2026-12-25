#pragma once

#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QPointF>
#include <QSet>
#include <QTimer>

// Input sources (gamepad, CEC remote) become ordinary Qt key events, so the UI only handles keys. Navigation keys auto-repeat while held.
//
// Duplicates are filtered: in Desktop Mode Steam sends keyboard keys for the same press read through SDL. A key is dropped if the other source sent it moments before.
//
// Each press names its holder (a device, or a part of it: the gamepad's buttons and stick are separate). A key held by two holders is released when the last one lets go. A device going away releases only what it held.
class KeyInjector : public QObject {
    Q_OBJECT
    // "gamepad", "remote" (HDMI-CEC) or "keyboard": whichever was used last.
    // The UI picks button hints from it.
    Q_PROPERTY(QString inputMode READ inputMode NOTIFY inputModeChanged)
    // True while the mouse/touchscreen is the input in use (button glyphs
    // hide); the next key or controller press clears it.
    Q_PROPERTY(bool mouseActive READ mouseActive NOTIFY mouseActiveChanged)
    // The screensaver is up. The first input ends it and does nothing else.
    Q_PROPERTY(bool asleep READ asleep WRITE setAsleep NOTIFY asleepChanged)
public:
    explicit KeyInjector(QObject *parent = nullptr);

    // mode: the input method shown in button hints ("gamepad" or "remote").
    void press(int key, bool repeatable, const QString &mode, const QString &holder);
    // Keys that repeat while held (moving and seeking), the same for every
    // input device.
    static bool isRepeatable(int key);
    void release(int key, const QString &holder);
    // Everything the holder still holds, e.g. when its device goes away.
    void releaseAll(const QString &holder);

    // Every key press that reaches the window (keyboard, controller or
    // remote), before the items see it; not repeats.
    Q_SIGNAL void keyPressed(int key);

    Q_INVOKABLE void tap(int key);

    // For a Space no item took: sends it on as Enter, so it does what A does without every screen naming it. A release
    // goes on only when its press did.
    Q_INVOKABLE void spaceAsEnter(bool press, bool autoRepeat);

    // A hold just did its action (opened a dialog) while A, Enter or Space is still down: that press and its repeats
    // are spent, so they do not go on to act in what opened. They end with the key's release.
    Q_INVOKABLE void consumeHeld();

    QString inputMode() const { return m_inputMode; }
    Q_SIGNAL void inputModeChanged();
    bool mouseActive() const { return m_mouseActive; }
    Q_SIGNAL void mouseActiveChanged();
    bool asleep() const { return m_asleep; }
    void setAsleep(bool asleep);
    Q_SIGNAL void asleepChanged();
    Q_INVOKABLE void noteMouse() { setMouseActive(true); }
    // Hides the mouse cursor (an application-wide override) or gives it back. Safe to repeat.
    Q_INVOKABLE void hideCursor(bool hide);

    // The pointer, read from the window's own events before any item sees them, so also under a dialog (a popup's
    // items take the pointer from the page's): a real move (not content moving under a resting cursor), and a press
    // or touch, in window coordinates. Either marks the mouse in use. A right click or the mouse's Back button is B.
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
    bool m_wakingClick = false; // the mouse button that ended the screensaver is still down
    bool m_mouseActive = false;
    bool m_spaceAsEnter = false; // a Space press went on as Enter and is still held
    QPointF m_lastPointer{-100, -100};
    bool m_cursorHidden = false;
    QString m_inputMode = "gamepad";
    QHash<int, QTimer *> m_repeat; // held keys (a null timer: no repeat)
    QHash<int, QSet<QString>> m_holders; // held key -> who holds it
    QElapsedTimer m_clock;
    QHash<int, qint64> m_lastInjected; // key -> ms timestamp of our last press
    QHash<int, qint64> m_lastReal; // key -> ms timestamp of last keyboard press
    QSet<int> m_droppedReal; // keys whose real press we swallowed
    QHash<int, qint64> m_swallow; // spent keys -> ms of the last press we dropped
    QHash<int, qint64> m_realDown; // key -> ms of the last real press, until its release
    QSet<int> m_silent; // gamepad presses we didn't forward
};
