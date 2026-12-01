import QtQuick
import QtTest
import KinazalaUnderTest

// The controls inside a Settings row: Switch, Stepper (‹ value ›) and Segmented (a few options side by side). None of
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
    Component { id: segmentedComp; Segmented { options: ["Auto", "Handheld", "TV"]; currentIndex: 0; accessibleName: "Display" } }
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

    function test_segmentedChooses() {
        var sg = createTemporaryObject(segmentedComp, tc)
        var chosen = spy(sg, "chosen")
        mouseClick(sg.option(2))
        compare(chosen.count, 1)
        compare(chosen.signalArguments[0][0], 2)
        compare(sg.currentIndex, 0, "the setting decides which is lit")
        verify(holder.activeFocus)
    }

    function test_segmentedAccessible() {
        var sg = createTemporaryObject(segmentedComp, tc)
        compare(sg.Accessible.name, "Display")
        for (var i = 0; i < 3; ++i) {
            compare(sg.option(i).Accessible.role, Accessible.RadioButton)
            compare(sg.option(i).Accessible.checked, i === 0)
        }
        compare(sg.option(1).Accessible.name, "Handheld")
    }

    function test_hoverNeedsTheRealPointer() {
        var sg = createTemporaryObject(segmentedComp, tc)
        var st = createTemporaryObject(stepperComp, tc, { y: 100 })
        app.hoverAll = false
        mouseMove(sg.option(1), 5, 5)
        verify(!sg.option(1).hoverLook)
        mouseMove(st.next, 5, 5)
        verify(!st.next.hoverLook)
        mouseMove(holder, 2, 2)
        app.hoverAll = true
        mouseMove(st.next, 5, 5)
        verify(st.next.hoverLook)
    }
}
