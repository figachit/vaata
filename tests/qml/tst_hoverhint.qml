import QtQuick
import QtTest
import KinazalaUnderTest

// What a hold does, said under the pointer after it has rested on something: only with the mouse, never with keys, and it
// goes when the pointer moves, leaves or presses.
TestCase {
    id: tc
    name: "HoverHint"
    width: 400
    height: 300
    visible: true
    when: windowShown

    Rectangle {
        id: tile
        x: 50; y: 50; width: 200; height: 100
        color: "gray"
        HoldMouseArea { id: tileArea; anchors.fill: parent }
        HoverHint { id: hint; target: tileArea; over: tileArea.containsMouse; text: "Hold for menu"; restTime: 200 }
    }
    Item { id: away; x: 300; y: 200; width: 20; height: 20 }
    // As a poster row has it: a hold area in a list's delegate.
    ListView {
        id: strip
        x: 10; y: 200; width: 250; height: 60
        orientation: ListView.Horizontal
        model: 3
        clip: true
        delegate: Item {
            width: 80; height: 60
            HoldMouseArea { id: cell; anchors.fill: parent }
            HoverHint { target: cell; over: cell.containsMouse; text: "Hold for menu"; restTime: 200 }
        }
    }

    // A real move also reaches KeyInjector, which says so.
    function pointerTo(item, x, y) {
        mouseMove(item, x, y)
        keyInjector.pointerMoved(item.mapToItem(null, x, y))
    }

    function init() {
        keyInjector.mouseActive = true
        app.hoverAll = true
        pointerTo(away, 5, 5)
        wait(50)
        verify(!hint.shown)
    }

    function test_showsAfterTheRest() {
        pointerTo(tile, 40, 40)
        wait(100)
        verify(!hint.shown, "not before the rest")
        tryVerify(function() { return hint.shown }, 2000)
    }
    function test_movingStartsTheRestAgain() {
        pointerTo(tile, 40, 40)
        tryVerify(function() { return hint.shown }, 2000)
        pointerTo(tile, 90, 60)
        verify(!hint.shown, "gone as soon as the pointer moves")
        tryVerify(function() { return hint.shown }, 2000)
    }
    function test_goesWhenThePointerLeaves() {
        pointerTo(tile, 40, 40)
        tryVerify(function() { return hint.shown }, 2000)
        pointerTo(away, 5, 5)
        tryVerify(function() { return !hint.shown })
    }
    function test_goesOnAPress() {
        pointerTo(tile, 40, 40)
        tryVerify(function() { return hint.shown }, 2000)
        keyInjector.pointerPressed(Qt.point(100, 100))
        verify(!hint.shown)
        wait(400)
        verify(!hint.shown, "and does not come back until the pointer moves")
    }
    function test_inAListDelegate() {
        var cell = strip.itemAtIndex(1)
        pointerTo(cell, 20, 20)
        tryVerify(function() { return cell.children[1].shown }, 2000)
        pointerTo(away, 5, 5)
        tryVerify(function() { return !cell.children[1].shown })
    }
    function test_neverWithKeys() {
        keyInjector.mouseActive = false
        pointerTo(tile, 40, 40)
        wait(500)
        verify(!hint.shown)
    }
    function test_goesWhenAKeyIsUsed() {
        pointerTo(tile, 40, 40)
        tryVerify(function() { return hint.shown }, 2000)
        keyInjector.mouseActive = false
        tryVerify(function() { return !hint.shown })
    }
    // The pill has a size of its own: a popup template has none, and a hint without one is bare text.
    function test_hasAPillAroundTheText() {
        pointerTo(tile, 40, 40)
        tryVerify(function() { return hint.shown }, 2000)
        verify(hint.pillWidth > Theme.px(60), "wide enough for its words: " + hint.pillWidth)
        verify(hint.pillHeight > Theme.px(16), "tall enough: " + hint.pillHeight)
        compare(hint.pillWidth % 1, 0)
    }
    function test_saysWhatItIsToldTo() {
        pointerTo(tile, 40, 40)
        tryVerify(function() { return hint.shown }, 2000)
        compare(hint.text, "Hold for menu")
    }
}
