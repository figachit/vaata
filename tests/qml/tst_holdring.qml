import QtQuick
import QtTest
import KinazalaUnderTest

// The hold ring waits before it draws, so a tap or a click does not flash it; the mouse waits longer than keys. It
// still completes when the hold's action fires.
TestCase {
    id: tc
    name: "HoldRing"
    width: 300
    height: 200
    visible: true
    when: windowShown

    Component { id: ringComp; Item { width: 100; height: 100; property alias ring: r; HoldRing { id: r } } }

    function make(props) {
        const host = createTemporaryObject(ringComp, tc)
        for (const k in props) host.ring[k] = props[k]
        return host.ring
    }

    function test_keysWaitTheShortDelay() {
        const r = make({})
        r.active = true
        wait(60)
        compare(r.progress, 0)
        tryVerify(function() { return r.progress > 0 }, 1000)
    }

    function test_theMouseWaitsLonger() {
        const r = make({ delay: Theme.mouseRingDelay })
        r.active = true
        wait(Theme.ringDelay + 80)
        compare(r.progress, 0, "still nothing where a key's ring has started")
        tryVerify(function() { return r.progress > 0 }, 1000)
    }

    function test_aClickThatEndsEarlyShowsNothing() {
        const r = make({ delay: Theme.mouseRingDelay })
        r.active = true
        wait(Theme.ringDelay + 80)
        r.active = false
        wait(Theme.mouseRingDelay)
        compare(r.progress, 0)
        verify(!r.visible)
    }

    function test_delayIsLessThanTheHold() {
        verify(Theme.mouseRingDelay < Theme.holdTime)
    }
}
