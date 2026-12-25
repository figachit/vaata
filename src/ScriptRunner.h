#pragma once

#include <QHash>
#include <QObject>
#include <QStringList>
#include <functional>

class FrameMeter;
class KeyInjector;
class QQmlApplicationEngine;
class QQuickWindow;

// Test hook: --script "wait 1500; key Down; shot /tmp/a.png; quit". Runs the
// steps one after another, 250 ms apart unless a step says otherwise:
//   wait <ms>               pause
//   key <name>              a key press and release (as from the UI)
//   pad <name>              as a controller button (sets the gamepad hints)
//   real <name|char>        as a keyboard (non-zero scan code)
//   dup / dupr <name>       controller and keyboard at once (Steam's desktop
//                           layout); dupr sends the keyboard one first
//   hold <name> <ms>        holds a controller button, with auto-repeat
//   click / rclick <x> <y>  mouse clicks; move <x> <y> moves the pointer
//   activate, focus         raise the window; log the focus chain
//   shot <file>             screenshot
//   audit <name>            logs what LayoutAudit finds in the window, as "audit <name>: ..."
//   measure                 starts timing the frames; measured <name> logs them as "bench {json}" (FrameMeter)
//   loop ... repeat <n>     runs the steps between them n times
//   quit
// Key names are Qt's (Down, Return, Escape, F1, Menu, PgUp...), plus PageUp
// and PageDown.
class ScriptRunner : public QObject {
    Q_OBJECT
public:
    ScriptRunner(const QStringList &steps, KeyInjector *keys, QQmlApplicationEngine *engine);
    void start();

    // Qt::Key_unknown for a name Qt doesn't know.
    static int keyFor(const QString &name);

private:
    void next();
    QQuickWindow *window() const;
    void postReal(int key, const QString &text);
    void mouse(const QString &cmd, const QString &arg);

    QStringList m_steps;
    int m_index = 0;
    int m_loopStart = 0; // the step after `loop`
    int m_rounds = 0; // done since `loop`
    int m_delay = 250;
    FrameMeter *m_meter;
    KeyInjector *m_keys;
    QQmlApplicationEngine *m_engine;
    QHash<QString, std::function<void(const QString &)>> m_commands;
};
