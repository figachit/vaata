// Qt Quick Tests (tests/qml/tst_*.qml) for the QML logic that has no C++ behind it: Theme's helpers and HoldAction.
// They load copies of the real files from KINAZALA_QMLTEST_DIR (see CMakeLists.txt), with stand-ins for the
// context properties the app provides.
#include <QQmlContext>
#include <QQmlEngine>
#include <QQmlPropertyMap>
#include <QtQuickTest>

namespace {
// What HoldAction asks of `sounds`: it only has to count the calls.
class SoundsStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(QStringList played MEMBER m_played CONSTANT)
public:
    using QObject::QObject;
    Q_INVOKABLE void input() { ++m_inputs; }
    Q_INVOKABLE void play(const QString &name) { m_played.append(name); }
    Q_INVOKABLE int inputs() const { return m_inputs; }
    Q_INVOKABLE void reset()
    {
        m_inputs = 0;
        m_played.clear();
    }

private:
    int m_inputs = 0;
    QStringList m_played;
};

class Setup : public QObject {
    Q_OBJECT
public slots:
    void qmlEngineAvailable(QQmlEngine *engine)
    {
        engine->addImportPath(QStringLiteral(KINAZALA_QMLTEST_DIR));
        // `app` only needs the property HoldAction writes.
        auto *app = new QQmlPropertyMap(engine);
        app->insert(QStringLiteral("holdKeyAt"), 0);
        engine->rootContext()->setContextProperty(QStringLiteral("app"), app);
        engine->rootContext()->setContextProperty(QStringLiteral("sounds"), new SoundsStub(engine));
    }
};
} // namespace

QUICK_TEST_MAIN_WITH_SETUP(kinazala_qml, Setup)

#include "tst_qml.moc"
