// Qt Quick Tests (tests/qml/tst_*.qml) for the QML logic that has no C++ behind it: Theme's helpers, HoldAction, CaretBlink, the cover grid's layout and the shared controls.
// They load copies of the real files from KINAZALA_QMLTEST_DIR (see CMakeLists.txt), with stand-ins for the
// context properties the app provides.
#include <QGuiApplication>
#include <QKeyEvent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QWindow>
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
    // Keys no item took: counted.
    Q_INVOKABLE void keyMissed(const QVariant &) { ++m_missed; }
    Q_INVOKABLE int missed() const { return m_missed; }
    Q_INVOKABLE void resetMissed() { m_missed = 0; }
signals:
    void changed();

private:
    double m_holdKeyAt = 0;
    bool m_hintsShown = false;
    bool m_hoverAll = true;
    int m_missed = 0;
};

// Real key events to the window that has the focus, auto-repeats included: QML's TestCase cannot mark a key as a
// repeat, and a held key arrives as release and press pairs marked so.
class KeySenderStub : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE void send(int key, bool press, bool autoRepeat)
    {
        QWindow *w = QGuiApplication::focusWindow();
        if (!w)
            return;
        const QString text = key == Qt::Key_Space ? QStringLiteral(" ") : QString();
        QKeyEvent e(press ? QEvent::KeyPress : QEvent::KeyRelease, key, Qt::NoModifier, text, autoRepeat);
        QCoreApplication::sendEvent(w, &e);
    }
};

// `keyInjector`: the last input (mouse or keys), and the keys the hint bar sends.
class KeyInjectorStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool mouseActive MEMBER m_mouseActive NOTIFY changed)
    Q_PROPERTY(QString inputMode MEMBER m_inputMode NOTIFY changed)
    Q_PROPERTY(QVariantList tapped MEMBER m_tapped NOTIFY changed)
    Q_PROPERTY(QStringList spaced MEMBER m_spaced NOTIFY changed)
public:
    using QObject::QObject;
    Q_INVOKABLE void tap(int key)
    {
        m_tapped.append(key);
        emit changed();
    }
    // What a dialog passed on as Enter: "press" or "release", " repeat" for a repeat.
    Q_INVOKABLE void spaceAsEnter(bool press, bool autoRepeat)
    {
        m_spaced.append(QString::fromLatin1(press ? "press" : "release") + QLatin1String(autoRepeat ? " repeat" : ""));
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
    QStringList m_spaced;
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
        engine->rootContext()->setContextProperty(QStringLiteral("keySender"), new KeySenderStub(engine));
    }
};
} // namespace

QUICK_TEST_MAIN_WITH_SETUP(kinazala_qml, Setup)

#include "tst_qml.moc"
