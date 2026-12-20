import QtQuick
import QtTest
import KinazalaUnderTest

// The grid takes its cards as a JS array, a C++ list (Search) or a CardList (Home): each gives the card at an index.
TestCase {
    id: tc
    name: "CoverGrid"
    width: 800
    height: 600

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
}
