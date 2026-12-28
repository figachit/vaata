import QtQuick
import QtTest
import AppUnderTest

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

    // The focus ring in red, so any of it that shows is counted.
    Component { id: bothComp; Rectangle { width: 140; height: 140; color: "black"; property alias ring: r
            Item { x: 20; y: 20; width: 100; height: 100
                FocusRing { border.color: "#FF0000" }
                HoldRing { id: r } } } }
    function test_itCoversTheFocusRing_data() { return [{ tag: "Deck", scale: 1 }, { tag: "TV", scale: 1.5 }, { tag: "largest", scale: 2 }] }
    function test_itCoversTheFocusRing(d) {
        const was = Theme.scale
        Theme.scale = d.scale
        const host = createTemporaryObject(bothComp, tc)
        host.ring.progress = 1
        const img = grabImage(host)
        Theme.scale = was
        let left = 0
        for (let i = 0; i < 140; ++i)
            for (const at of [[i, 70], [70, i]])
                if (img.red(at[0], at[1]) > 90 && img.green(at[0], at[1]) < 60) ++left
        compare(left, 0, "pixels of the focus ring still show")
    }

    function test_delayIsLessThanTheHold() {
        verify(Theme.mouseRingDelay < Theme.holdTime)
    }
}
