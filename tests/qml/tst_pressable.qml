import QtQuick
import QtTest
import AppUnderTest

TestCase {
    id: tc
    name: "Pressable"
    width: 200
    height: 100
    visible: true
    when: windowShown

    Component { id: comp; Pressable { width: 80; height: 40; focusPolicy: Qt.NoFocus } }
    Item { id: other; x: 150; y: 60; width: 40; height: 30 }

    function init() { app.hoverAll = true; keyInjector.mouseActive = false }

    function test_order() {
        const p = createTemporaryObject(comp, tc)
        compare(p.look, "rest")
        p.selected = true
        compare(p.look, "focus")
        p.keyHeldDown = true
        compare(p.look, "pressed")
        p.enabled = false
        compare(p.look, "disabled")
        p.previewState = "hover"
        compare(p.look, "hover")
    }
    function test_pointerPressAndHover() {
        const p = createTemporaryObject(comp, tc)
        mouseMove(other, 2, 2)
        mouseMove(p, 40, 20)
        compare(p.look, "hover")
        mousePress(p, 40, 20)
        compare(p.look, "pointerPressed")
        verify(p.isPressed)
        mouseRelease(p, 40, 20)
        mouseMove(other, 2, 2)
        compare(p.look, "rest")
    }
    function test_clickFocusIsFaint() {
        const p = createTemporaryObject(comp, tc)
        p.forceActiveFocus()
        compare(p.look, "focus")
        keyInjector.mouseActive = true
        compare(p.look, "clickFocus")
    }

    function test_layeredIsTheBaseAtRestAndATintOtherwise() {
        const base = Theme.surfaceContainerHigh
        verify(Qt.colorEqual(Theme.layered(base, Theme.surfaceInk, "rest"), base))
        const hover = Theme.layered(base, Theme.surfaceInk, "hover"), pressed = Theme.layered(base, Theme.surfaceInk, "pressed")
        verify(hover.hslLightness > base.hslLightness, "hover lifts")
        verify(pressed.hslLightness > hover.hslLightness, "pressed lifts more")
        fuzzyCompare(Theme.layered("transparent", Theme.surfaceInk, "hover").a, 0.08, 0.01)
    }
    function test_aPressableReportsItsLayer() {
        const p = createTemporaryObject(comp, tc)
        compare(p.stateLayer, 0)
        p.previewState = "hover"
        compare(p.stateLayer, 0.08)
        p.previewState = "pressed"
        compare(p.stateLayer, 0.10)
    }
}
