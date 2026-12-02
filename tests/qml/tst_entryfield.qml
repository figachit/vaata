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
}
