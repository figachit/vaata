// Qt Quick Tests (tests/qml/tst_*.qml) for the QML logic that has no C++ behind it: Theme's helpers, HoldAction, CaretBlink, the cover grid's layout and the shared controls.
// They load copies of the real files from KINAZALA_QMLTEST_DIR (see CMakeLists.txt), with stand-ins for the
// context properties the app provides.
#include <QQmlContext>
#include <QQmlEngine>
#include <QtQuickTest>

namespace {
// `app`: HoldAction writes holdKeyAt; the controls ask where the pointer really is (hoverAt) and whether hints show.
// hoverAll stands in for the pointer: true, the pointer is over whatever asks.
class AppStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(double holdKeyAt MEMBER m_holdKeyAt)
    Q_PROPERTY(bool hintsShown MEMBER m_hintsShown NOTIFY changed)
    Q_PROPERTY(bool pointerShown MEMBER m_hoverAll NOTIFY changed)
    Q_PROPERTY(bool hoverAll MEMBER m_hoverAll NOTIFY changed)
public:
    using QObject::QObject;
    Q_INVOKABLE bool hoverAt(QObject *) const { return m_hoverAll; }
signals:
    void changed();

private:
    double m_holdKeyAt = 0;
    bool m_hintsShown = false;
    bool m_hoverAll = true;
};

// `keyInjector`: the last input (mouse or keys), and the keys the hint bar sends.
class KeyInjectorStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool mouseActive MEMBER m_mouseActive NOTIFY changed)
    Q_PROPERTY(QString inputMode MEMBER m_inputMode NOTIFY changed)
    Q_PROPERTY(QVariantList tapped MEMBER m_tapped NOTIFY changed)
public:
    using QObject::QObject;
    Q_INVOKABLE void tap(int key)
    {
        m_tapped.append(key);
        emit changed();
    }
    Q_INVOKABLE void noteMouse()
    {
        m_mouseActive = true;
        emit changed();
    }
signals:
    void changed();

private:
    bool m_mouseActive = false;
    QString m_inputMode = QStringLiteral("keyboard");
    QVariantList m_tapped;
};

// `gamepad`: which controller's glyphs ButtonGlyph draws.
class GamepadStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString style MEMBER m_style CONSTANT)
public:
    using QObject::QObject;

private:
    QString m_style = QStringLiteral("deck");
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
        engine->rootContext()->setContextProperty(QStringLiteral("keyInjector"), new KeyInjectorStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("gamepad"), new GamepadStub(engine));
    }
};
} // namespace

QUICK_TEST_MAIN_WITH_SETUP(kinazala_qml, Setup)

#include "tst_qml.moc"
