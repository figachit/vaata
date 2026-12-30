import QtQuick
import QtTest
import AppUnderTest

TestCase {
    id: tc
    name: "ButtonGlyph"
    width: 300
    height: 200
    visible: true
    when: windowShown

    Component { id: glyphComp; ButtonGlyph { } }

    function init() { keyInjector.mouseActive = false }
    function cleanup() { keyInjector.inputMode = "keyboard" }
    function lineOf(item) {
        const t = item.children.find(function(c) { return c.text !== undefined })
        return t.y + t.baselineOffset
    }

    function test_everyWordSitsOnOneLine_data() { return [15, 22, 24, 36, 48].map(function(s) { return { tag: s + " px", size: s } }) }
    function test_everyWordSitsOnOneLine(d) {
        // A name it doesn't know is shown as it is.
        keyInjector.inputMode = "gamepad"
        const enter = createTemporaryObject(glyphComp, tc, { btn: "Enter", size: d.size })
        for (const word of ["PgUp", "PgDn", "PgUp/PgDn", "Right-click", "L1/R1", "CH\u2212/+", "View"]) {
            const it = createTemporaryObject(glyphComp, tc, { btn: word, size: d.size })
            compare(lineOf(it), lineOf(enter), word)
        }
    }
}
