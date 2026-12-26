pragma ComponentBehavior: Bound
import QtQuick

Dialog {
    id: root
    title: root.report ? qsTr("Problem report") : qsTr("Logs")
    message: root.report ? qsTr("Names, folders and keys are hidden. Nothing is sent: read it, then add it to your bug report.")
                         : root.previous ? qsTr("The run before this one.") : qsTr("This run, so far.")
    size: "large"
    bodyHeight: Math.min(Theme.px(420), body.implicitHeight)
    actions: root.report
             ? [{ text: qsTr("Save to Documents"), action: function() { root.save() } }]
               // What is copied in Gaming Mode can't be pasted anywhere.
               .concat(gamingMode ? [] : [{ text: qsTr("Copy"), action: function() { about.copyReport(root.text); app.toast(qsTr("Report copied")); root.close() } }])
               .concat([{ text: qsTr("Close"), action: null }])
             : [{ text: root.previous ? qsTr("This run") : qsTr("Run before"), action: function() { root.previous = !root.previous; root.load() } },
              { text: qsTr("Close"), action: null }]
    property bool report: false
    property bool previous: false
    property string text: ""
    property Item returnFocus: null

    function load() {
        text = report ? about.report() : about.logTail(previous) || qsTr("Nothing logged.")
        if (report) flick.toTop()
        else flick.toEnd()
    }
    function save() {
        const path = about.saveReport(text)
        app.toast(path ? qsTr("Saved to Documents: %1").arg(path.split("/").pop()) : qsTr("Couldn't save the report. The disk may be full."))
        if (path) close()
    }
    function open(asReport) {
        report = asReport === true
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
            font.family: "monospace"   // own font: a log lines up in columns
            wrapMode: Text.WrapAnywhere
        }
    }

    onKeyPressed: (e) => {
        if (e.key === Qt.Key_Up) flick.scrollBy(-1)
        else if (e.key === Qt.Key_Down) flick.scrollBy(1)
        e.accepted = true
    }
}
