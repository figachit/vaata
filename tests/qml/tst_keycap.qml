import QtQuick
import QtTest
import KinazalaUnderTest

// One key of the on-screen keyboard, in every state: rest, hover (the real pointer only), pressed, focused (the key the
// D-pad is on), and "on" (Shift while it is active), which sits on top of the others.
TestCase {
    id: tc
    name: "KeyCap"
    width: 400
    height: 200
    visible: true
    when: windowShown

    Component { id: keyComp; KeyCap { label: "a"; width: 100; height: 60 } }
    Item { id: other; x: 300; y: 100; width: 50; height: 50 }

    function init() { app.hoverAll = true; keyInjector.mouseActive = false }
    function colorOf(props) {
        const k = createTemporaryObject(keyComp, tc, props)
        return { look: k.look, fill: Qt.rgba(k.fill.r, k.fill.g, k.fill.b, k.fill.a), ink: k.ink, key: k }
    }
    function same(a, b) { return Qt.colorEqual(a, b) }

    function test_everyStateHasItsOwnFill() {
        const seen = []
        for (const st of ["rest", "hover", "pressed", "focus"]) {
            const r = colorOf({ previewState: st })
            compare(r.look, st)
            for (const c of seen) verify(!same(c, r.fill), st + " has its own fill")
            seen.push(r.fill)
        }
        const hover = colorOf({ previewState: "hover" }), pressed = colorOf({ previewState: "pressed" })
        verify(hover.fill.a > colorOf({ previewState: "rest" }).fill.a, "hover is firmer than rest")
        verify(pressed.fill.a > hover.fill.a, "pressed firmer than hover")
    }

    function test_focusIsTheWhiteKeyWithDarkInk() {
        const r = colorOf({ cur: true })
        compare(r.look, "focus")
        verify(same(r.fill, Theme.text))
        verify(same(r.ink, Theme.bg))
    }

    function test_onIsTheCheckedWashAndKeepsItsStates() {
        const rest = colorOf({ previewState: "rest" }), on = colorOf({ previewState: "rest", on: true })
        verify(on.fill.a > rest.fill.a, "Shift on reads clearly against a resting key")
        verify(!same(colorOf({ previewState: "hover", on: true }).fill, on.fill), "and still answers the pointer")
        verify(same(colorOf({ cur: true, on: true }).fill, Theme.text), "focused, on or off, is the same white key")
    }

    function test_hoverFollowsTheRealPointer() {
        const k = createTemporaryObject(keyComp, tc)
        app.hoverAll = false
        mouseMove(k, 50, 30)
        compare(k.look, "rest")   // Qt's hover alone is not enough: a tap on the Deck leaves it on
        mouseMove(other, 2, 2)
        app.hoverAll = true
        mouseMove(k, 50, 30)
        compare(k.look, "hover")
        mouseMove(other, 2, 2)
        compare(k.look, "rest")
    }

    function test_pressDipsAndClicks() {
        const k = createTemporaryObject(keyComp, tc)
        const clicks = createTemporaryObject(spyComp, tc, { target: k, signalName: "clicked" })
        mousePress(k, 50, 30)
        compare(k.look, "pointerPressed")
        tryVerify(function() { return k.scale < 1 })
        mouseRelease(k, 50, 30)
        compare(clicks.count, 1)
        tryCompare(k, "scale", 1)
    }
    Component { id: spyComp; SignalSpy {} }
}
