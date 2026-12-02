import QtQuick
import QtTest
import KinazalaUnderTest

// A long press that opens a dialog (a poster, a season tab): letting go afterwards neither clicks what was held nor
// presses the dialog's button that appeared under the pointer.
TestCase {
    id: tc
    name: "HoldMouse"
    width: 600
    height: 400
    visible: true
    when: windowShown

    property int clicks: 0
    Rectangle {
        id: tab
        x: 250; y: 180; width: 100; height: 40
        HoldMouseArea { anchors.fill: parent; onClicked: tc.clicks++; onHeld: dialog.shown = true }
    }
    Modal {
        id: dialog
        cardWidth: 300
        cardHeight: 200
        Button { id: choice; x: 100; y: 80; width: 100; height: 40; text: "Mark season watched" }
    }
    SignalSpy { id: chosen; target: choice; signalName: "activated" }

    // Two hold areas side by side, and a bare corner: what the hint bar shows for the mouse while one is hovered.
    Item {
        x: 10; y: 10; width: 240; height: 60
        HoldMouseArea { id: first; x: 0; width: 100; height: 60; clickText: "Open"; holdText: "More options" }
        HoldMouseArea { id: second; x: 120; width: 100; height: 60; clickText: "Play"; holdText: "Episode menu" }
        HoldMouseArea { id: plain; x: 230; width: 10; height: 60 }
    }
    Item { id: corner; x: 500; y: 350; width: 20; height: 20 }

    function init() {
        keyInjector.mouseActive = true
        app.mouseHints = []
        mouseMove(corner, 5, 5)
        wait(30)
    }
    function words() { return app.mouseHints.map(function(h) { return h.btn + ":" + h.text }) }

    function test_hoverSetsTheMouseHints() {
        mouseMove(first, 20, 20)
        tryCompare(app, "mouseHints", app.mouseHints)   // settle
        compare(words(), ["click:Open", "hold:More options", "right:Back"])
    }
    function test_leavingClearsThem() {
        mouseMove(first, 20, 20)
        verify(app.mouseHints.length === 3)
        mouseMove(corner, 5, 5)
        tryVerify(function() { return app.mouseHints.length === 0 })
    }
    function test_movingToAnotherAreaKeepsTheNewOnes() {
        mouseMove(first, 20, 20)
        mouseMove(second, 20, 20)
        tryVerify(function() { return words()[0] === "click:Play" })
        compare(words(), ["click:Play", "hold:Episode menu", "right:Back"])
        mouseMove(corner, 5, 5)
        tryVerify(function() { return app.mouseHints.length === 0 })
    }
    function test_noWordsNoHints() {
        mouseMove(plain, 5, 20)
        wait(50)
        compare(app.mouseHints.length, 0)
    }
    // A tap leaves containsMouse true on a touchscreen: the app's own hoverAt says whether the pointer is really there.
    function test_noHintsWhenThePointerIsNotReallyThere() {
        app.hoverAll = false
        mouseMove(first, 20, 20)
        wait(50)
        compare(app.mouseHints.length, 0)
        app.hoverAll = true
    }
    // After a hold's menu closes, hovering the item again shows the hints again.
    function test_hintsReturnAfterAMenu() {
        mouseMove(first, 20, 20)
        verify(app.mouseHints.length === 3)
        mousePress(first, 20, 20)
        tryVerify(function() { return app.mouseHints.length === 0 }, 3000)
        mouseRelease(first, 20, 20)
        mouseMove(corner, 5, 5)
        mouseMove(first, 20, 20)
        tryVerify(function() { return app.mouseHints.length === 3 })
    }
    function test_noHintsWithKeys() {
        keyInjector.mouseActive = false
        mouseMove(first, 20, 20)
        wait(50)
        compare(app.mouseHints.length, 0)
    }

    function test_releaseAfterHoldDoesNothing() {
        mousePress(tab, 50, 20)
        tryVerify(function() { return dialog.opened }, 3000)
        mouseRelease(tc, 300, 200)
        wait(50)
        compare(clicks, 0)
        compare(chosen.count, 0)
        verify(dialog.shown)
    }
}
