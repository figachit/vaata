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
#include "input/FocusFollow.h"
#include "input/InputMapping.h"
#include "input/KeyInjector.h"
#include "input/TouchpadGlide.h"

namespace {
class KeyLog : public QWindow {
public:
    QList<QPair<int, bool>> events;
    int repeats = 0;

protected:
    void keyPressEvent(QKeyEvent *e) override
    {
        events.append({e->key(), true});
        repeats += e->isAutoRepeat() ? 1 : 0;
    }
    void keyReleaseEvent(QKeyEvent *e) override { events.append({e->key(), false}); }
};

class FocusGiver : public QQuickItem {
public:
    using QQuickItem::QQuickItem;
    QQuickItem *to = nullptr;

protected:
    void keyPressEvent(QKeyEvent *) override { to->forceActiveFocus(); }
};

class ScrollView {
public:
    QQuickWindow window;
    QQuickItem *list = nullptr;
    quint64 clock = 1000;

    // Made without an owner, so deleted before the engine goes.
    ~ScrollView() { delete list; }

    bool open()
    {
        QQmlComponent component(&m_engine);
        component.setData(
            "import QtQuick\n"
            "ListView { id: view; width: 400; height: 400; model: 500; highlightRangeMode: ListView.ApplyRange\n"
            "preferredHighlightBegin: 40; preferredHighlightEnd: 360; highlightMoveDuration: 100; property int clicks: 0\n"
            "property bool across: orientation === ListView.Horizontal\n"
            "delegate: MouseArea { width: across ? 40 : 400; height: across ? 400 : 40; onClicked: view.clicks++ } }",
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
    void flickDown()
    {
        send(Qt::ScrollBegin);
        for (int i = 0; i < 8; ++i)
            send(Qt::ScrollUpdate, 25);
    }
    void focus(int index)
    {
        list->forceActiveFocus();
        list->setProperty("currentIndex", index);
        QTRY_VERIFY(inRange());
        QTest::qWait(300);
    }
    // As the highlight range says: 40 to 360.
    bool inRange() const
    {
        const auto *item = qvariant_cast<QQuickItem *>(list->property("currentItem"));
        return item && item->y() - y() >= 39 && item->y() + item->height() - y() <= 361;
    }
    qreal y() const { return list->property("contentY").toReal(); }
    bool moving() const { return list->property("moving").toBool(); }

private:
    QQmlEngine m_engine;
};
} // namespace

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
    void steamGetsAnX11Window_data()
    {
        QTest::addColumn<QByteArray>("gamescope");
        QTest::addColumn<QByteArray>("steamInput");
        QTest::addColumn<QByteArray>("display");
        QTest::addColumn<bool>("x11");
        QTest::newRow("Gaming Mode") << QByteArray("gamescope-0") << QByteArray("1") << QByteArray(":0") << true;
        QTest::newRow("desktop, from Steam") << QByteArray() << QByteArray("1") << QByteArray(":0") << true;
        QTest::newRow("desktop, Steam Input off") << QByteArray() << QByteArray("0") << QByteArray(":0") << false;
        QTest::newRow("desktop, no X11") << QByteArray() << QByteArray("1") << QByteArray() << false;
        QTest::newRow("desktop, not from Steam") << QByteArray() << QByteArray() << QByteArray(":0") << false;
    }
    void steamGetsAnX11Window()
    {
        const QList<QPair<const char *, const char *>> names{{"GAMESCOPE_WAYLAND_DISPLAY", "gamescope"},
                                                             {"SDL_GAMECONTROLLER_ALLOW_STEAM_VIRTUAL_GAMEPAD", "steamInput"},
                                                             {"DISPLAY", "display"}};
        QHash<const char *, QByteArray> before;
        for (const auto &[name, column] : names) {
            before.insert(name, qgetenv(name));
            const QByteArray value = *static_cast<QByteArray *>(QTest::qData(column, QMetaType::QByteArray));
            value.isEmpty() ? qunsetenv(name) : qputenv(name, value);
        }
        const bool got = InputMapping::steamNeedsX11();
        for (auto it = before.cbegin(); it != before.cend(); ++it)
            it->isEmpty() ? qunsetenv(it.key()) : qputenv(it.key(), *it);
        QFETCH(bool, x11);
        QCOMPARE(got, x11);
    }

