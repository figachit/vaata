#include "ScriptRunner.h"

#include "FrameMeter.h"
#include "LayoutAudit.h"
#include "input/KeyInjector.h"

#include <QCoreApplication>
#include <QKeyEvent>
#include <QKeySequence>
#include <QMouseEvent>
#include <QQmlApplicationEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTimer>

namespace {
constexpr QLatin1String kHolder("script");
}

ScriptRunner::ScriptRunner(const QStringList &steps, KeyInjector *keys, QQmlApplicationEngine *engine)
    : QObject(engine)
    , m_steps(steps)
    , m_meter(new FrameMeter(this))
    , m_keys(keys)
    , m_engine(engine)
{
    auto typed = [](const QString &arg) {
        // A single character is typed as text ("real h").
        return arg.size() == 1 ? arg : arg == QLatin1String("Space") ? QStringLiteral(" ") : QString();
    };
    m_commands = {
        {"wait", [this](const QString &arg) { m_delay = arg.toInt(); }},
        {"key", [this](const QString &arg) { m_keys->tap(keyFor(arg)); }},
        {"pad",
         [this](const QString &arg) {
             const int key = keyFor(arg);
             m_keys->press(key, false, QStringLiteral("gamepad"), kHolder);
             m_keys->release(key, kHolder);
         }},
        {"real", [this, typed](const QString &arg) { postReal(keyFor(arg), typed(arg)); }},
        {"dup",
         [this, typed](const QString &arg) {
             const int key = keyFor(arg);
             m_keys->press(key, false, QStringLiteral("gamepad"), kHolder);
             postReal(key, typed(arg));
             QTimer::singleShot(30, m_keys, [keys = m_keys, key]() { keys->release(key, kHolder); });
         }},
        {"dupr",
         [this, typed](const QString &arg) {
             const int key = keyFor(arg);
             postReal(key, typed(arg));
             m_keys->press(key, false, QStringLiteral("gamepad"), kHolder);
             QTimer::singleShot(30, m_keys, [keys = m_keys, key]() { keys->release(key, kHolder); });
         }},
        {"hold",
         [this](const QString &arg) {
             const int key = keyFor(arg.section(' ', 0, 0));
             m_keys->press(key, true, QStringLiteral("gamepad"), kHolder);
             QTimer::singleShot(arg.section(' ', 1, 1).toInt(), m_keys, [keys = m_keys, key]() { keys->release(key, kHolder); });
         }},
        {"click", [this](const QString &arg) { mouse(QStringLiteral("click"), arg); }},
        {"rclick", [this](const QString &arg) { mouse(QStringLiteral("rclick"), arg); }},
        {"move", [this](const QString &arg) { mouse(QStringLiteral("move"), arg); }},
        {"activate",
         [this](const QString &) {
             if (QQuickWindow *w = window())
                 w->requestActivate();
         }},
        {"focus",
         [this](const QString &) {
             if (QQuickWindow *w = window()) {
                 QStringList chain;
                 for (QQuickItem *i = w->activeFocusItem(); i; i = i->parentItem())
                     chain << QString::fromLatin1(i->metaObject()->className());
                 qInfo().noquote() << "focus:" << chain.join(" < ");
             }
         }},
        {"resize",
         [this](const QString &arg) {
             if (QQuickWindow *w = window())
                 w->resize(arg.section(' ', 0, 0).toInt(), arg.section(' ', 1, 1).toInt());
         }},
        {"shot",
         [this](const QString &arg) {
             if (QQuickWindow *w = window())
                 w->grabWindow().save(arg);
         }},
        {"measure",
         [this](const QString &) {
             if (QQuickWindow *w = window())
                 m_meter->start(w);
         }},
        {"measured", [this](const QString &arg) { qInfo().noquote() << "bench" << m_meter->stop(arg); }},
        {"loop",
         [this](const QString &) {
             m_loopStart = m_index;
             m_rounds = 0;
         }},
        {"repeat",
         [this](const QString &arg) {
             if (++m_rounds < arg.toInt())
                 m_index = m_loopStart;
         }},
        {"audit",
         [this](const QString &arg) {
             if (QQuickWindow *w = window()) {
                 const QStringList found = LayoutAudit::run(w->contentItem());
                 for (const QString &line : found)
                     qWarning().noquote() << "audit" << arg + ':' << line;
                 qInfo().noquote() << "audit" << arg + ':' << found.size() << "found";
             }
         }},
    };
}

void ScriptRunner::start()
{
    next();
}

int ScriptRunner::keyFor(const QString &name)
{
    if (name.size() == 1)
        return int(name.toUpper().at(0).unicode());
    static const QHash<QString, QString> aliases{{"PageUp", "PgUp"}, {"PageDown", "PgDown"}};
    const QKeySequence seq = QKeySequence::fromString(aliases.value(name, name), QKeySequence::PortableText);
    return seq.isEmpty() ? int(Qt::Key_unknown) : int(seq[0].key());
}

QQuickWindow *ScriptRunner::window() const
{
    // Null when QML failed to load: the steps that need it do nothing.
    return qobject_cast<QQuickWindow *>(m_engine->rootObjects().value(0));
}

void ScriptRunner::postReal(int key, const QString &text)
{
    if (QQuickWindow *w = window())
        for (auto type : {QEvent::KeyPress, QEvent::KeyRelease})
            QCoreApplication::postEvent(w, new QKeyEvent(type, key, Qt::NoModifier, 9, 0, 0, text));
}

void ScriptRunner::mouse(const QString &cmd, const QString &arg)
{
    QQuickWindow *w = window();
    if (!w)
        return;
    const QPointF p(arg.section(' ', 0, 0).toDouble(), arg.section(' ', 1, 1).toDouble());
    const QPointF global = w->mapToGlobal(p);
    if (cmd == QLatin1String("move")) {
        QCoreApplication::postEvent(w, new QMouseEvent(QEvent::MouseMove, p, global, Qt::NoButton, Qt::NoButton, Qt::NoModifier));
        return;
    }
    const Qt::MouseButton b = cmd == QLatin1String("rclick") ? Qt::RightButton : Qt::LeftButton;
    QCoreApplication::postEvent(w, new QMouseEvent(QEvent::MouseButtonPress, p, global, b, b, Qt::NoModifier));
    QCoreApplication::postEvent(w, new QMouseEvent(QEvent::MouseButtonRelease, p, global, b, Qt::NoButton, Qt::NoModifier));
}

void ScriptRunner::next()
{
    if (m_index >= m_steps.size())
        return;
    const QString step = m_steps.at(m_index++).trimmed();
    const QString cmd = step.section(' ', 0, 0);
    if (cmd == QLatin1String("quit")) {
        QCoreApplication::quit();
        return;
    }
    m_delay = 250;
    if (const auto it = m_commands.constFind(cmd); it != m_commands.constEnd())
        (*it)(step.section(' ', 1));
    else if (!cmd.isEmpty())
        qWarning().noquote() << "script: unknown step" << step;
    QTimer::singleShot(m_delay, this, &ScriptRunner::next);
}
