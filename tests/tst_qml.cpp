// Qt Quick Tests (tests/qml/tst_*.qml) for the QML logic that has no C++ behind it: Theme's helpers, HoldAction, CaretBlink and the cover grid's layout.
// They load copies of the real files from KINAZALA_QMLTEST_DIR (see CMakeLists.txt), with stand-ins for the
// context properties the app provides.
#include <QQmlContext>
#include <QQmlEngine>
#include <QtQuickTest>

namespace {
// `app`: HoldAction only writes holdKeyAt.
class AppStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(double holdKeyAt MEMBER m_holdKeyAt)
public:
    using QObject::QObject;

private:
    double m_holdKeyAt = 0;
};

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

// What CoverGridLayout reads from `settings`.
class SettingsStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(int coverColumns MEMBER m_columns NOTIFY changed)
    Q_PROPERTY(bool coverTitles MEMBER m_titles NOTIFY changed)
public:
    using QObject::QObject;
signals:
    void changed();

private:
    int m_columns = 0;
    bool m_titles = true;
};

class Setup : public QObject {
    Q_OBJECT
public slots:
    void qmlEngineAvailable(QQmlEngine *engine)
    {
        engine->addImportPath(QStringLiteral(KINAZALA_QMLTEST_DIR));
        engine->rootContext()->setContextProperty(QStringLiteral("app"), new AppStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("sounds"), new SoundsStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("settings"), new SettingsStub(engine));
    }
};
} // namespace

QUICK_TEST_MAIN_WITH_SETUP(kinazala_qml, Setup)

#include "tst_qml.moc"
