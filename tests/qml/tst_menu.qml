import QtQuick
import QtTest
import KinazalaUnderTest

// Menu: opens under its anchor with the first item current, ▲ ▼ move (stopping at the ends), A, Enter or Space (once,
// on release) pick and close, B or Escape close; either way the focus goes back to what opened it.
TestCase {
    id: tc
    name: "Menu"
    width: 600
    height: 500
    visible: true
    when: windowShown

    Rectangle { id: opener; x: 20; y: 20; width: 120; height: 40; activeFocusOnTab: true }
    Component {
        id: menuComp
        Menu {
            items: [
                { text: "Sort by name", action: "name", checked: true },
                { text: "Sort by year", action: "year" },
                { text: "Remove", action: "remove", danger: true }
            ]
        }
    }
    Button { id: other; x: 400; y: 400; text: "Other" }
    Component { id: spyComp; SignalSpy {} }
    Component {
        id: changingComp
        Menu { items: [{ text: "A much longer item than the rest", action: 1 }, { text: "Short", action: 2 }] }
    }

    property var menu: null
    property var picks: null
    function openMenu() {
        opener.forceActiveFocus()
        menu = createTemporaryObject(menuComp, tc)
        picks = createTemporaryObject(spyComp, tc, { target: menu, signalName: "picked" })
        menu.open(opener)
        tryCompare(menu, "opened", true)
        return menu
    }
    function init() { keyInjector.mouseActive = false; app.hoverAll = true }

    function test_opensUnderItsAnchorWithTheFirstItemCurrent() {
        openMenu()
        compare(menu.currentIndex, 0)
        const p = menu.contentItem.mapToItem(null, 0, 0), a = opener.mapToItem(null, 0, 0)
        verify(p.y >= a.y + opener.height, "below the anchor")
        verify(!opener.activeFocus, "the menu has the keys")
    }
    function test_arrowsMoveAndStopAtTheEnds() {
        openMenu()
        keyClick(Qt.Key_Up)
        compare(menu.currentIndex, 0)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Down)
        compare(menu.currentIndex, 2)
    }
    function test_returnPicksClosesAndGivesTheFocusBack() {
        openMenu()
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        compare(picks.count, 1)
        compare(picks.signalArguments[0][0], "year")
        tryCompare(menu, "visible", false)
        tryVerify(function() { return opener.activeFocus })
    }
    function test_spacePicksOnceOnRelease() {
        openMenu()
        keyPress(Qt.Key_Space)
        compare(picks.count, 0, "not on press")
        keyRelease(Qt.Key_Space)
        compare(picks.count, 1)
        compare(picks.signalArguments[0][0], "name")
    }
    function test_escapeClosesWithoutPicking() {
        openMenu()
        keyClick(Qt.Key_Escape)
        tryCompare(menu, "visible", false)
        compare(picks.count, 0)
        tryVerify(function() { return opener.activeFocus })
    }
    function test_aClickPicks() {
        openMenu()
        const row = menu.itemAt(1)
        mouseClick(row)
        compare(picks.count, 1)
        compare(picks.signalArguments[0][0], "year")
    }
    function test_aFunctionActionIsCalled() {
        let called = 0
        opener.forceActiveFocus()
        menu = createTemporaryObject(menuComp, tc, { items: [{ text: "Go", action: function() { called++ } }] })
        menu.open(opener)
        tryCompare(menu, "opened", true)
        keyClick(Qt.Key_Return)
        compare(called, 1)
    }
    function test_checkedAndDangerShow() {
        openMenu()
        verify(menu.itemAt(0).checkShown)
        verify(!menu.itemAt(1).checkShown)
        verify(Qt.colorEqual(menu.itemAt(2).textColor, Theme.danger))
    }

    // A click on another control closes the menu and leaves the focus there: the person chose to go elsewhere.
    function test_aClickElsewhereKeepsTheFocusThere() {
        openMenu()
        mouseClick(other)
        tryCompare(menu, "visible", false)
        verify(other.activeFocus, "the clicked control keeps the focus")
        verify(!opener.activeFocus)
        compare(picks.count, 0)
    }
    // The width follows the items: a shorter list makes a narrower menu.
    function test_theWidthFollowsTheItems() {
        const m = createTemporaryObject(changingComp, tc)
        m.open(null)
        tryCompare(m, "opened", true)
        const wide = m.width
        m.items = [{ text: "Short", action: 2 }]
        tryVerify(() => m.width < wide, 1000, "narrower: " + m.width + " < " + wide)
        m.close()
    }
}
