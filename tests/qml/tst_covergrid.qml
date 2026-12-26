import QtQuick
import QtTest
import AppUnderTest

TestCase {
    id: tc
    name: "CoverGrid"
    width: 800
    height: 600
    visible: true
    when: windowShown

    Component { id: gridComp; CoverGrid { width: 800; height: 600 } }

    function test_jsArray() {
        const g = createTemporaryObject(gridComp, tc, { items: [{ type: "movie", id: 1, title: "Heat" }] })
        compare(g.cardAt(0).title, "Heat")
        compare(g.cardAt(5), undefined)
    }
    function test_cppList() {
        const g = createTemporaryObject(gridComp, tc, { items: library.search("x") })
        compare(g.cardAt(1).title, "Alien")
    }
    function test_coversLeftForAnEmptyTabAreOutOfReach() {
        const cards = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12].map(function(n) { return { type: "movie", id: n, title: "T" + n } })
        const g = createTemporaryObject(gridComp, tc, { span: 700, model: 12, items: cards, focus: true })
        g.currentIndex = 0
        verify(g.contentItem.visible)
        keyClick(Qt.Key_Down)
        compare(g.currentIndex, g.columns)
        g.currentIndex = 0
        g.items = { count: 0, at: function(i) { return {} } }
        compare(g.cardAt(0), undefined)
        verify(!g.contentItem.visible)
        verify(!g.interactive)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Right)
        compare(g.currentIndex, 0)
        verify(g.activeFocus)
        g.items = cards
        verify(g.contentItem.visible)
        keyClick(Qt.Key_Right)
        compare(g.currentIndex, 1)
    }
}
