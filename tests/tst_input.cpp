#include <QKeyEvent>
#include <QMouseEvent>
#include <QSignalSpy>
#include <QTest>
#include <QWindow>

#include "ScriptRunner.h"
#include "input/InputMapping.h"
#include "input/KeyInjector.h"

namespace {
// A window that records the key events KeyInjector posts to it.
class KeyLog : public QWindow {
public:
    QList<QPair<int, bool>> events; // key, pressed (auto-repeats included)
    int repeats = 0;

protected:
    void keyPressEvent(QKeyEvent *e) override
    {
        events.append({e->key(), true});
        repeats += e->isAutoRepeat() ? 1 : 0;
    }
    void keyReleaseEvent(QKeyEvent *e) override { events.append({e->key(), false}); }
};
} // namespace

// Controller and remote input turned into keys: the mappings, and
// KeyInjector's holders, repeat and duplicate filter.
class TstInput : public QObject {
    Q_OBJECT
    KeyLog *m_win = nullptr;
    KeyInjector *m_keys = nullptr;

    QList<QPair<int, bool>> drain()
    {
        QCoreApplication::processEvents();
        return std::exchange(m_win->events, {});
    }

private slots:
    void init()
    {
        m_win = new KeyLog;
        m_win->resize(100, 100);
        m_win->show();
        QVERIFY(QTest::qWaitForWindowExposed(m_win));
        m_win->requestActivate();
        m_keys = new KeyInjector;
    }
    void cleanup()
    {
        delete m_keys;
        delete m_win;
    }

    void cecKeys()
    {
        using namespace InputMapping;
        QCOMPARE(cecKey(0x00), int(Qt::Key_Return));
        QCOMPARE(cecKey(0x2B), int(Qt::Key_Return));
        QCOMPARE(cecKey(0x01), int(Qt::Key_Up));
        QCOMPARE(cecKey(0x0D), int(Qt::Key_Escape));
        QCOMPARE(cecKey(0x71), int(Qt::Key_Menu));
        QCOMPARE(cecKey(0x72), int(Qt::Key_F1));
        QCOMPARE(cecKey(0x25), int(Qt::Key_5));
        QCOMPARE(cecKey(0x48), int(Qt::Key_AudioRewind));
        QCOMPARE(cecKey(0x7F), 0);
    }

    void stickAndTriggers()
    {
        using namespace InputMapping;
        QCOMPARE(stickKey(0, 0, Qt::Key_Left, Qt::Key_Right), 0);
        QCOMPARE(stickKey(kStickThreshold, 0, Qt::Key_Left, Qt::Key_Right), 0); // must pass it
        QCOMPARE(stickKey(kStickThreshold + 1, 0, Qt::Key_Left, Qt::Key_Right), int(Qt::Key_Right));
        QCOMPARE(stickKey(-kStickThreshold - 1, 0, Qt::Key_Left, Qt::Key_Right), int(Qt::Key_Left));
        // Held: stays down until the smaller release threshold.
        QCOMPARE(stickKey(kStickRelease + 1, Qt::Key_Right, Qt::Key_Left, Qt::Key_Right), int(Qt::Key_Right));
        QCOMPARE(stickKey(kStickRelease, Qt::Key_Right, Qt::Key_Left, Qt::Key_Right), 0);
        QCOMPARE(triggerKey(kTriggerThreshold, Qt::Key_AudioForward), 0);
        QCOMPARE(triggerKey(kTriggerThreshold + 1, Qt::Key_AudioForward), int(Qt::Key_AudioForward));
    }

    // The pointer, read from the window's events before any item sees them, so it works under a dialog too: any move,
    // click or touch marks the mouse in use and says where the pointer is; a right click or the mouse's Back button is B.
    void pointerSeenByTheWindow()
    {
        QSignalSpy moved(m_keys, &KeyInjector::pointerMoved);
        QSignalSpy pressed(m_keys, &KeyInjector::pointerPressed);
        QCOMPARE(m_keys->mouseActive(), false);
        QMouseEvent move(QEvent::MouseMove, QPointF(30, 40), QPointF(30, 40), Qt::NoButton, Qt::NoButton, Qt::NoModifier);
        QCoreApplication::sendEvent(m_win, &move);
        QCOMPARE(m_keys->mouseActive(), true);
        QCOMPARE(moved.size(), 1);
        QCOMPARE(moved.first().first().toPointF(), QPointF(30, 40));

        QMouseEvent left(QEvent::MouseButtonPress, QPointF(5, 6), QPointF(5, 6), Qt::LeftButton, Qt::LeftButton, Qt::NoModifier);
        QCoreApplication::sendEvent(m_win, &left);
        QCOMPARE(pressed.size(), 1);
        QCOMPARE(drain(), (QList<QPair<int, bool>>{}));

        QMouseEvent right(QEvent::MouseButtonRelease, QPointF(5, 6), QPointF(5, 6), Qt::RightButton, Qt::NoButton,
                          Qt::NoModifier);
        QCoreApplication::sendEvent(m_win, &right);
        QMouseEvent back(QEvent::MouseButtonRelease, QPointF(5, 6), QPointF(5, 6), Qt::BackButton, Qt::NoButton, Qt::NoModifier);
        QCoreApplication::sendEvent(m_win, &back);
        QCOMPARE(drain(),
                 (QList<QPair<int, bool>>{
                     {Qt::Key_Escape, true}, {Qt::Key_Escape, false}, {Qt::Key_Escape, true}, {Qt::Key_Escape, false}}));

        // A key brings the keyboard back.
        m_keys->press(Qt::Key_Down, false, "gamepad", "pad");
        m_keys->release(Qt::Key_Down, "pad");
        QCOMPARE(m_keys->mouseActive(), false);
    }

