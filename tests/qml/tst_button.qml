import QtQuick
import QtTest
import KinazalaUnderTest

// Button: activation by click, Return, Enter and Space, the focus look per input, hover through the real pointer, and
// what a screen reader hears.
TestCase {
    id: tc
    name: "Button"
    width: 400
    height: 200
    visible: true
    when: windowShown

    Component { id: buttonComp; Button {} }
    Component { id: spyComp; SignalSpy {} }

    property var btn: null
    property var acts: null
    function make(props) {
        btn = createTemporaryObject(buttonComp, tc, props || { text: "Play" })
        acts = createTemporaryObject(spyComp, tc, { target: btn, signalName: "activated" })
        btn.forceActiveFocus()
        return btn
    }
    function spy(signalName) { return createTemporaryObject(spyComp, tc, { target: btn, signalName: signalName }) }
    function init() {
        keyInjector.mouseActive = false
        app.hoverAll = true
    }

    function test_clickActivates() {
        make()
        other.forceActiveFocus()
        mouseClick(btn)
        compare(acts.count, 1)
        verify(btn.activeFocus, "a click gives the button the focus, so the controller goes on from it")
    }

    function test_returnEnterSpaceActivate() {
        make()
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Enter)
        keyClick(Qt.Key_Space)
        compare(acts.count, 3)
    }

    function test_repeatsDoNot() {
        make()
        btn.keyDown({ key: Qt.Key_Return, isAutoRepeat: false, accepted: false })
        btn.keyDown({ key: Qt.Key_Return, isAutoRepeat: true, accepted: false })
        btn.keyDown({ key: Qt.Key_Return, isAutoRepeat: true, accepted: false })
        compare(acts.count, 1)
        // Space held down: one press, however long.
        keyPress(Qt.Key_Space)
        keyPress(Qt.Key_Space)
        keyPress(Qt.Key_Space)
        keyRelease(Qt.Key_Space)
        compare(acts.count, 2)
    }

    // A held Space arrives as press, then release and press pairs marked as repeats, then the release: one activation.
    function test_heldSpaceActsOnce() {
        make()
        keySender.send(Qt.Key_Space, true, false)
        for (var i = 0; i < 3; ++i) {
            keySender.send(Qt.Key_Space, false, true)
            keySender.send(Qt.Key_Space, true, true)
        }
        keySender.send(Qt.Key_Space, false, false)
        compare(acts.count, 1)
    }

    function test_holdKeysReportPressAndRelease() {
        make({ text: "Back", holdKeys: true })
        var held = spy("keyHeld")
        var released = spy("keyReleased")
        keyPress(Qt.Key_Return)
        btn.keyDown({ key: Qt.Key_Return, isAutoRepeat: true, accepted: false })
        keyRelease(Qt.Key_Return)
        compare(held.count, 2)
        compare(held.signalArguments[0][0], false)
        compare(held.signalArguments[1][0], true)
        compare(released.count, 1)
        compare(acts.count, 0)
    }

    // A button that acts while held (Hold to delete) takes Space as it takes Enter.
    function test_holdKeysTakeSpace() {
        make({ text: "Hold to delete", holdKeys: true })
        var held = spy("keyHeld")
        var released = spy("keyReleased")
        keySender.send(Qt.Key_Space, true, false)
        keySender.send(Qt.Key_Space, false, true)
        keySender.send(Qt.Key_Space, true, true)
        compare(released.count, 0, "a repeat's release is not the end of the hold")
        keySender.send(Qt.Key_Space, false, false)
        compare(held.count, 2)
        compare(held.signalArguments[0][0], false)
        compare(held.signalArguments[1][0], true)
        compare(released.count, 1)
        compare(acts.count, 0)
    }

    function test_focusLookFollowsInput() {
        make()
        verify(btn.keyLit, "focused by keys: the full look")
        keyInjector.mouseActive = true
        verify(!btn.keyLit, "after a click or tap: the faint look")
        verify(btn.activeFocus)
        keyInjector.mouseActive = false
        verify(btn.keyLit)
    }

    function test_hoverFollowsTheRealPointer() {
        make()
        app.hoverAll = false
        mouseMove(btn, btn.width / 2, btn.height / 2)
        verify(btn.hovered)
        verify(!btn.hoverLook, "Qt's hover alone is not enough: a tap on the Deck leaves it on")
        mouseMove(other, 2, 2)
        app.hoverAll = true
        mouseMove(btn, btn.width / 2, btn.height / 2)
        verify(btn.hoverLook)
    }

    // The round Search and Settings buttons show their label under the pointer, as they do when focused.
    function test_subtleButtonOpensUnderThePointer() {
        make({ text: "Search", subtle: true })
        other.forceActiveFocus()
        keyInjector.mouseActive = true
        mouseMove(other, 2, 2)
        verify(btn.collapsed)
        mouseMove(btn, btn.width / 2, btn.height / 2)
        verify(btn.hoverLook)
        verify(!btn.collapsed)
        mouseMove(other, 2, 2)
        verify(btn.collapsed)
    }

    function test_accessibleName() {
        make({ text: "Play" })
        compare(btn.Accessible.name, "Play")
        compare(btn.Accessible.role, Accessible.Button)
        make({ tip: "Search" })
        compare(btn.Accessible.name, "Search")
        make({ accessibleName: "Close" })
        compare(btn.Accessible.name, "Close")
    }

    function test_disabledDoesNothing() {
        make({ text: "Play", enabled: false })
        mouseClick(btn)
        keyClick(Qt.Key_Space)
        compare(acts.count, 0)
    }

    Item { id: other; x: 300; width: 10; height: 10; focus: true }
}