    // 0x0f: everyone. 5: an amplifier, not the TV.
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
        QCOMPARE(stickKey(kStickThreshold, 0, Qt::Key_Left, Qt::Key_Right), 0);
        QCOMPARE(stickKey(kStickThreshold + 1, 0, Qt::Key_Left, Qt::Key_Right), int(Qt::Key_Right));
        QCOMPARE(stickKey(-kStickThreshold - 1, 0, Qt::Key_Left, Qt::Key_Right), int(Qt::Key_Left));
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

    void keyAtTheEndBringsTheFocusBack()
    {
        FocusFollow follow;
        ScrollView view;
        QVERIFY(view.open());
        view.list->setProperty("bottomMargin", 40);
        view.focus(499);
        view.flickDown();
        view.send(Qt::ScrollEnd);
        QTRY_VERIFY(!view.moving());
        QVERIFY(!view.inRange());
        QTest::qWait(300);
        QVERIFY(!view.inRange()); // a scroll alone moves freely
        QTest::keyClick(&view.window, Qt::Key_Down);
        QTRY_VERIFY(view.inRange());
        QCOMPARE(view.list->property("currentIndex").toInt(), 499);
    }

    void everyKindOfListShowsItsFocus_data()
    {
        QTest::addColumn<bool>("across");
        QTest::addColumn<int>("range");
        QTest::addColumn<int>("shown"); // the last item's place in the view
        QTest::newRow("sideways row") << true << 1 << 320;
        QTest::newRow("sideways row without a range") << true << 0 << 360;
        QTest::newRow("list without a range") << false << 0 << 360;
    }
    void everyKindOfListShowsItsFocus()
    {
        QFETCH(bool, across);
        QFETCH(int, range);
        QFETCH(int, shown);
        FocusFollow follow;
        ScrollView view;
        QVERIFY(view.open());
        view.list->setProperty("orientation", across ? 1 : 2);
        view.list->setProperty("highlightRangeMode", range);
        view.list->setProperty(across ? "rightMargin" : "bottomMargin", 40);
        view.list->forceActiveFocus();
        view.list->setProperty("currentIndex", 499);
        QTest::qWait(300);
        const char *content = across ? "contentX" : "contentY";
        view.list->setProperty(content, view.list->property(content).toReal() - 1000);
        QTest::keyClick(&view.window, across ? Qt::Key_Right : Qt::Key_Down);
        const auto at = [&]() {
            const auto *item = qvariant_cast<QQuickItem *>(view.list->property("currentItem"));
            return qRound((across ? item->x() : item->y()) - view.list->property(content).toReal());
        };
        QTRY_COMPARE(at(), shown);
    }

    void keyStopsTheGlide()
    {
        TouchpadGlide glide;
        FocusFollow follow;
        ScrollView view;
        QVERIFY(view.open());
        view.focus(250);
        view.flickDown();
        view.send(Qt::ScrollEnd);
        QTest::qWait(40);
        QVERIFY(view.moving());
        QTest::keyClick(&view.window, Qt::Key_Down);
        QTest::keyClick(&view.window, Qt::Key_Down);
        QTRY_VERIFY(view.inRange());
        QCOMPARE(view.list->property("currentIndex").toInt(), 252);
        QVERIFY(!view.moving());
        QTest::qWait(300);
        QVERIFY(view.inRange());
    }

    void keyWithFingersOnTheTouchpad()
    {
        FocusFollow follow;
        ScrollView view;
        QVERIFY(view.open());
        view.focus(250);
        view.flickDown();
        QTest::keyClick(&view.window, Qt::Key_Down);
        QTRY_VERIFY(view.inRange());
        view.send(Qt::ScrollEnd);
    }

    void scrollAfterAKeyWins()
    {
        FocusFollow follow;
        ScrollView view;
        QVERIFY(view.open());
        view.focus(250);
        view.flickDown();
        view.send(Qt::ScrollEnd);
        QTest::keyClick(&view.window, Qt::Key_Down);
        view.flickDown();
        view.flickDown();
        view.send(Qt::ScrollEnd);
        const qreal there = view.y();
        QTest::qWait(600);
        QCOMPARE(view.y(), there);
    }

