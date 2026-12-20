import QtQuick
import QtTest
import KinazalaUnderTest

// TapArea: the mouse side of a tile or row that draws its own look. It clicks, shows the hand cursor, and says when the
// real pointer is over it (Qt's hover alone stays on after a tap on the Deck).
TestCase {
    id: tc
    name: "TapArea"
    width: 200
    height: 200
    visible: true
    when: windowShown

    Component { id: areaComp; TapArea { width: 100; height: 100 } }
    Component { id: spyComp; SignalSpy {} }
    function cleanup() { app.hoverAll = true }

    function test_hoveringNeedsTheRealPointer() {
        const a = createTemporaryObject(areaComp, tc)
        compare(a.cursorShape, Qt.PointingHandCursor)
        mouseMove(a, 50, 50)
        tryCompare(a, "hovering", true)
        mouseMove(tc, 150, 150)
        tryCompare(a, "hovering", false)
        app.hoverAll = false   // the pointer is elsewhere (a tap left Qt's hover on)
        mouseMove(a, 50, 50)
        tryVerify(function() { return a.containsMouse })
        compare(a.hovering, false)
    }
    function test_clicks() {
        const a = createTemporaryObject(areaComp, tc)
        const s = createTemporaryObject(spyComp, tc, { target: a, signalName: "clicked" })
        mouseClick(a)
        compare(s.count, 1)
    }
}
