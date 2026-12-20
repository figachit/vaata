import QtQuick
import QtTest
import KinazalaUnderTest

// The controls inside a Settings row: Switch and Stepper (‹ value ›). None of
// them takes the focus (the row keeps it, for the controller); each says what it is to a screen reader.
TestCase {
    id: tc
    name: "RowControls"
    width: 600
    height: 300
    visible: true
    when: windowShown

    Component { id: spyComp; SignalSpy {} }
    Component { id: switchComp; Switch { accessibleName: "Night mode" } }
    Component { id: stepperComp; Stepper { value: "Large"; accessibleName: "Text size" } }
    Item { id: holder; width: 10; height: 10; focus: true }

    function init() {
        keyInjector.mouseActive = false
        app.hoverAll = true
        holder.forceActiveFocus()
    }
    function spy(target, signalName) { return createTemporaryObject(spyComp, tc, { target: target, signalName: signalName }) }

    function test_switchClickDoesNotFlipItself() {
        var sw = createTemporaryObject(switchComp, tc, { checked: false })
        var clicks = spy(sw, "clicked")
        mouseClick(sw)
        compare(clicks.count, 1)
        verify(!sw.checked, "the setting decides: the switch shows what the binding says")
    }

    function test_switchTakesNoFocus() {
        var sw = createTemporaryObject(switchComp, tc)
        mouseClick(sw)
        verify(!sw.activeFocus)
        verify(holder.activeFocus)
    }

    function test_switchAccessible() {
        var sw = createTemporaryObject(switchComp, tc, { checked: true })
        compare(sw.Accessible.name, "Night mode")
        compare(sw.Accessible.role, Accessible.CheckBox)
        verify(sw.Accessible.checkable)
        verify(sw.Accessible.checked)
    }

    // Every state looks different, on and off; disabled fades the whole switch.
    function test_switchStates() {
        for (const on of [false, true]) {
            const seen = []
            for (const st of ["rest", "hover", "pressed"]) {
                const sw = createTemporaryObject(switchComp, tc, { checked: on, previewState: st })
                compare(sw.look, st)
                for (const c of seen) verify(!Qt.colorEqual(c, sw.trackColor), (on ? "on " : "off ") + st + " has its own track")
                seen.push(sw.trackColor)
            }
            const off = createTemporaryObject(switchComp, tc, { checked: on, enabled: false })
            compare(off.look, "disabled")
            verify(off.indicator.opacity < 0.5)
        }
    }
    function test_switchLookFollowsInput() {
        const sw = createTemporaryObject(switchComp, tc)
        compare(sw.look, "rest")
        mousePress(sw)
        compare(sw.look, "pressed")
        mouseRelease(sw)
    }

    function test_stepperSegments() {
        var st = createTemporaryObject(stepperComp, tc)
        var steps = spy(st, "step")
        mouseClick(st.previous)
        mouseClick(st.next)
        compare(steps.count, 2)
        compare(steps.signalArguments[0][0], -1)
        compare(steps.signalArguments[1][0], 1)
        mousePress(st.next)
        verify(st.next.pressed)
        mouseRelease(st.next)
        verify(holder.activeFocus, "the row keeps the focus")
    }

    function test_stepperAccessible() {
        var st = createTemporaryObject(stepperComp, tc)
        compare(st.Accessible.role, Accessible.SpinBox)
        compare(st.Accessible.name, "Text size")
        compare(st.Accessible.description, "Large")
        compare(st.previous.Accessible.name, "Previous")
        compare(st.next.Accessible.name, "Next")
    }

    function test_hoverNeedsTheRealPointer() {
        var st = createTemporaryObject(stepperComp, tc, { y: 100 })
        app.hoverAll = false
        mouseMove(st.next, 5, 5)
        verify(!st.next.hoverLook)
        mouseMove(holder, 2, 2)
        app.hoverAll = true
        mouseMove(st.next, 5, 5)
        verify(st.next.hoverLook)
    }

    // At the end of a range that does not wrap, that segment is dimmed and does nothing.
    function test_stepperLimits() {
        const st = createTemporaryObject(stepComp, tc, { canPrevious: false })
        const seen = []
        st.step.connect(function(d) { seen.push(d) })
        verify(!st.previous.enabled)
        compare(st.previous.opacity, 0.38)
        mouseClick(st.previous)
        compare(seen, [])
        mouseClick(st.next)
        compare(seen, [1])
        st.canPrevious = true
        verify(st.previous.enabled)
        compare(st.previous.opacity, 1)
    }
    Component { id: stepComp; Stepper { value: "10 s" } }
}