    void keyLeavesAFocusInViewAlone()
    {
        FocusFollow follow;
        ScrollView view;
        QVERIFY(view.open());
        view.focus(250);
        const qreal there = view.y();
        QTest::keyClick(&view.window, Qt::Key_Right);
        QTest::qWait(300);
        QCOMPARE(view.y(), there);
    }

    void focusComingInIsBroughtIntoView()
    {
        FocusFollow follow;
        ScrollView view;
        QVERIFY(view.open());
        view.focus(250);
        FocusGiver other(view.window.contentItem());
        other.to = view.list;
        other.forceActiveFocus();
        view.flickDown();
        view.send(Qt::ScrollEnd);
        QVERIFY(!view.inRange());
        QTest::keyClick(&view.window, Qt::Key_Down);
        QVERIFY(view.list->hasActiveFocus());
        QTRY_VERIFY(view.inRange());
        QCOMPARE(view.list->property("currentIndex").toInt(), 250);
    }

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

        m_keys->press(Qt::Key_Down, false, "gamepad", "pad");
        m_keys->release(Qt::Key_Down, "pad");
        QCOMPARE(m_keys->mouseActive(), false);
    }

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
        m_keys->press(Qt::Key_Up, false, "gamepad", "pad");
        m_keys->press(Qt::Key_Up, false, "gamepad", "stick");
        m_keys->release(Qt::Key_Up, "pad");
        QCOMPARE(drain(), (QList<QPair<int, bool>>{{Qt::Key_Up, true}}));
        m_keys->release(Qt::Key_Up, "pad");
        QCOMPARE(drain(), (QList<QPair<int, bool>>{}));
        m_keys->release(Qt::Key_Up, "stick");
        QCOMPARE(drain(), (QList<QPair<int, bool>>{{Qt::Key_Up, false}}));
    }

    void releaseAllOnlyOwnKeys()
    {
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
        QCOMPARE(m_win->repeats, after);
    }

    void keyboardDuplicateDropped()
    {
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

    void screenSaverTakesTheFirstPress()
    {
        QSignalSpy pressed(m_keys, &KeyInjector::keyPressed);
        const QList<QPair<int, bool>> none;
        m_keys->setAsleep(true);
        QKeyEvent held(QEvent::KeyPress, Qt::Key_Down, Qt::NoModifier, 116, 0, 0, QString(), true);
        QCoreApplication::sendEvent(m_win, &held);
        QVERIFY(m_keys->asleep());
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
        m_keys->press(Qt::Key_Down, false, "gamepad", "pad");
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
        m_keys->consumeHeld();
        QKeyEvent rep(QEvent::KeyPress, Qt::Key_Space, Qt::NoModifier, 65, 0, 0, QStringLiteral(" "), true);
        QCoreApplication::sendEvent(m_win, &rep);
        QKeyEvent rep2(QEvent::KeyPress, Qt::Key_Space, Qt::NoModifier, 65, 0, 0, QStringLiteral(" "), false);
        QCoreApplication::sendEvent(m_win, &rep2);
        QCOMPARE(drain(), (QList<QPair<int, bool>>{}));
        QKeyEvent up(QEvent::KeyRelease, Qt::Key_Space, Qt::NoModifier, 65, 0, 0, QStringLiteral(" "), false);
        QCoreApplication::sendEvent(m_win, &up);
        QKeyEvent again(QEvent::KeyPress, Qt::Key_Space, Qt::NoModifier, 65, 0, 0, QStringLiteral(" "), false);
        QCoreApplication::sendEvent(m_win, &again);
        QVERIFY(!drain().isEmpty());
        QKeyEvent up2(QEvent::KeyRelease, Qt::Key_Space, Qt::NoModifier, 65, 0, 0, QStringLiteral(" "), false);
        QCoreApplication::sendEvent(m_win, &up2);
        m_win->repeats = 0;
    }

    // An unknown step is logged each time it runs.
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
