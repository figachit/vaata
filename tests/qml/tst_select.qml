import QtQuick
import QtTest
import KinazalaUnderTest

// Select: the pill and its pop-out list for a named choice. It never changes the setting itself: it says which option
// was chosen, and the owner decides.
TestCase {
    id: tc
    name: "Select"
    width: 600
    height: 500
    visible: true
    when: windowShown

    Component { id: spyComp; SignalSpy {} }
    Component { id: selectComp; Select { model: ["Auto", "Default", "Large", "Larger"]; currentIndex: 2; accessibleName: "Interface size" } }
    Item { id: other; focus: true; width: 10; height: 10 }

    property var select: null
    function spy(target, signalName) { return createTemporaryObject(spyComp, tc, { target: target, signalName: signalName }) }
    function make(props) {
        select = createTemporaryObject(selectComp, tc, props || {})
        select.x = 300
        select.y = 40
        return select
    }
    function open() {
        select.openList()
        tryVerify(function() { return select.listOpen && select.popup.opened })
    }
    function list() { return select.popup.contentItem }
    function init() {
        keyInjector.mouseActive = false
        app.hoverAll = true
        other.forceActiveFocus()
    }

    // One row past the limit can't be hinted (no edge fade for a small overflow), so it is shown, not scrolled away.
    function test_oneRowOverShowsAll() {
        make({ model: ["A", "B", "C", "D", "E", "F", "G"], currentIndex: 6 })
        open()
        compare(list().contentY + list().originY >= -1 && list().height >= list().contentHeight - 1, true)
    }
    function test_longerListScrolls() {
        make({ model: ["A", "B", "C", "D", "E", "F", "G", "H"], currentIndex: 0 })
        open()
        verify(list().height < list().contentHeight)
    }

    function test_pillShowsValue() {
        make()
        compare(select.displayText, "Large")
    }
    // The Remove button beside it must land on a whole pixel to stay a circle: a pill of whole even pixels.
    function test_pillIsWholeEvenPixels() {
        make()
        for (var s of [1, 1.25, 1.37, 1.5, 1.8, 2.7]) {
            Theme.scale = s
            make({ model: ["Handheld", "TV shows", "A fairly long choice of words"], currentIndex: 2 })
            compare(select.width % 1, 0, "scale " + s)
            compare(select.width % 2, 0, "even at scale " + s)
            compare(select.height % 2, 0, "height at scale " + s)
        }
        Theme.scale = 1
    }
    function test_clickOpens() {
        make()
        mouseClick(select)
        tryVerify(function() { return select.listOpen })
        compare(list().currentIndex, 2)
    }
    function test_keysMoveAndPick() {
        make()
        var chosen = spy(select, "chosen")
        open()
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        compare(chosen.count, 1)
        compare(chosen.signalArguments[0][0], 3)
        tryVerify(function() { return !select.listOpen })
        compare(select.currentIndex, 2)
    }
    function test_spacePicks() {
        make()
        var chosen = spy(select, "chosen")
        open()
        keyClick(Qt.Key_Up)
        keyClick(Qt.Key_Space)
        compare(chosen.count, 1)
        compare(chosen.signalArguments[0][0], 1)
    }
    function test_heldKeyPicksOnce() {
        make()
        var chosen = spy(select, "chosen")
        open()
        keySender.send(Qt.Key_Return, true, false)
        keySender.send(Qt.Key_Return, true, true)
        keySender.send(Qt.Key_Return, true, true)
        keySender.send(Qt.Key_Return, false, false)
        compare(chosen.count, 1)
    }
    function test_escapeClosesOnly() {
        make()
        var chosen = spy(select, "chosen")
        open()
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !select.listOpen })
        compare(chosen.count, 0)
    }
    // A second click on the pill closes the list, as a combo box does.
    function test_secondClickOnThePillCloses() {
        make()
        mouseClick(select)
        tryVerify(function() { return select.listOpen })
        mouseClick(select)
        tryVerify(function() { return !select.listOpen })
        wait(100)
        verify(!select.listOpen, "and it stays closed")
    }
    function test_clickOutsideCloses() {
        make()
        open()
        mouseClick(tc, 20, 400)
        tryVerify(function() { return !select.listOpen })
    }
    function test_clickOptionPicks() {
        make()
        var chosen = spy(select, "chosen")
        open()
        var p = list().itemAtIndex(3).mapToItem(tc, 10, 10)
        mouseClick(tc, p.x, p.y)
        compare(chosen.count, 1)
        compare(chosen.signalArguments[0][0], 3)
    }
    function test_focusReturns() {
        make()
        open()
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !select.listOpen })
        verify(other.activeFocus, "focus goes back to what had it")
    }
    function test_otherKeysStayInTheList() {
        make()
        open()
        app.resetMissed()
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_F2)
        verify(select.listOpen)
    }
    function test_accessible() {
        make()
        compare(select.Accessible.role, Accessible.ComboBox)
        compare(select.Accessible.name, "Interface size")
        compare(select.Accessible.description, "Large")
    }
    function test_longListScrolls() {
        var opts = []
        for (var i = 0; i < 12; ++i) opts.push("Option " + i)
        make({ model: opts, currentIndex: 10 })
        open()
        verify(list().contentHeight > list().height)
        verify(list().height <= Theme.controlH * 6 + Theme.px(24))
        var item = list().currentItem
        verify(item.y + item.height > list().contentY && item.y < list().contentY + list().height, "the current option is in view")
    }
    function test_opensAboveNearTheBottom() {
        make()
        select.y = tc.height - 40
        open()
        verify(select.popup.y + select.popup.height <= select.mapToItem(null, 0, 0).y, "the list sits above the pill")
    }
    function test_colorDots() {
        make({ colors: ["#f5a524", "#3b82f6", "#22c55e", "#e5484d"] })
        open()
        var dot = list().itemAtIndex(1).dot
        verify(dot !== null && dot.visible)
        compare(String(dot.color), "#3b82f6")
    }
    function test_noDotsWithoutColors() {
        make()
        open()
        verify(!list().itemAtIndex(1).dot.visible)
    }
}
