#include <QKeyEvent>
#include <QMouseEvent>
#include <QPointingDevice>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QSignalSpy>
#include <QTest>
#include <QWheelEvent>
#include <QWindow>

#include "ScriptRunner.h"
#include "input/CecDevice.h"
#include "input/InputMapping.h"
#include "input/KeyInjector.h"
#include "input/TouchpadGlide.h"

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

// A window with a long list that keeps its current row in range, and touchpad scrolls sent to it as the system sends
// them: begin, moves 10 ms apart, end.
class ScrollView {
public:
    QQuickWindow window;
    QQuickItem *list = nullptr;
    quint64 clock = 1000;

    // The list is made without an owner (the window only shows it), so it is deleted here, before the engine goes.
    ~ScrollView() { delete list; }

    bool open()
    {
        QQmlComponent component(&m_engine);
        component.setData("import QtQuick\n"
                          "ListView { id: view; width: 400; height: 400; model: 500; highlightRangeMode: ListView.ApplyRange\n"
                          "preferredHighlightBegin: 40; preferredHighlightEnd: 360; property int clicks: 0\n"
                          "delegate: MouseArea { width: 400; height: 40; onClicked: view.clicks++ } }",
                          {});
        list = qobject_cast<QQuickItem *>(component.create());
        if (!list)
            return false;
        list->setParentItem(window.contentItem());
        window.resize(400, 400);
        window.show();
        return QTest::qWaitForWindowExposed(&window);
    }
    void send(Qt::ScrollPhase phase, int dy = 0, int after = 10)
    {
        clock += after;
        QTest::qWait(after);
        const QPointF at(200, 200);
        QWheelEvent e(at, at, QPoint(0, dy), QPoint(0, dy * 12), Qt::NoButton, Qt::NoModifier, phase, false,
                      Qt::MouseEventSynthesizedBySystem);
        e.setTimestamp(clock);
        QCoreApplication::sendEvent(&window, &e);
    }
    void flickUp()
    {
        send(Qt::ScrollBegin);
        for (int i = 0; i < 8; ++i)
            send(Qt::ScrollUpdate, -25);
    }
    qreal y() const { return list->property("contentY").toReal(); }
    bool moving() const { return list->property("moving").toBool(); }

private:
    QQmlEngine m_engine;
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
    // The TV says it is going off, to everyone (0x0f) or to us alone. An amplifier (5) doing so is not the TV.
    void tvTurnedOff()
    {
        KeyInjector keys;
        CecDevice cec(&keys);
        QSignalSpy off(&cec, &CecDevice::tvTurnedOff);
        const unsigned char amplifier[] = {0x5f, 0x36};
        cec.handleMessage(amplifier, 2);
        QCOMPARE(off.count(), 0);
        const unsigned char toAll[] = {0x0f, 0x36};
        const unsigned char toUs[] = {0x04, 0x36};
        cec.handleMessage(toAll, 2);
        cec.handleMessage(toUs, 2);
        QCOMPARE(off.count(), 2);
    }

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

    void glideSpeed()
    {
        GlideSpeed speed;
        for (int i = 0; i <= 8; ++i)
            speed.add(QPointF(0, -20), 1000 + i * 10);
        const QPointF v = speed.at(1090);
        QCOMPARE(v.x(), 0.0);
        QVERIFY2(qAbs(v.y() + 2000) < 200, qPrintable(QString::number(v.y())));
    }

    // Fingers resting before they lift, or barely moving: no glide.
    void glideNeedsMotion()
    {
        GlideSpeed speed;
        for (int i = 0; i <= 8; ++i)
            speed.add(QPointF(0, -20), 1000 + i * 10);
        QCOMPARE(speed.at(1200), QPointF());
        speed.reset();
        QCOMPARE(speed.at(1200), QPointF());
        for (int i = 0; i <= 8; ++i)
            speed.add(QPointF(0, 1), 2000 + i * 20);
        QCOMPARE(speed.at(2170), QPointF());
    }

    void glideClamped()
    {
        GlideSpeed speed;
        for (int i = 0; i <= 8; ++i)
            speed.add(QPointF(400, -400), 1000 + i * 10);
        QCOMPARE(speed.at(1085), QPointF(8000, -8000));
    }

    // Qt stops a touchpad scroll dead when the fingers lift; the view must go on, slow down, and stay where it stops.
    void touchpadScrollGlides()
    {
        TouchpadGlide glide;
        ScrollView view;
        QVERIFY(view.open());
        view.flickUp();
        view.send(Qt::ScrollEnd);
        view.send(Qt::ScrollEnd, 0, 0); // sent twice by the system
        const qreal lifted = view.y();
        QVERIFY(lifted > 0);
        QTest::qWait(120);
        QVERIFY2(view.y() > lifted + 50, qPrintable(QString::number(view.y() - lifted)));
        QTRY_VERIFY_WITH_TIMEOUT(!view.moving(), 5000);
        const qreal rest = view.y();
        QTest::qWait(500);
        QCOMPARE(view.y(), rest);
    }

