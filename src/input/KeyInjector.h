#pragma once

#include <QHash>
#include <QObject>
#include <QTimer>

// Every input source (gamepad, CEC remote) is translated into ordinary Qt key
// events, so the QML UI only ever handles keys. Navigation keys get their own
// auto-repeat while held.
class KeyInjector : public QObject {
    Q_OBJECT
public:
    explicit KeyInjector(QObject *parent = nullptr);

    void press(int key, bool repeatable);
    void release(int key);
    void releaseAll();

    // Emitted for any injected press so the UI can show source-specific hints.
    Q_SIGNAL void activity(const QString &source);

    void tap(int key);

private:
    void send(int key, bool press, bool autorepeat);
    QHash<int, QTimer *> m_repeat;
};
