import QtQuick
import QtTest
import KinazalaUnderTest

// CaretBlink: the text caret goes on and off while active, shows at once after wake(), and holds still with Reduce motion.
TestCase {
    id: tc
    name: "CaretBlink"

    Component { id: blinkComp; CaretBlink { interval: 40 } }
    function cleanup() { Theme.reduceMotion = false }

    function test_blinksWhileActive() {
        const b = createTemporaryObject(blinkComp, tc, { active: true })
        verify(b.lit)
        tryCompare(b, "lit", false)
        tryCompare(b, "lit", true)
    }
    function test_wakeShowsItAtOnce() {
        const b = createTemporaryObject(blinkComp, tc, { active: true })
        tryCompare(b, "lit", false)
        b.wake()
        verify(b.lit)
    }
    function test_litAgainWhenItStops() {
        const b = createTemporaryObject(blinkComp, tc, { active: true })
        tryCompare(b, "lit", false)
        b.active = false
        verify(b.lit)
    }
    function test_steadyWithReduceMotion() {
        Theme.reduceMotion = true
        const b = createTemporaryObject(blinkComp, tc, { active: true })
        wait(120)
        verify(b.lit)
    }
}
