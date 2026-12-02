import QtQuick
import QtTest
import KinazalaUnderTest

// The hint bar: shown only when it would help and keys, a controller or a remote are in use. Never for the mouse, and
// its hints are text, not buttons.
TestCase {
    id: tc
    name: "HintBar"
    width: 600
    height: 200
    visible: true
    when: windowShown

    HintBar {
        id: bar
        hints: [{ btn: "◀▶", text: "Change" }, { btn: "X", text: "Remove" }, { btn: "B", text: "Back" }]
    }

    function init() {
        app.hintsShown = false
        keyInjector.mouseActive = false
        app.mouseHints = []
    }
    // The hint item showing `text`.
    function hint(text) {
        for (var i = 0; i < bar.children.length; ++i)
            if (bar.children[i].hintText === text) return bar.children[i]
        return null
    }

    function test_hiddenUntilNeeded() { verify(!bar.shown) }

    // With the mouse the bar shows what the hovered item does with it, and nothing else.
    function test_mouseBarShowsTheMouseHints() {
        keyInjector.mouseActive = true
        app.hintsShown = false
        app.mouseHints = []
        verify(!bar.shown)
        app.mouseHints = [{ btn: "click", text: "Open" }, { btn: "hold", text: "More options" }, { btn: "right", text: "Back" }]
        verify(bar.shown)
        tryVerify(function() { return hint("More options") !== null })
        verify(hint("Open") !== null)
        verify(hint("Remove") === null, "not the page's hints")
        app.mouseHints = []
        verify(!bar.shown)
    }
    function test_mouseEntriesAreNamedWithTheirButton() {
        keyInjector.mouseActive = true
        app.mouseHints = [{ btn: "click", text: "Open" }, { btn: "hold", text: "More options" }]
        tryVerify(function() { return hint("More options") !== null })
        compare(hint("Open").Accessible.name, "Click Open")
        compare(hint("More options").Accessible.name, "Hold click More options")
        app.mouseHints = []
    }
    function test_mouseBarGoesWithAKey() {
        keyInjector.mouseActive = true
        app.mouseHints = [{ btn: "click", text: "Open" }]
        verify(bar.shown)
        keyInjector.mouseActive = false
        verify(!bar.shown)
        app.mouseHints = []
    }

    // A hold entry says so with a dim word before its button, and keeps its text.
    function test_holdEntryShowsTheWord() {
        app.hintsShown = true
        bar.hints = [{ btn: "A", text: "Open" }, { btn: "A", text: "More options", hold: true }]
        tryVerify(function() { return hint("More options") !== null })
        verify(hint("More options").isHold)
        verify(!hint("Open").isHold)
        verify(hint("More options").holdLabel.visible)
        verify(!hint("Open").holdLabel.visible)
        compare(hint("More options").hintText, "More options")
        bar.hints = [{ btn: "◀▶", text: "Change" }, { btn: "X", text: "Remove" }, { btn: "B", text: "Back" }]
    }

    function test_hiddenForTheMouse() {
        app.hintsShown = true
        keyInjector.mouseActive = true
        verify(!bar.shown)
        keyInjector.mouseActive = false
        verify(bar.shown)
    }

    function test_alwaysHiddenForTheMouseToo() {
        bar.always = true
        verify(bar.shown)
        keyInjector.mouseActive = true
        verify(!bar.shown)
        bar.always = false
    }

    function test_hintsAreText() {
        app.hintsShown = true
        tryVerify(function() { return hint("Remove") !== null })
        verify(hint("Remove").clicked === undefined)
        compare(hint("Remove").Accessible.role, Accessible.StaticText)
        compare(hint("Remove").Accessible.name, "Remove")
    }
}