    void restingFingersDoNotGlide()
    {
        TouchpadGlide glide;
        ScrollView view;
        QVERIFY(view.open());
        view.flickUp();
        view.send(Qt::ScrollEnd, 0, 300);
        const qreal lifted = view.y();
        QTest::qWait(200);
        QCOMPARE(view.y(), lifted);
    }

    // A system that glides by itself keeps doing so alone.
    void systemMomentumIsLeftAlone()
    {
        TouchpadGlide glide;
        ScrollView view;
        QVERIFY(view.open());
        view.flickUp();
        view.send(Qt::ScrollMomentum, -5);
        view.send(Qt::ScrollEnd);
        const qreal lifted = view.y();
        QTest::qWait(200);
        QCOMPARE(view.y(), lifted);
    }

    void newScrollOrClickStopsTheGlide()
    {
        TouchpadGlide glide;
        ScrollView view;
        QVERIFY(view.open());
        for (const bool click : {false, true}) {
            view.flickUp();
            view.send(Qt::ScrollEnd);
            QTest::qWait(60);
            QVERIFY(view.moving());
            if (click) {
                QMouseEvent press(QEvent::MouseButtonPress, QPointF(200, 200), QPointF(200, 200), Qt::LeftButton, Qt::LeftButton,
                                  Qt::NoModifier);
                QCoreApplication::sendEvent(&view.window, &press);
                QMouseEvent release(QEvent::MouseButtonRelease, QPointF(200, 200), QPointF(200, 200), Qt::LeftButton,
                                    Qt::NoButton, Qt::NoModifier);
                QCoreApplication::sendEvent(&view.window, &release);
            } else {
                view.send(Qt::ScrollBegin);
                view.send(Qt::ScrollEnd);
            }
            const qreal stopped = view.y();
            QTest::qWait(200);
            QCOMPARE(view.y(), stopped);
        }
    }

    // Clicking a gliding view catches it, as without the glide: it opens nothing.
    void clickThatStopsTheGlideOpensNothing()
    {
        TouchpadGlide glide;
        ScrollView view;
        QVERIFY(view.open());
        view.flickUp();
        view.send(Qt::ScrollEnd);
        QTest::qWait(60);
        QVERIFY(view.moving());
        QTest::mouseClick(&view.window, Qt::LeftButton, Qt::NoModifier, QPoint(200, 200));
        QCOMPARE(view.list->property("clicks").toInt(), 0);
    }

    // The end of a scroll may come twice, the second after the glide has started.
    void lateSecondEndKeepsTheGlide()
    {
        TouchpadGlide glide;
        ScrollView view;
        QVERIFY(view.open());
        view.flickUp();
        view.send(Qt::ScrollEnd);
        view.send(Qt::ScrollEnd, 0, 40);
        const qreal then = view.y();
        QTest::qWait(120);
        QVERIFY2(view.y() > then + 50, qPrintable(QString::number(view.y() - then)));
    }

    // The pointer, read from the window's events before any item sees them, so it works under a dialog too: any move,
    // click or touch marks the mouse in use and says where the pointer is; a right click or the mouse's Back button is B.
    // The cursor hides at rest as an application override, not as an item over the window: an item there takes the hover
    // from everything under it (grid covers, tabs, season tabs).
    void cursorHidesAndComesBack()
    {
        QVERIFY(!QGuiApplication::overrideCursor());
        m_keys->hideCursor(true);
        m_keys->hideCursor(true);
        QVERIFY(QGuiApplication::overrideCursor());
        QCOMPARE(QGuiApplication::overrideCursor()->shape(), Qt::BlankCursor);
        m_keys->hideCursor(false);
        QVERIFY(!QGuiApplication::overrideCursor());
        m_keys->hideCursor(false);
        QVERIFY(!QGuiApplication::overrideCursor());
    }

