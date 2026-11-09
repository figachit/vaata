#pragma once

#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QSet>
#include <QTimer>

// Every input source (gamepad, CEC remote) is translated into ordinary Qt key
// events, so the QML UI only ever handles keys. Navigation keys get their own
// auto-repeat while held.
//
// It also filters duplicates: in Desktop Mode Steam's controller layout sends
// keyboard keys (B -> Esc, D-pad -> arrows) for the same button press we read
// through SDL. A key from one source is dropped if the other source produced
// the same key moments earlier.
//
// Each press names its holder (a device, or one part of it: the gamepad's
// buttons and its stick are separate holders). A key two holders press (the
// D-pad and the stick both on Up) is released when the last one lets go, and
// one device going away releases only what it held.
class KeyInjector : public QObject {
    Q_OBJECT
    // "gamepad", "remote" (HDMI-CEC) or "keyboard": whichever was used last.
    // The UI picks button hints from it.
    Q_PROPERTY(QString inputMode READ inputMode NOTIFY inputModeChanged)
    // True while the mouse/touchscreen is the input in use (button glyphs
    // hide); the next key or controller press clears it.
    Q_PROPERTY(bool mouseActive READ mouseActive NOTIFY mouseActiveChanged)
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

    QString inputMode() const { return m_inputMode; }
    Q_SIGNAL void inputModeChanged();
    bool mouseActive() const { return m_mouseActive; }
    Q_SIGNAL void mouseActiveChanged();
    Q_INVOKABLE void noteMouse() { setMouseActive(true); }

protected:
    bool eventFilter(QObject *obj, QEvent *event) override;

private:
    void send(int key, bool press, bool autorepeat);
    void setInputMode(const QString &mode);
    void setMouseActive(bool active);
    bool m_mouseActive = false;
    QString m_inputMode = "gamepad";
    QHash<int, QTimer *> m_repeat; // held keys (a null timer: no repeat)
    QHash<int, QSet<QString>> m_holders; // held key -> who holds it
    QElapsedTimer m_clock;
    QHash<int, qint64> m_lastInjected; // key -> ms timestamp of our last press
    QHash<int, qint64> m_lastReal; // key -> ms timestamp of last keyboard press
    QSet<int> m_droppedReal; // keys whose real press we swallowed
    QSet<int> m_silent; // gamepad presses we didn't forward
};