    // A Space no item took goes on as Enter: its press, its repeats and its release. A release whose press an item took
    // stays a Space.
    void spaceGoesOnAsEnter()
    {
        m_keys->spaceAsEnter(false, false);
        QCOMPARE(drain(), (QList<QPair<int, bool>>{}));
        m_keys->spaceAsEnter(true, false);
        m_keys->spaceAsEnter(false, true);
        m_keys->spaceAsEnter(true, true);
        m_keys->spaceAsEnter(false, false);
        QCOMPARE(drain(),
                 (QList<QPair<int, bool>>{
                     {Qt::Key_Return, true}, {Qt::Key_Return, false}, {Qt::Key_Return, true}, {Qt::Key_Return, false}}));
        m_keys->spaceAsEnter(false, false);
        QCOMPARE(drain(), (QList<QPair<int, bool>>{}));
    }

    void pressRelease()
    {
        m_keys->press(Qt::Key_Return, false, "gamepad", "pad");
        m_keys->release(Qt::Key_Return, "pad");
        QCOMPARE(drain(), (QList<QPair<int, bool>>{{Qt::Key_Return, true}, {Qt::Key_Return, false}}));
        QCOMPARE(m_keys->inputMode(), QStringLiteral("gamepad"));
    }

    void twoHoldersOneKey()
    {
        // The D-pad and the stick both on Up: one press, released when both let go.
        m_keys->press(Qt::Key_Up, false, "gamepad", "pad");
        m_keys->press(Qt::Key_Up, false, "gamepad", "stick");
        m_keys->release(Qt::Key_Up, "pad");
        QCOMPARE(drain(), (QList<QPair<int, bool>>{{Qt::Key_Up, true}}));
        m_keys->release(Qt::Key_Up, "pad"); // not held by pad any more: nothing
        QCOMPARE(drain(), (QList<QPair<int, bool>>{}));
        m_keys->release(Qt::Key_Up, "stick");
        QCOMPARE(drain(), (QList<QPair<int, bool>>{{Qt::Key_Up, false}}));
    }

    void releaseAllOnlyOwnKeys()
    {
        // The remote going away leaves the gamepad's key held.
        m_keys->press(Qt::Key_Down, false, "gamepad", "pad");
        m_keys->press(Qt::Key_Return, false, "remote", "remote");
        drain();
        m_keys->releaseAll("remote");
        QCOMPARE(drain(), (QList<QPair<int, bool>>{{Qt::Key_Return, false}}));
        m_keys->releaseAll("pad");
        QCOMPARE(drain(), (QList<QPair<int, bool>>{{Qt::Key_Down, false}}));
    }

    void repeatsWhileHeld()
    {
        m_keys->press(Qt::Key_Right, true, "gamepad", "pad");
        QTRY_VERIFY_WITH_TIMEOUT((QCoreApplication::processEvents(), m_win->repeats >= 2), 2000);
        m_keys->release(Qt::Key_Right, "pad");
        drain();
        const int after = m_win->repeats;
        QTest::qWait(300);
        QCOMPARE(m_win->repeats, after); // no repeat after the release
    }

    void keyboardDuplicateDropped()
    {
        // Steam's desktop layout: the keyboard key arrives first, then the
        // same button through the controller; only one press goes through.
        QKeyEvent real(QEvent::KeyPress, Qt::Key_Escape, Qt::NoModifier, 9, 0, 0);
        QCoreApplication::sendEvent(m_win, &real);
        m_keys->press(Qt::Key_Escape, false, "gamepad", "pad");
        m_keys->release(Qt::Key_Escape, "pad");
        const auto got = drain();
        QCOMPARE(got.count({Qt::Key_Escape, true}), 1);
        QCOMPARE(m_keys->inputMode(), QStringLiteral("keyboard"));
    }

    void scriptKeyNames()
    {
        QCOMPARE(ScriptRunner::keyFor("Down"), int(Qt::Key_Down));
        QCOMPARE(ScriptRunner::keyFor("Return"), int(Qt::Key_Return));
        QCOMPARE(ScriptRunner::keyFor("Escape"), int(Qt::Key_Escape));
        QCOMPARE(ScriptRunner::keyFor("F10"), int(Qt::Key_F10));
        QCOMPARE(ScriptRunner::keyFor("Menu"), int(Qt::Key_Menu));
        QCOMPARE(ScriptRunner::keyFor("PageUp"), int(Qt::Key_PageUp));
        QCOMPARE(ScriptRunner::keyFor("PageDown"), int(Qt::Key_PageDown));
        QCOMPARE(ScriptRunner::keyFor("Space"), int(Qt::Key_Space));
        QCOMPARE(ScriptRunner::keyFor("Backspace"), int(Qt::Key_Backspace));
        QCOMPARE(ScriptRunner::keyFor("h"), int(Qt::Key_H));
        QCOMPARE(ScriptRunner::keyFor("Nonsense"), int(Qt::Key_unknown));
    }
};

QTEST_MAIN(TstInput)
#include "tst_input.moc"
