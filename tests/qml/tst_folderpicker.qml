import QtQuick
import QtTest
import AppUnderTest

TestCase {
    id: tc
    name: "FolderPicker"
    width: 1280
    height: 800
    visible: true
    when: windowShown

    Component { id: pickerComp; FolderPicker { width: tc.width; height: tc.height } }

    function make(start) {
        const page = createTemporaryObject(pickerComp, tc, { path: start })
        page.forceActiveFocus()
        app.backs = 0
        return page
    }

    function test_backClosesAtTheStart() {
        const page = make("/films/Heat")
        keyClick(Qt.Key_Escape)
        compare(app.backs, 1)
        compare(page.path, "/films/Heat")
    }
    function test_backRetracesTheWay() {
        const page = make("/films")
        page.open("/films/a")
        page.open("/films/a/b")
        page.open("/films/a")
        keyClick(Qt.Key_Escape)
        compare(page.path, "/films/a/b")
        keyClick(Qt.Key_Escape)
        compare(page.path, "/films/a")
        keyClick(Qt.Key_Escape)
        compare(page.path, "/films")
        compare(app.backs, 0)
        keyClick(Qt.Key_Escape)
        compare(app.backs, 1)
    }
    function test_backToPlaces() {
        const page = make("")
        page.open("/home/u")
        keyClick(Qt.Key_Escape)
        compare(page.path, "")
        compare(app.backs, 0)
        keyClick(Qt.Key_Escape)
        compare(app.backs, 1)
    }
}
