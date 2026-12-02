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
    Q_PROPERTY(bool builtinKeyboard MEMBER m_builtinKeyboard NOTIFY changed)
    Q_PROPERTY(QVariantList mouseHints MEMBER m_mouseHints NOTIFY changed)
    Q_PROPERTY(QVariant mouseHintsOwner MEMBER m_mouseHintsOwner NOTIFY changed)
    Q_PROPERTY(bool pointerShown MEMBER m_hoverAll NOTIFY changed)
    Q_PROPERTY(bool hoverAll MEMBER m_hoverAll NOTIFY changed)
    Q_PROPERTY(QString confirmTitle MEMBER m_confirmTitle NOTIFY changed)
    Q_PROPERTY(QString confirmMessage MEMBER m_confirmMessage NOTIFY changed)
    Q_PROPERTY(QJSValue confirmChoices READ confirmChoices NOTIFY changed)
public:
    using QObject::QObject;
    Q_INVOKABLE bool hoverAt(QObject *) const { return m_hoverAll; }
    QJSValue confirmChoices() const { return m_confirmChoices; }
    // Keys no item took: counted.
    Q_INVOKABLE void keyMissed(const QVariant &) { ++m_missed; }
    Q_INVOKABLE int missed() const { return m_missed; }
    Q_INVOKABLE void resetMissed() { m_missed = 0; }
    Q_INVOKABLE void toast(const QString &) { }
    Q_INVOKABLE void steamKeyboardShown(bool) { }
    Q_INVOKABLE void back() { }
    // The last dialog asked for.
    Q_INVOKABLE void confirm(const QString &title, const QString &message, const QJSValue &choices, const QJSValue & = {},
                             const QJSValue & = {})
    {
        m_confirmTitle = title;
        m_confirmMessage = message;
        m_confirmChoices = choices;
        emit changed();
    }
signals:
    void changed();

private:
    double m_holdKeyAt = 0;
    bool m_hintsShown = false;
    bool m_builtinKeyboard = false;
    QVariantList m_mouseHints;
    QVariant m_mouseHintsOwner;
    bool m_hoverAll = true;
    int m_missed = 0;
    QString m_confirmTitle;
    QString m_confirmMessage;
    QJSValue m_confirmChoices;
};

// `library`: what the pages and menus under test ask of it, recorded in `calls`.
class LibraryStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(QStringList calls MEMBER m_calls NOTIFY changed)
    Q_PROPERTY(bool custom MEMBER m_custom NOTIFY changed)
public:
    using QObject::QObject;
    // The artwork screen's calls. A test answers by emitting the signals itself.
    Q_INVOKABLE void artworkOptions(const QString &, int) { }
    Q_INVOKABLE void cancelArtworkOptions() { }
    Q_INVOKABLE QString previewFor(const QString &) const { return {}; }
    Q_INVOKABLE bool hasCustomArtwork(const QString &, int) const { return m_custom; }
    Q_INVOKABLE void setArtwork(const QString &type, int id, const QString &kind, const QString &path)
    {
        m_custom = true;
        record(QStringLiteral("setArtwork %1 %2 %3 %4").arg(type).arg(id).arg(kind, path));
    }
    Q_INVOKABLE void resetArtwork(const QString &type, int id)
    {
        m_custom = false;
        record(QStringLiteral("resetArtwork %1 %2").arg(type).arg(id));
    }
    Q_INVOKABLE void setSeasonWatched(int showId, int season, bool watched)
    {
        record(QStringLiteral("setSeasonWatched %1 %2 %3").arg(showId).arg(season).arg(watched ? "true" : "false"));
    }
signals:
    void changed();
    void fileInfoReady(int itemId, const QVariantMap &info);
    void artworkOptionsReady(const QVariantMap &options);
    void artworkPreviewReady(const QString &thumbUrl, const QString &source);
    void revisionChanged();

private:
    void record(const QString &call)
    {
        m_calls.append(call);
        emit changed();
    }
    QStringList m_calls;
    bool m_custom = false;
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

// `keyInjector`: the last input (mouse or keys), and what was passed on as Enter.
class KeyInjectorStub : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool mouseActive MEMBER m_mouseActive NOTIFY changed)
    Q_PROPERTY(QString inputMode MEMBER m_inputMode NOTIFY changed)
    Q_PROPERTY(QStringList spaced MEMBER m_spaced NOTIFY changed)
public:
    using QObject::QObject;
    // What a dialog passed on as Enter: "press" or "release", " repeat" for a repeat.
    Q_INVOKABLE void hideCursor(bool) { }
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
    void pointerPressed(const QPointF &pos);
    void pointerMoved(const QPointF &pos);

private:
    bool m_mouseActive = false;
    QString m_inputMode = QStringLiteral("keyboard");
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
        engine->rootContext()->setContextProperty(QStringLiteral("launchedFromSteam"), false);
        engine->rootContext()->setContextProperty(QStringLiteral("sounds"), new SoundsStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("library"), new LibraryStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("settings"), new SettingsStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("keyInjector"), new KeyInjectorStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("gamepad"), new GamepadStub(engine));
        engine->rootContext()->setContextProperty(QStringLiteral("keySender"), new KeySenderStub(engine));
    }
};
} // namespace

QUICK_TEST_MAIN_WITH_SETUP(kinazala_qml, Setup)

#include "tst_qml.moc"
