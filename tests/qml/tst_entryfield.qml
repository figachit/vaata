import QtQuick
import QtTest
import KinazalaUnderTest

// The text of a search or Settings field: the caret and a selection, with the mouse (click, drag, double click) and with
// keys (Ctrl+A, Shift+arrows, typing over a selection).
TestCase {
    id: tc
    name: "EntryField"
    width: 800
    height: 300
    visible: true
    when: windowShown

    OnScreenKeyboard { id: kb; x: 10; y: 100; width: 700; height: 150; visible: false }
    EntryField { id: field; board: kb; x: 10; y: 20; width: 700; placeholder: "Search" }

    function init() {
        keyInjector.mouseActive = false
        kb.typing = false
        kb.selAnchor = -1
        kb.edit("hello big world", 15)
        kb.forceActiveFocus()
    }
    // A point on the field in the window, on the boundary before character `i` (a pixel in, so it rounds to it).
    function mouseXAt(i) { return field.mapToItem(tc, field.pointOfIndex(i) + 1, 0).x }
    function mouseY() { return field.mapToItem(tc, 0, field.height / 2).y }
    function clickAtIndex(i) { mouseClick(tc, mouseXAt(i), mouseY()) }

    // --- the model ---------------------------------------------------------------------------------------------
    function test_typingReplacesTheSelection() {
        kb.selectAll()
        verify(kb.hasSelection)
        kb.insert("x")
        compare(kb.text, "x")
        verify(!kb.hasSelection)
    }
    function test_backspaceDeletesTheSelection() {
        kb.selAnchor = 6; kb.cursor = 9
        kb.backspace()
        compare(kb.text, "hello  world")
        compare(kb.cursor, 6)
    }
    function test_deleteForwardDeletesTheSelection() {
        kb.selAnchor = 0; kb.cursor = 6
        kb.deleteForward()
        compare(kb.text, "big world")
    }
    function test_movingTheCaretDropsTheSelection() {
        kb.selectAll()
        kb.moveCursor(-1)
        verify(!kb.hasSelection)
    }
    function test_selectWord() {
        kb.selectWordAt(7)
        compare(kb.selStart, 6)
        compare(kb.selEnd, 9)
    }
    function test_pasteReplacesTheSelection() {
        kb.selAnchor = 0; kb.cursor = 5
        kb.insert("bye")
        compare(kb.text, "bye big world")
    }
    function test_ctrlAAndShiftArrows() {
        kb.typing = true
        keyClick(Qt.Key_A, Qt.ControlModifier)
        verify(kb.hasSelection)
        compare(kb.selStart, 0)
        compare(kb.selEnd, 15)
        keyClick(Qt.Key_Home)
        verify(!kb.hasSelection)
        compare(kb.cursor, 0)
        keyClick(Qt.Key_Right, Qt.ShiftModifier)
        keyClick(Qt.Key_Right, Qt.ShiftModifier)
        compare(kb.selStart, 0)
        compare(kb.selEnd, 2)
    }
    function test_newTextFromOutsideDropsTheSelection() {
        kb.selectAll()
        kb.text = "other"
        verify(!kb.hasSelection)
    }

    // --- the mouse ---------------------------------------------------------------------------------------------
    function test_clickPutsTheCaretThere() {
        clickAtIndex(5)
        compare(kb.cursor, 5)
        verify(!kb.hasSelection)
        verify(kb.activeFocus)
    }
    function test_clickBeforeAndAfterTheText() {
        clickAtIndex(0)
        compare(kb.cursor, 0)
        mouseClick(tc, field.mapToItem(tc, field.width - 80, 0).x, mouseY())
        compare(kb.cursor, kb.text.length)
    }
    function test_dragSelects() {
        var y = mouseY(), x0 = mouseXAt(2), x1 = mouseXAt(9)
        mousePress(tc, x0, y)
        mouseMove(tc, (x0 + x1) / 2, y)
        mouseMove(tc, x1, y)
        mouseRelease(tc, x1, y)
        verify(kb.hasSelection)
        compare(kb.selStart, 2)
        compare(kb.selEnd, 9)
    }
    function test_dragBackwardsSelects() {
        var y = mouseY(), x0 = mouseXAt(9), x1 = mouseXAt(2)
        mousePress(tc, x0, y)
        mouseMove(tc, x1, y)
        mouseRelease(tc, x1, y)
        compare(kb.selStart, 2)
        compare(kb.selEnd, 9)
    }
    function test_doubleClickSelectsAWord() {
        mouseDoubleClickSequence(tc, mouseXAt(7), mouseY())
        compare(kb.selStart, 6)
        compare(kb.selEnd, 9)
    }
    function test_typingAfterASelectionByMouse() {
        mouseDoubleClickSequence(tc, mouseXAt(7), mouseY())
        keyClick(Qt.Key_Z)
        compare(kb.text, "hello z world")
    }

    // --- the look ----------------------------------------------------------------------------------------------

    function test_everyStateHasItsOwnLook() {
        field.previewState = ""
        const lifts = {}
        for (const st of ["rest", "hover", "focus", "typing", "disabled"]) {
            field.previewState = st
            compare(field.look, st)
            lifts[st] = field.lift
        }
        verify(lifts.rest < lifts.hover, "hover lifts the field a little")
        verify(lifts.hover < lifts.focus, "focus lifts it a notch more")
        compare(lifts.typing, 0, "with the keys shown the focused key is the cue, not the field")
        field.previewState = "disabled"
        verify(field.dim < 0.5, "disabled fades the whole field")
        field.previewState = "rest"
        compare(field.dim, 1)
        field.previewState = ""
    }

    function test_theLookFollowsInput() {
        field.previewState = ""
        // No pointer over the field to begin with: an earlier test can leave Qt's hover on, and the stub says "over" by default.
        app.hoverAll = false
        mouseMove(tc, 400, 250)
        tryCompare(field, "hoverLook", false)
        kb.forceActiveFocus()
        keyInjector.mouseActive = false
        field.enabled = true
        // Keys hidden: the field has the focus and lifts.
        app.builtinKeyboard = false
        compare(field.look, "focus")
        // Keys shown: the field is no stop; the caret still blinks beside the focused key.
        app.builtinKeyboard = true
        compare(field.look, "rest")
        verify(field.caretOn)
        app.builtinKeyboard = false
        // Hover is the real pointer only (a tap on the Deck leaves Qt's hover on).
        kb.focus = false
        tc.forceActiveFocus()
        mouseMove(field, 50, 20)
        compare(field.look, "rest")
        mouseMove(tc, 400, 250)   // the stub's hoverAt is no binding dependency: leave, then come back
        app.hoverAll = true
        mouseMove(field, 52, 20)
        compare(field.look, "hover")
        mouseMove(tc, 400, 250)
        field.enabled = false
        compare(field.look, "disabled")
        verify(!field.caretOn)
        field.enabled = true
    }

    function test_invalidTurnsTheFillRed() {
        field.previewState = "rest"
        const plain = Qt.rgba(field.base.r, field.base.g, field.base.b, field.base.a)   // a copy: the property itself is live
        field.invalid = true
        verify(!Qt.colorEqual(field.base, plain))
        verify(field.base.r - plain.r > field.base.b - plain.b, "a red wash over the same fill")
        compare(field.look, "rest", "the look is the state; invalid is on top of it")
        field.invalid = false
        field.previewState = ""
    }

    function test_aDisabledFieldTakesNoClick() {
        kb.selAnchor = -1
        kb.edit("hello", 5)
        field.enabled = false
        tc.forceActiveFocus()
        clickAtIndex(2)
        compare(kb.cursor, 5)
        verify(!kb.activeFocus)
        field.enabled = true
    }

    function test_theScreenReaderHearsAName() {
        field.accessibleName = "TMDB API key"
        field.placeholder = ""
        compare(field.Accessible.name, "TMDB API key")
        field.placeholder = "Search"
        compare(field.Accessible.name, "Search")
        field.accessibleName = ""
    }

    // The buttons inside the field (keyboard, Clear): bare icon at rest, a faint fill under the pointer, firmer pressed,
    // and the white pill that names itself while keys are in use.
    function test_fieldButtonStates() {
        const b = field.button
        const fills = {}
        for (const st of ["rest", "hover", "clickFocus", "pressed", "focus"]) {
            b.previewState = st
            compare(b.look, st)
            fills[st] = Qt.rgba(b.pillFill.r, b.pillFill.g, b.pillFill.b, b.pillFill.a)   // a copy: the property is live
        }
        compare(fills.rest.a, 0)
        verify(fills.hover.a > 0 && fills.pressed.a > fills.hover.a, "hover, then a firmer press")
        verify(Qt.colorEqual(fills.focus, Theme.text))
        b.previewState = ""
        compare(b.look, "rest")
    }
    function test_fieldButtonPressedLook() {
        keyInjector.mouseActive = true
        app.hoverAll = true
        const b = field.button
        mousePress(b, b.width / 2, b.height / 2)
        compare(b.look, "pointerPressed")
        mouseRelease(b, b.width / 2, b.height / 2)
        keyInjector.mouseActive = false
    }
}
