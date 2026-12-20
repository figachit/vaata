import QtQuick
import QtTest
import KinazalaUnderTest

// The one state resolver under Button, KeyCap and FieldAction.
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
        compare(p.look, "hover")   // a pinned state wins over everything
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
        compare(p.look, "focus")        // by keys: the full look
        keyInjector.mouseActive = true
        compare(p.look, "clickFocus")   // by a click or tap: a faint one
    }

    // Colour roles, named as Material 3: the names the screens use are the same colours.
    function test_rolesAreTheColoursTheScreensUse() {
        verify(Qt.colorEqual(Theme.surfaceContainerLow, Theme.surface))
        verify(Qt.colorEqual(Theme.surfaceContainerHigh, Theme.surfaceHi))
        verify(Qt.colorEqual(Theme.surfaceInk, Theme.text))
        verify(Qt.colorEqual(Theme.surfaceInkVariant, Theme.textDim))
        verify(Qt.colorEqual(Theme.outline, Theme.hairline))
        verify(Qt.colorEqual(Theme.primary, Theme.accent))
        verify(Qt.colorEqual(Theme.primaryInk, Theme.accentText))
        verify(Qt.colorEqual(Theme.error, Theme.danger))
        verify(!Qt.colorEqual(Theme.surfaceContainerHighest, Theme.surfaceContainerHigh), "a step above High")
    }
    // State layers: a share of the content colour over the container, by look. Focus is the white pill, not a layer.
    function test_stateOpacityByLook() {
        compare(Theme.stateOpacity("rest"), 0)
        compare(Theme.stateOpacity("hover"), 0.08)
        compare(Theme.stateOpacity("pressed"), 0.10)
        compare(Theme.stateOpacity("pointerPressed"), 0.10)
        compare(Theme.stateOpacity("dragged"), 0.16)
        compare(Theme.stateOpacity("clickFocus"), 0.10)   // Material's focus layer: the faint focus a click leaves
        compare(Theme.stateOpacity("focus"), 0)
        compare(Theme.stateOpacity("disabled"), 0)
    }
    function test_layeredIsTheBaseAtRestAndATintOtherwise() {
        const base = Theme.surfaceContainerHigh
        verify(Qt.colorEqual(Theme.layered(base, Theme.surfaceInk, "rest"), base))
        const hover = Theme.layered(base, Theme.surfaceInk, "hover"), pressed = Theme.layered(base, Theme.surfaceInk, "pressed")
        verify(hover.hslLightness > base.hslLightness, "hover lifts")
        verify(pressed.hslLightness > hover.hslLightness, "pressed lifts more")
        // Over nothing, the layer is the content colour at the state's opacity.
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
