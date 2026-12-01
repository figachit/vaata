import QtQuick
import QtTest
import KinazalaUnderTest

// Modal, the base of the dialogs, on Qt Quick Controls' popup: it opens over everything, takes the focus, gives it back
// to what opened it, closes on a backdrop click, and leaves B / Escape to each dialog.
TestCase {
    id: tc
    name: "Modal"
    width: 800
    height: 600
    visible: true
    when: windowShown

    Component { id: spyComp; SignalSpy {} }
    function spy(target, signalName) { return createTemporaryObject(spyComp, tc, { target: target, signalName: signalName }) }

    Button { id: opener; text: "Remove"; onActivated: dialog.shown = true }
    Modal {
        id: dialog
        accessibleName: "Remove this folder?"
        onShownChanged: if (shown) inner.forceActiveFocus()
        onDismissed: shown = false
        Button { id: inner; text: "Cancel"; x: 20; y: 20 }
    }

    Modal {
        id: selfFocused
        accessibleName: "Go to time"
        onShownChanged: if (shown) forceActiveFocus()
    }

    function init() {
        selfFocused.shown = false
        dialog.shown = false
        tryVerify(function() { return !dialog.visible })
        keyInjector.mouseActive = false
        opener.forceActiveFocus()
    }

    function test_opensAndTakesFocus() {
        dialog.shown = true
        tryVerify(function() { return dialog.visible && dialog.opened })
        verify(inner.activeFocus)
    }

    function test_focusReturnsToTheOpener() {
        dialog.shown = true
        tryVerify(function() { return dialog.opened })
        dialog.shown = false
        opener.forceActiveFocus()
        tryVerify(function() { return !dialog.visible })
        wait(50)
        verify(opener.activeFocus, "closing must not take the focus back from the item it went to")
    }

    function test_backdropClickDismisses() {
        var dismissed = spy(dialog, "dismissed")
        dialog.shown = true
        tryVerify(function() { return dialog.opened })
        mouseClick(tc, 5, 5)
        compare(dismissed.count, 1)
    }

    function test_cardClickDoesNot() {
        var dismissed = spy(dialog, "dismissed")
        dialog.shown = true
        tryVerify(function() { return dialog.opened })
        mouseClick(dialog.card, 5, dialog.card.height - 5)
        compare(dismissed.count, 0)
    }

    function test_escapeLeftToTheDialog() {
        var keys = spy(dialog, "keyPressed")
        dialog.shown = true
        tryVerify(function() { return dialog.opened })
        keyClick(Qt.Key_Escape)
        verify(dialog.shown, "Escape is the dialog's to handle")
        compare(keys.count, 1)
    }

    // A dialog that gives the focus to itself (Go to time) gets its keys.
    function test_selfFocusedDialogGetsKeys() {
        var keys = spy(selfFocused, "keyPressed")
        selfFocused.shown = true
        tryVerify(function() { return selfFocused.opened })
        keyClick(Qt.Key_Escape)
        compare(keys.count, 1)
    }

    // A key no dialog took goes to the app, as before: the edge sound, and hints after a few.
    function test_missedKeysReachTheApp() {
        app.resetMissed()
        dialog.shown = true
        tryVerify(function() { return dialog.opened })
        keyClick(Qt.Key_F5)
        compare(app.missed(), 1)
    }

    // A Space no item in the dialog took goes on as Enter; the dialog never sees it as a Space.
    function test_unusedSpaceGoesOnAsEnter() {
        keyInjector.spaced = []
        app.resetMissed()
        selfFocused.shown = true
        tryVerify(function() { return selfFocused.opened })
        var keys = spy(selfFocused, "keyPressed")
        keyPress(Qt.Key_Space)
        keyRelease(Qt.Key_Space)
        compare(keyInjector.spaced, ["press", "release"])
        compare(keys.count, 0)
        compare(app.missed(), 0)
    }

    // A Space a button takes stays the button's.
    function test_buttonKeepsItsSpace() {
        var acts = spy(inner, "activated")
        dialog.shown = true
        tryVerify(function() { return dialog.opened })
        keyInjector.spaced = []
        keyClick(Qt.Key_Space)
        compare(acts.count, 1)
        verify(keyInjector.spaced.indexOf("press") < 0)
    }

    function test_dialogAccessible() {
        dialog.shown = true
        tryVerify(function() { return dialog.opened })
        compare(dialog.contentItem.Accessible.role, Accessible.Dialog)
        compare(dialog.contentItem.Accessible.name, "Remove this folder?")
    }

    function test_heldKeysDoNotPressTheDialog() {
        var innerActs = spy(inner, "activated")
        // Return opens it on the press; its repeats reach the dialog's first button, which ignores them.
        keyPress(Qt.Key_Return)
        tryVerify(function() { return dialog.opened })
        verify(inner.activeFocus)
        inner.keyDown({ key: Qt.Key_Return, isAutoRepeat: true, accepted: false })
        keyRelease(Qt.Key_Return)
        compare(innerActs.count, 0)
        // Space opens it on the release, so nothing is left held for the dialog.
        dialog.shown = false
        tryVerify(function() { return !dialog.visible })
        opener.forceActiveFocus()
        keyPress(Qt.Key_Space)
        keyRelease(Qt.Key_Space)
        tryVerify(function() { return dialog.opened })
        compare(innerActs.count, 0)
    }
}
