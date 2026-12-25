import QtQuick
import QtTest
import AppUnderTest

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
    function test_revealLabelOpensUnderThePointer() {
        make({ text: "Search", revealLabel: true })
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

    // One look at a time: pressed by A or Return shows until the key is released, disabled wins over everything.
    function test_lookFollowsInput() {
        make()
        compare(btn.look, "focus")
        keyPress(Qt.Key_Return)
        compare(btn.look, "pressed")
        keyRelease(Qt.Key_Return)
        compare(btn.look, "focus")
        btn.enabled = false
        compare(btn.look, "disabled")
        make({ text: "Play", previewState: "hover" })
        compare(btn.look, "hover", "the gallery pins a state")
    }

    function test_busyIgnoresPresses() {
        make({ text: "Search", busy: true })
        keyClick(Qt.Key_Return)
        mouseClick(btn)
        compare(acts.count, 0)
    }

    // A tone's focused pill is its container colour, pressed a step darker; checked keeps its ring while focused.
    function test_toneColours() {
        make({ text: "Remove", tone: "danger" })
        tryCompare(btn.background, "color", Theme.dangerFill)
        make({ text: "Favorite", checkable: true, checked: true })
        tryCompare(btn.background, "color", Theme.text)   // checked and focused: the neutral white pill
        keyInjector.mouseActive = true
        compare(btn.fg, Theme.checkedText("neutral"), "checked, clicked: a white label on the white wash")
        keyInjector.mouseActive = false
        make({ text: "Remove", tone: "danger", checkable: true, checked: true })
        tryCompare(btn.background, "color", Theme.dangerFill)   // a checked danger button stays red
    }

    // A toggle whose icon has its own colour (Favorite) shows "on" with the icon only; it is still checked for a screen reader.
    function test_iconColourIsTheCheckedLook() {
        make({ text: "Favorite", checkable: true, checked: true, iconColor: Theme.danger })
        keyInjector.mouseActive = true
        verify(!btn.checkedLook)
        compare(btn.fg, Theme.text)
        verify(btn.checked)
        keyInjector.mouseActive = false
    }

    // Qt fades each channel on its own: from "transparent" (clear black) a white wash would pass through dark grey.
    function test_quietFadesWithoutDarkening() {
        make({ text: "Remove", quiet: true, previewState: "rest" })
        btn.previewState = "hover"
        wait(Theme.anim / 2)
        const mid = btn.background.color
        verify(mid.a > 0 && mid.a < Theme.fillStrong.a, "mid-fade, alpha " + mid.a)
        verify(mid.r > 0.95 && mid.g > 0.95 && mid.b > 0.95, "still white: " + mid)
    }

    // The busy arc exists only on a busy button, and rests while the button is hidden (an animation that runs unseen
    // keeps the window drawing).
    function test_busyArcOnlyTurnsWhileSeen() {
        make({ text: "Search" })
        btn.icon.name = "search"
        verify(!findChild(btn, "busyArc"))
        btn.busy = true
        const arc = findChild(btn, "busyArc")
        verify(arc)
        tryVerify(() => arc.rotation > 0)
        btn.visible = false
        wait(20)
        const at = arc.rotation
        wait(100)
        compare(arc.rotation, at)
    }

    // An icon colour too faint on the light focused pill is darkened until it reads.
    function test_iconColourReadsWhenFocused() {
        make({ text: "Watched", iconColor: Theme.good })
        verify(Theme.contrast(btn.iconTarget, Theme.text) >= 3)
    }

    Item { id: other; x: 300; width: 10; height: 10; focus: true }
}
