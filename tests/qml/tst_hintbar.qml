import QtQuick
import QtTest
import KinazalaUnderTest

// The hint bar: shown while the mouse is in use (so actions with only a key can be clicked), and each action hint is a
// button that sends its key.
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
        keyInjector.tapped = []
        app.hoverAll = true
    }
    // The hint item showing `text`.
    function hint(text) {
        for (var i = 0; i < bar.children.length; ++i)
            if (bar.children[i].hintText === text) return bar.children[i]
        return null
    }

    function test_shownWhileMouseActive() {
        verify(!bar.shown)
        keyInjector.mouseActive = true
        verify(bar.shown)
        keyInjector.mouseActive = false
        app.hintsShown = true
        verify(bar.shown)
    }

    function test_clickTapsTheKey() {
        keyInjector.mouseActive = true
        tryVerify(function() { return hint("Remove") !== null && bar.opacity === 1 })
        mouseClick(hint("Remove"))
        compare(keyInjector.tapped, [Qt.Key_F2])
    }

    function test_directionHintsAreNotButtons() {
        keyInjector.mouseActive = true
        tryVerify(function() { return hint("Change") !== null })
        verify(hint("Change").Accessible.role !== Accessible.Button)
        mouseClick(hint("Change"))
        compare(keyInjector.tapped, [])
    }

    function test_hintAccessible() {
        keyInjector.mouseActive = true
        tryVerify(function() { return hint("Remove") !== null })
        compare(hint("Remove").Accessible.role, Accessible.Button)
        compare(hint("Remove").Accessible.name, "Remove")
    }
}