    void pointerSeenByTheWindow()
    {
        QSignalSpy moved(m_keys, &KeyInjector::pointerMoved);
        QSignalSpy pressed(m_keys, &KeyInjector::pointerPressed);
        QCOMPARE(m_keys->mouseActive(), false);
        QMouseEvent move(QEvent::MouseMove, QPointF(30, 40), QPointF(30, 40), Qt::NoButton, Qt::NoButton, Qt::NoModifier);
        QCoreApplication::sendEvent(m_win, &move);
        QCOMPARE(m_keys->mouseActive(), true);
        // Main.qml shows the cursor and tracks hover from this.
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

    void keyboardRepeatWithoutFlagIsMarked()
    {
        // Some keyboards (Steam's) send a held key's repeats as plain presses: they must reach the items as repeats.
        QKeyEvent first(QEvent::KeyPress, Qt::Key_Space, Qt::NoModifier, 65, 0, 0, QStringLiteral(" "), false);
        QKeyEvent again(QEvent::KeyPress, Qt::Key_Space, Qt::NoModifier, 65, 0, 0, QStringLiteral(" "), false);
        QCoreApplication::sendEvent(m_win, &first);
        QCoreApplication::sendEvent(m_win, &again);
        drain();
        QCOMPARE(m_win->repeats, 1);
        QKeyEvent up(QEvent::KeyRelease, Qt::Key_Space, Qt::NoModifier, 65, 0, 0, QStringLiteral(" "), false);
        QCoreApplication::sendEvent(m_win, &up);
        m_win->repeats = 0;
    }

    // The input that ends the screensaver does nothing else: not its repeats, nor the same press through Steam's keyboard.
    void screenSaverTakesTheFirstPress()
    {
        QSignalSpy pressed(m_keys, &KeyInjector::keyPressed);
        const QList<QPair<int, bool>> none;
        m_keys->setAsleep(true);
        QKeyEvent held(QEvent::KeyPress, Qt::Key_Down, Qt::NoModifier, 116, 0, 0, QString(), true);
        QCoreApplication::sendEvent(m_win, &held);
        QVERIFY(m_keys->asleep()); // down since before it came up
        m_keys->press(Qt::Key_Return, false, "gamepad", "pad");
        QCOMPARE(drain(), none);
        QVERIFY(!m_keys->asleep());
        QKeyEvent twin(QEvent::KeyPress, Qt::Key_Return, Qt::NoModifier, 36, 0, 0, QStringLiteral("\r"), false);
        QCoreApplication::sendEvent(m_win, &twin);
        QCOMPARE(drain(), none);
        m_keys->release(Qt::Key_Return, "pad");
        QKeyEvent twinUp(QEvent::KeyRelease, Qt::Key_Return, Qt::NoModifier, 36, 0, 0, QStringLiteral("\r"), false);
        QCoreApplication::sendEvent(m_win, &twinUp);
        drain();
        const qsizetype before = pressed.count();
        m_keys->press(Qt::Key_Down, false, "gamepad", "pad"); // the next one acts again
        QCOMPARE(drain(), (QList<QPair<int, bool>>{{Qt::Key_Down, true}}));
        QCOMPARE(pressed.count(), before + 1);
        m_keys->release(Qt::Key_Down, "pad");
        drain();
    }

    void consumedHoldIgnoresRepeatsUntilRelease()
    {
        QKeyEvent first(QEvent::KeyPress, Qt::Key_Space, Qt::NoModifier, 65, 0, 0, QStringLiteral(" "), false);
        QCoreApplication::sendEvent(m_win, &first);
        drain();
        m_win->repeats = 0;
        m_keys->consumeHeld(); // the hold did its action
        QKeyEvent rep(QEvent::KeyPress, Qt::Key_Space, Qt::NoModifier, 65, 0, 0, QStringLiteral(" "), true);
        QCoreApplication::sendEvent(m_win, &rep);
        QKeyEvent rep2(QEvent::KeyPress, Qt::Key_Space, Qt::NoModifier, 65, 0, 0, QStringLiteral(" "), false);
        QCoreApplication::sendEvent(m_win, &rep2);
        QCOMPARE(drain(), (QList<QPair<int, bool>>{})); // nothing reaches the items
        QKeyEvent up(QEvent::KeyRelease, Qt::Key_Space, Qt::NoModifier, 65, 0, 0, QStringLiteral(" "), false);
        QCoreApplication::sendEvent(m_win, &up);
        // After the release the key is its own again.
        QKeyEvent again(QEvent::KeyPress, Qt::Key_Space, Qt::NoModifier, 65, 0, 0, QStringLiteral(" "), false);
        QCoreApplication::sendEvent(m_win, &again);
        QVERIFY(!drain().isEmpty());
        QKeyEvent up2(QEvent::KeyRelease, Qt::Key_Space, Qt::NoModifier, 65, 0, 0, QStringLiteral(" "), false);
        QCoreApplication::sendEvent(m_win, &up2);
        m_win->repeats = 0;
    }

    // loop ... repeat <n>: a step nobody knows is logged, so each time it runs shows.
    void scriptRepeatsItsLoop()
    {
        QTest::failOnWarning();
        for (int i = 0; i < 3; ++i)
            QTest::ignoreMessage(QtWarningMsg, "script: unknown step ping");
        QTest::ignoreMessage(QtWarningMsg, "script: unknown step after");
        ScriptRunner runner({"loop", " ping", " repeat 3", " after"}, nullptr, nullptr);
        runner.start();
        QTest::qWait(12 * 250);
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
