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
        bar.mouseReady = false
    }
    // Hover an item: its hints are published, and the bar shows them once the pointer has rested.
    function hover(hints) {
        app.mouseHints = hints
        tryVerify(function() { return bar.shown }, Theme.mouseHintDelay + 1500)
    }
    // The hint item showing `text`.
    function hint(text) {
        for (var i = 0; i < bar.children.length; ++i)
            if (bar.children[i].hintText === text) return bar.children[i]
        return null
    }

    function test_hiddenUntilNeeded() { verify(!bar.shown) }

    // Pages anchor to the bar, so its height must not change when it shows or hides (no layout jump), at any screen
    // scale or Interface size.
    function test_heightIsTheSameShownOrHidden() {
        const cases = [[1, 1], [0.6, 1], [1.5, 1], [1, 1.3], [1, 1.6], [0.7, 1.6], [2, 1.3]]
        for (const c of cases) {
            Theme.scale = c[0]; Theme.textScale = c[1]
            app.hintsShown = false
            keyInjector.mouseActive = false
            wait(300)
            const hidden = bar.height
            app.hintsShown = true
            tryVerify(function() { return hint("Remove") !== null })
            wait(50)
            compare(bar.height, hidden, "scale " + c[0] + " text " + c[1])
        }
        Theme.scale = 1; Theme.textScale = 1
    }

    // With the mouse the bar shows what the hovered item does with it, and nothing else.
    function test_mouseBarShowsTheMouseHints() {
        keyInjector.mouseActive = true
        app.hintsShown = false
        app.mouseHints = []
        verify(!bar.shown)
        hover([{ btn: "click", text: "Open" }, { btn: "hold", text: "More options" }, { btn: "right", text: "Back" }])
        tryVerify(function() { return hint("More options") !== null })
        verify(hint("Open") !== null)
        verify(hint("Remove") === null, "not the page's hints")
        app.mouseHints = []
        verify(!bar.shown)
    }
    function test_mouseEntriesAreNamedWithTheirButton() {
        keyInjector.mouseActive = true
        hover([{ btn: "click", text: "Open" }, { btn: "hold", text: "More options" }])
        tryVerify(function() { return hint("More options") !== null })
        compare(hint("Open").Accessible.name, "Click Open")
        compare(hint("More options").Accessible.name, "Hold click More options")
        app.mouseHints = []
    }
    // Moving from one tile to the next leaves the pointer over nothing for a moment: the words stay while the bar fades
    // (an empty list would blank them at once, and they would pop back in), then the next item's replace them.
    function test_mouseWordsStayWhileTheBarFades() {
        keyInjector.mouseActive = true
        hover([{ btn: "click", text: "Open" }, { btn: "hold", text: "More options" }])
        tryVerify(function() { return hint("Open") !== null })
        tryCompare(bar, "opacity", 1)
        app.mouseHints = []
        wait(30)
        verify(!bar.shown)
        verify(hint("Open") !== null, "still drawn while it fades")
        app.mouseHints = [{ btn: "click", text: "Play" }]
        tryVerify(function() { return hint("Play") !== null })
        verify(hint("Open") === null)
        app.mouseHints = []
    }
    // Hints under the pointer wait for it to rest, so a pointer crossing the screen does not flash them.
    function test_mouseHintsWaitForTheDelay() {
        keyInjector.mouseActive = true
        app.mouseHints = [{ btn: "click", text: "Open" }]
        wait(Theme.mouseHintDelay / 2)
        verify(!bar.shown, "not yet")
        tryVerify(function() { return bar.shown }, Theme.mouseHintDelay + 1500)
        app.mouseHints = []
    }
    // Once showing, moving to the next item swaps the words with no new wait; after leaving for good it waits again.
    function test_noNewWaitBetweenItemsButOneAfterLeaving() {
        keyInjector.mouseActive = true
        hover([{ btn: "click", text: "Open" }])
        app.mouseHints = []
        wait(100)
        app.mouseHints = [{ btn: "click", text: "Play" }]
        verify(bar.shown, "still ready: the pointer only crossed a gap")
        app.mouseHints = []
        wait(Theme.mouseHintGrace + 150)
        app.mouseHints = [{ btn: "click", text: "Open" }]
        verify(!bar.shown, "it waits again after the pointer left")
        app.mouseHints = []
    }
    function test_mouseBarGoesWithAKey() {
        keyInjector.mouseActive = true
        hover([{ btn: "click", text: "Open" }])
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
