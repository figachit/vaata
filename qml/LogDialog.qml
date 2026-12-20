pragma ComponentBehavior: Bound
import QtQuick

// Settings → About → Logs: the end of the app's log, for finding out what went wrong on a device with no file manager
// (Gaming Mode). Opens on the run before this one when that ended badly, as the crash is in it. ▲▼ scroll; B closes.
Dialog {
    id: root
    title: qsTr("Logs")
    message: root.previous ? qsTr("The run before this one.") : qsTr("This run, so far.")
    size: "large"
    bodyHeight: Math.min(Theme.px(420), body.implicitHeight)
    actions: [{ text: root.previous ? qsTr("This run") : qsTr("Run before"), action: function() { root.previous = !root.previous; root.load() } },
              { text: qsTr("Close"), action: null }]
    property bool previous: false
    property string text: ""
    property Item returnFocus: null

    function load() {
        text = about.logTail(previous) || qsTr("Nothing logged.")
        flick.toEnd()
    }
    function open() {
        previous = about.lastRunEndedBadly()
        returnFocus = parent.Window.activeFocusItem
        load()
        shown = true
        actionList.focusFirst()
    }
    onCancelled: close()
    onPicked: (a) => { if (a) a(); else close() }
    function close() {
        shown = false
        if (returnFocus) returnFocus.forceActiveFocus()
    }

    ScrollPane {
        id: flick
        anchors.fill: parent
        contentHeight: body.implicitHeight
        Label {
            id: body
            role: "caption"
            width: flick.width
            text: root.text
            font.family: "monospace"
            wrapMode: Text.WrapAnywhere
        }
    }

    onKeyPressed: (e) => {
        if (e.key === Qt.Key_Up) flick.scrollBy(-1)
        else if (e.key === Qt.Key_Down) flick.scrollBy(1)
        e.accepted = true
    }
}
