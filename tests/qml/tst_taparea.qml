import QtQuick
import QtTest
import AppUnderTest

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
        app.hoverAll = false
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
