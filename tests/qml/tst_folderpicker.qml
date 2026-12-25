import QtQuick
import QtTest
import AppUnderTest

// The file browser's Back: it goes back along the folders you opened, like a browser, and closes where it started.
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

    // Opened in a title's folder: one B closes it.
    function test_backClosesAtTheStart() {
        const page = make("/films/Heat")
        keyClick(Qt.Key_Escape)
        compare(app.backs, 1)
        compare(page.path, "/films/Heat")
    }
    // Into two folders and up one: B retraces each step, then closes.
    function test_backRetracesTheWay() {
        const page = make("/films")
        page.open("/films/a")
        page.open("/films/a/b")
        page.open("/films/a")   // Up one level is a step too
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
    // From the places list (adding a library folder), back from a place returns to the list, then closes.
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
