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
    }
    // The hint item showing `text`.
    function hint(text) {
        for (var i = 0; i < bar.children.length; ++i)
            if (bar.children[i].hintText === text) return bar.children[i]
        return null
    }

    function test_hiddenUntilNeeded() { verify(!bar.shown) }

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
