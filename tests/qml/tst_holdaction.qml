import QtQuick
import QtTest
import KinazalaUnderTest

// HoldAction tells a tap of A / Enter from a hold, and ends the hold when its item loses focus.
TestCase {
    id: tc
    name: "HoldAction"
    width: 200
    height: 100
    visible: true
    when: windowShown

    Item { id: focusItem; width: 10; height: 10; focus: true }
    Item { id: other; x: 20; width: 10; height: 10 }
    Component { id: holdComp; HoldAction { scope: focusItem } }

    // A key event as a Keys handler gets it.
    function ev(key, auto) { return { key: key, isAutoRepeat: !!auto, accepted: false } }
    property var hold: null
    property var taps: null
    property var helds: null
    function init() {
        sounds.reset()
        focusItem.forceActiveFocus()
        hold = createTemporaryObject(holdComp, tc)
        taps = createTemporaryObject(spyComp, tc, { target: hold, signalName: "tap" })
        helds = createTemporaryObject(spyComp, tc, { target: hold, signalName: "held" })
    }
    Component { id: spyComp; SignalSpy {} }

    function test_quickReleaseIsATap() {
        var e = ev(Qt.Key_Return)
        hold.pressed(e)
        verify(e.accepted)
        verify(hold.down)
        verify(hold.running)
        verify(app.holdKeyAt > 0, "A's click is held back while the press is decided")
        hold.released(ev(Qt.Key_Return))
        compare(taps.count, 1)
        compare(helds.count, 0)
        verify(!hold.down)
        verify(!hold.running)
        compare(sounds.played, ["activate"])
    }

    function test_holdingPastTheIntervalIsAHold() {
        hold.pressed(ev(Qt.Key_Return))
        helds.wait(Theme.holdTime + 1000)
        compare(helds.count, 1)
        verify(!hold.down)
        compare(sounds.played, ["hold"])
        hold.released(ev(Qt.Key_Return))
        compare(taps.count, 0, "letting go after the hold is not a tap")
    }

    function test_autoRepeatIsIgnored() {
        var e = ev(Qt.Key_Return, true)
        hold.pressed(e)
        verify(e.accepted, "swallowed, so it reaches nothing else")
        verify(!hold.down)
        verify(!hold.running)

        hold.pressed(ev(Qt.Key_Return))
        hold.released(ev(Qt.Key_Return, true))
        verify(hold.down, "a repeat of the release does not end the hold")
        compare(taps.count, 0)
    }

    function test_aSecondPressDoesNotRestartTheHold() {
        hold.pressed(ev(Qt.Key_Return))
        wait(Theme.holdTime / 2)
        hold.pressed(ev(Qt.Key_Return))
        helds.wait(Theme.holdTime)
        compare(helds.count, 1, "still counted from the first press")
    }

    function test_onlyReturnAndEnterEndTheHold() {
        hold.pressed(ev(Qt.Key_Return))
        hold.keyReleased(ev(Qt.Key_Space))
        verify(hold.down)
        hold.keyReleased(ev(Qt.Key_Enter))
        compare(taps.count, 1)
        hold.pressed(ev(Qt.Key_Return))
        hold.keyReleased(ev(Qt.Key_Return))
        compare(taps.count, 2)
    }

    function test_releaseWithoutPressDoesNothing() {
        var e = ev(Qt.Key_Return)
        hold.released(e)
        verify(!e.accepted)
        compare(taps.count, 0)
    }

    function test_losingFocusCancelsTheHold() {
        hold.pressed(ev(Qt.Key_Return))
        other.forceActiveFocus()
        verify(!focusItem.activeFocus)
        verify(!hold.down)
        verify(!hold.running)
        wait(Theme.holdTime + 200)
        compare(helds.count, 0, "a menu must not open for an item focus has left")
    }
}
