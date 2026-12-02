import QtQuick
import QtTest
import KinazalaUnderTest

// The Settings row list with keys: ◀ ▶ step a value, and ◀ past a library folder's first type moves to its Remove
// button, from where A or Space removes and another ◀ goes back to the categories.
TestCase {
    id: tc
    name: "FormList"
    width: 900
    height: 600
    visible: true
    when: windowShown

    property var calls: []
    function log(c) { calls = calls.concat([c]) }
    property int kind: 0
    readonly property var folderRow: ({ label: "Movies", detail: "/media/Movies", adjustable: true,
        value: function() { return ["Auto", "Movies"][tc.kind] },
        adjust: function(d) { if (tc.kind + d < 0 || tc.kind + d > 1) return false; tc.kind += d; tc.log("adjust:" + d); return true },
        remove: function() { tc.log("remove") } })
    readonly property var selectRow: ({ label: "Text size", adjustable: true,
        value: function() { return ["Auto", "Default", "Large"][tc.kind] },
        options: function() { return ["Auto", "Default", "Large"] },
        choose: function(i) { tc.log("choose:" + i) },
        adjust: function(d) { if (tc.kind + d < 0 || tc.kind + d > 2) return false; tc.kind += d; tc.log("adjust:" + d); return true } })
    readonly property var folderSelectRow: ({ label: "Movies", detail: "/media/Movies", adjustable: true,
        value: function() { return ["Auto", "Movies"][tc.kind] },
        options: function() { return ["Auto", "Movies"] },
        choose: function(i) { tc.log("choose:" + i) },
        adjust: function(d) { tc.kind += d; tc.log("adjust:" + d); return true },
        remove: function() { tc.log("remove") } })
    readonly property var plainRow: ({ label: "Add folder…", action: function() { tc.log("action") } })

    FormList { id: list; width: 800; height: 560; focus: true }
    SignalSpy { id: backs; target: list; signalName: "back" }
    SignalSpy { id: ups; target: list; signalName: "upFromTop" }

    function init() {
        calls = []
        kind = 0
        keyInjector.mouseActive = false
        list.model = [folderRow, plainRow]
        wait(0)
        list.currentIndex = 0
        list.forceActiveFocus()
        backs.clear()
        ups.clear()
    }
    function removeButton() {
        function find(item) {
            for (var i = 0; i < item.children.length; ++i) {
                var c = item.children[i]
                if (c.visible && c.Accessible.name === "Remove") return c
                var d = find(c)
                if (d) return d
            }
            return null
        }
        return find(list.itemAtIndex(0))
    }

    function test_leftPastFirstReachesTrash() {
        keyClick(Qt.Key_Left)
        verify(list.onRemove)
        verify(removeButton().keyLit, "the trash is drawn as focused")
        compare(backs.count, 0)
        compare(calls, [])
    }
    function test_leftStepsValue() {
        kind = 1
        keyClick(Qt.Key_Left)
        compare(calls, ["adjust:-1"])
        verify(!list.onRemove)
    }
    function test_leftAgainGoesBack() {
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Left)
        verify(!list.onRemove)
        compare(backs.count, 1)
    }
    function test_leftOnPlainRowGoesBack() {
        list.currentIndex = 1
        keyClick(Qt.Key_Left)
        verify(!list.onRemove)
        compare(backs.count, 1)
    }
    function test_rightReturnsToValue() {
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Right)
        verify(!list.onRemove)
        compare(calls, [])
    }
    function test_enterAndSpaceRemove() {
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Return)
        keyClick(Qt.Key_Space)
        compare(calls, ["remove", "remove"])
    }
    // The current row holds the focus, and as a button it would take Space as a click on itself: Space is the list's.
    function test_spaceFlipsSwitch() {
        list.model = [{ label: "Night mode", toggle: function() { return false }, action: function() { tc.log("action") } }]
        wait(0)
        list.currentIndex = 0
        keySender.send(Qt.Key_Space, true, false)
        compare(calls, [], "Space acts on its release")
        keySender.send(Qt.Key_Space, false, true)
        keySender.send(Qt.Key_Space, true, true)
        keySender.send(Qt.Key_Space, false, false)
        compare(calls, ["action"])
    }
    function selectOf(i) {
        function find(item) {
            for (var k = 0; k < item.children.length; ++k) {
                var c = item.children[k]
                if (c.visible && c.Accessible.role === Accessible.ComboBox) return c
                var d = find(c)
                if (d) return d
            }
            return null
        }
        return find(list.itemAtIndex(i))
    }
    function test_enterOpensSelect() {
        list.model = [selectRow]
        wait(0)
        list.currentIndex = 0
        keyClick(Qt.Key_Return)
        tryVerify(function() { return selectOf(0).listOpen })
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        compare(calls, ["choose:1"])
        tryVerify(function() { return !selectOf(0).listOpen })
        verify(list.activeFocus)
    }
    function test_spaceOpensSelect() {
        list.model = [selectRow]
        wait(0)
        list.currentIndex = 0
        keyClick(Qt.Key_Space)
        tryVerify(function() { return selectOf(0).listOpen })
    }
    function test_escapeClosesTheListOnly() {
        list.model = [selectRow]
        wait(0)
        list.currentIndex = 0
        keyClick(Qt.Key_Return)
        tryVerify(function() { return selectOf(0).listOpen })
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !selectOf(0).listOpen })
        compare(backs.count, 0)
        verify(list.activeFocus)
    }
    // A closed select is not worked with the arrows: it opens first (A, Space or a click), and then they pick.
    function test_leftOnASelectRowDoesNotStep() {
        list.model = [selectRow]
        wait(0)
        list.currentIndex = 0
        kind = 1
        keyClick(Qt.Key_Left)
        compare(calls, [])
        compare(kind, 1)
        compare(backs.count, 1, "◀ goes back to the categories, as on any row with nothing to step")
        verify(!selectOf(0).listOpen)
    }
    function test_rightOnASelectRowDoesNothing() {
        list.model = [selectRow]
        wait(0)
        list.currentIndex = 0
        keyClick(Qt.Key_Right)
        compare(calls, [])
        compare(kind, 0)
        verify(!selectOf(0).listOpen)
    }
    function test_leftOnAFolderSelectReachesTrash() {
        list.model = [folderSelectRow]
        wait(0)
        list.currentIndex = 0
        keyClick(Qt.Key_Left)
        verify(list.onRemove)
        compare(calls, [])
        keyClick(Qt.Key_Right)
        verify(!list.onRemove)
        compare(calls, [], "▶ goes back to the row and changes nothing")
    }
    function test_rebuildClosesTheList() {
        list.model = [selectRow]
        wait(0)
        list.currentIndex = 0
        keyClick(Qt.Key_Return)
        tryVerify(function() { return selectOf(0).listOpen })
        list.model = [selectRow, plainRow]
        wait(100)
        verify(list.activeFocus, "focus is back on the list")
        verify(list.currentIndex >= 0 && list.currentIndex < list.count)
        keyClick(Qt.Key_Down)
        compare(list.currentIndex, 1)
    }
    function test_upFromTopSaysSo() {
        keyClick(Qt.Key_Up)
        compare(ups.count, 1)
        compare(list.currentIndex, 0)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Up)
        compare(ups.count, 1, "not from the second row")
        compare(list.currentIndex, 0)
    }
    function test_f2StillRemoves() {
        keyClick(Qt.Key_F2)
        compare(calls, ["remove"])
    }
    function test_movingLeavesTrash() {
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Down)
        verify(!list.onRemove)
        keyClick(Qt.Key_Left)
        compare(backs.count, 1)
    }
    // A folder removed or the rows rebuilt: no trash is left focused on whatever row took its place.
    function test_newModelLeavesTrash() {
        keyClick(Qt.Key_Left)
        list.model = [plainRow]
        verify(!list.onRemove)
    }
    function test_losingFocusLeavesTrash() {
        keyClick(Qt.Key_Left)
        tc.forceActiveFocus()
        verify(!list.onRemove)
    }
    function test_clickLeavesTrash() {
        keyClick(Qt.Key_Left)
        list.select(1)
        verify(!list.onRemove)
    }
    function test_escapeGoesBack() {
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Escape)
        verify(!list.onRemove)
        compare(backs.count, 1)
    }
}
