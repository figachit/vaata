#pragma once

#include <QHash>
#include <QObject>
#include <QStringList>
#include <functional>

class FrameMeter;
class KeyInjector;
class QQmlApplicationEngine;
class QQuickWindow;

// Test hook: --script "wait 1500; key Down; shot /tmp/a.png; quit".
class ScriptRunner : public QObject {
    Q_OBJECT
public:
    ScriptRunner(const QStringList &steps, KeyInjector *keys, QQmlApplicationEngine *engine);
    void start();

    static int keyFor(const QString &name);

private:
    void next();
    QQuickWindow *window() const;
    void postReal(int key, const QString &text);
    void mouse(const QString &cmd, const QString &arg);

    QStringList m_steps;
    int m_index = 0;
    int m_loopStart = 0;
    int m_rounds = 0;
    int m_delay = 250;
    FrameMeter *m_meter;
    KeyInjector *m_keys;
    QQmlApplicationEngine *m_engine;
    QHash<QString, std::function<void(const QString &)>> m_commands;
};
