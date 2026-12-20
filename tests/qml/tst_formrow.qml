import QtQuick
import QtTest
import KinazalaUnderTest

// A Settings row with a mouse: a click on a switch, value or options row only selects it; its own control acts. A row
// that runs an action or opens something acts on a click. A library folder has a Remove button.
TestCase {
    id: tc
    name: "FormRow"
    width: 900
    height: 600
    visible: true
    when: windowShown

    // Every call a row's functions get, as "name:arg".
    property var calls: []
    function log(c) { calls = calls.concat([c]) }
    property bool flag: false

    readonly property var rows: [
        { label: "Night mode", detail: "Evens out loud scenes", toggle: function() { return tc.flag }, action: function() { tc.log("action") } },
        { label: "Text size", adjustable: true, value: function() { return "Large" },
          adjust: function(d) { tc.log("adjust:" + d); return true } },
        { label: "Display", adjustable: true, value: function() { return "Auto" },
          options: function() { return ["Auto", "Handheld", "TV"] }, choose: function(i) { tc.log("choose:" + i) },
          adjust: function(d) { tc.log("adjust:" + d); return true } },
        { label: "Add folder…", action: function() { tc.log("action") } },
        { label: "Movies", detail: "/media/Movies", adjustable: true, value: function() { return "Auto" },
          options: function() { return ["Auto", "Movies", "TV shows", "Other"] }, choose: function(i) { tc.log("choose:" + i) },
          adjust: function(d) { tc.log("adjust:" + d); return true }, remove: function() { tc.log("remove") } },
    ]

    ListView {
        id: list
        property bool onRemove: false   // what FormList has: the Remove button holds the key focus
        width: 800
        height: 560
        model: tc.rows
        focus: true
        delegate: FormRow {
            onPicked: list.currentIndex = index
            onActivated: { list.currentIndex = index; tc.log("activated") }
        }
    }

    function row(i) { return list.itemAtIndex(i) }
    // The child of `item` (searched depth first) that has property `prop`, visible.
    function find(item, test) {
        for (var i = 0; i < item.children.length; ++i) {
            var c = item.children[i]
            if (c.visible && test(c)) return c
            var d = find(c, test)
            if (d) return d
        }
        return null
    }
    function label(i) { return find(row(i), function(c) { return c.text === tc.rows[i].label }) }
    function init() {
        calls = []
        flag = false
        keyInjector.mouseActive = false
        app.hoverAll = true
        list.currentIndex = 0
        list.forceActiveFocus()
    }

    function test_clickOnSwitchRowOnlySelects() {
        list.currentIndex = 1
        mouseClick(label(0))
        compare(list.currentIndex, 0)
        compare(calls, [])
    }

    function test_clickOnSwitchFlips() {
        var sw = find(row(0), function(c) { return c.checkable !== undefined && c.Accessible.role === Accessible.CheckBox })
        verify(sw)
        mouseClick(sw)
        compare(calls, ["action"])
    }

    function test_clickOnValueRowOnlySelects() {
        mouseClick(label(1))
        compare(list.currentIndex, 1)
        compare(calls, [])
    }

    function test_stepperSteps() {
        var st = find(row(1), function(c) { return c.Accessible.role === Accessible.SpinBox })
        verify(st)
        mouseClick(st.next)
        mouseClick(st.previous)
        compare(calls, ["adjust:1", "adjust:-1"])
        compare(list.currentIndex, 1)
    }

    // Rows with named choices show a pill that pops a list out; a click on an option picks it, and the row keeps the focus.
    function test_selectPicks() {
        var pill = find(row(2), function(c) { return c.Accessible.role === Accessible.ComboBox })
        verify(pill)
        compare(pill.displayText, "Auto")
        mouseClick(pill)
        tryVerify(function() { return pill.listOpen })
        var it = pill.popup.contentItem.itemAtIndex(1)
        var p = it.mapToItem(tc, 10, 10)
        mouseClick(tc, p.x, p.y)
        compare(calls, ["choose:1"])
        compare(list.currentIndex, 2)
        verify(list.activeFocus)
    }
    function test_noSegmentsAnyMore() {
        verify(!find(row(2), function(c) { return c.option !== undefined }))
        verify(!find(row(1), function(c) { return c.Accessible.role === Accessible.ComboBox }), "a value row without options keeps ‹ value ›")
    }

    function test_actionRowActivates() {
        mouseClick(label(3))
        compare(calls, ["activated"])
    }

    function test_removeButtonRemoves() {
        var rm = find(row(4), function(c) { return c.Accessible.name === "Remove" })
        verify(rm, "a folder row has a Remove button")
        mouseClick(rm)
        compare(calls, ["remove"])
        verify(list.activeFocus, "the list keeps the focus")
    }

    // Focused with the keys the Remove button is a red pill with a white icon, like its hover; it is a circle.
    function test_removeIsRedWhenKeyFocused() {
        var rm = find(row(4), function(c) { return c.Accessible.name === "Remove" })
        verify(rm)
        verify(!rm.keyLit)
        list.currentIndex = 4
        list.forceActiveFocus()
        list.onRemove = true
        verify(rm.keyLit)
        compare(rm.tone, "danger")
        compare(rm.tip, "")   // no tooltip on the trash
        compare(rm.Accessible.name, "Remove")
        tryCompare(rm.background, "color", Theme.dangerFill)   // it eases in
        list.onRemove = false
    }
    function test_removeIsACircle() {
        var rm = find(row(4), function(c) { return c.Accessible.name === "Remove" })
        verify(rm)
        var scale = Theme.scale, text = Theme.textScale
        for (var s of [0.8, 1, 1.25, 1.5, 1.8, 2.7]) {
            for (var ts of [1, 1.1, 1.2]) {
                Theme.scale = s
                Theme.textScale = ts
                wait(0)
                compare(rm.width, rm.height, "at scale " + s + ", text " + ts)
                compare(rm.width % 2, 0, "whole even pixels at scale " + s + ", text " + ts)
            }
        }
        Theme.scale = scale
        Theme.textScale = text
    }

    // On a whole pixel, or its round edge blends differently from the top and bottom.
    function test_removeSitsOnAWholePixel() {
        var rm = find(row(4), function(c) { return c.Accessible.name === "Remove" })
        verify(rm)
        for (var s of [1, 1.25, 1.5, 1.8]) {
            Theme.scale = s
            wait(0)
            var p = rm.mapToItem(row(4), 0, 0)
            compare(p.x % 1, 0, "x at scale " + s)
            compare(p.y % 1, 0, "y at scale " + s)
        }
        Theme.scale = 1
    }

    function test_noRemoveWithoutRemove() {
        for (var i = 0; i < 4; ++i)
            verify(!find(row(i), function(c) { return c.Accessible.name === "Remove" }))
    }

    function test_tapThenKeyBringsFullLook() {
        keyInjector.mouseActive = true
        mouseClick(label(1))
        compare(list.currentIndex, 1)
        verify(row(1).cur)
        verify(!row(1).keyFocus)
        compare(row(1).background.color, Theme.fillRowSelected)
        keyInjector.mouseActive = false
        verify(row(1).keyFocus)
        compare(row(1).background.color, Theme.fillRow)
    }

    function test_rowAccessible() {
        compare(row(0).Accessible.role, Accessible.ListItem)
        compare(row(0).Accessible.name, "Night mode")
        compare(row(0).Accessible.description, "Evens out loud scenes")
    }
}
