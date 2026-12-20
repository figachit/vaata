import QtQuick

// A short list to pick one from, beside a trailer: its captions, or its picture sizes. Moving only highlights; A picks
// and the panel stays open so the result shows. With `withLook` the list ends in Appearance, the same subtitle settings
// as the player's. B goes back, then closes.
SidePanel {
    id: panel
    // [{id, label, detail}], and the id that is on now.
    property var choices: []
    property string current: ""
    property bool withLook: false
    signal chosen(string id)
    SubtitleLook { id: look }
    signal closed()
    property MpvItem mpv
    hintRoom: hint.shown ? hint.height + Theme.px(12) : 0
    bodyHeight: pageHeight + hintRoom
    onDismissRequested: close()

    function show() {
        resetPages()
        open = true
        list.focusStart()
    }
    function close() { open = false; closed() }
    // keep: coming back down from the title keeps the row you left, not the selected one
    function focusPage(keep) {
        if (!open) return
        if (page === "look") lookList.forceActiveFocus()
        else keep ? list.forceActiveFocus() : list.focusStart()
    }
    onPageChanged: Qt.callLater(focusPage)
    onFocusPageRequested: focusPage(true)

    readonly property var rows: {
        const r = choices.map(function(c) {
            return { id: c.id, kind: "opt", label: c.label, detail: c.detail || "", selected: function() { return panel.current === c.id } }
        })
        if (withLook) {
            r.push({ id: "-sep", kind: "separator" })
            r.push({ id: "-look", label: qsTr("Appearance"), chevron: true, value: function() { return look.summary() } })
        }
        return r
    }

    PanelPage {
        host: panel
        name: "root"
        wanted: list.contentHeight
        PanelList {
            id: list
            anchors.fill: parent
            onUpAtTop: panel.focusCrumb()
            rows: panel.rows
            onActivated: (row) => { if (row.id === "-look") panel.push("look", qsTr("Appearance")); else panel.chosen(row.id) }
        }
    }
    PanelPage {
        host: panel
        name: "look"
        wanted: lookList.contentHeight
        PanelList {
            id: lookList
            anchors.fill: parent
            onUpAtTop: panel.focusCrumb()
            rows: look.rows
            onAdjusted: (row, dir) => { if (row.id !== "reset" && row.id !== "place") look.adjust(row.id, dir) }
            onActivated: (row) => { if (row.id === "reset") look.reset(panel.mpv); else look.adjust(row.id, 1) }
        }
    }

    HintBar {
        id: hint
        visible: shown
        anchors { left: parent.left; leftMargin: Theme.pad(8); bottom: parent.bottom }
        hints: panel.page === "look" ? [{ btn: "◀▶", text: qsTr("Change") }, { btn: "B", text: qsTr("Back") }]
                                     : [{ btn: "A", text: qsTr("Choose") }, { btn: "B", text: qsTr("Close") }]
    }

    // Space selects here, as Enter does: the player's play and pause is for the video.
    Keys.onReleased: (e) => { if (e.key === Qt.Key_Space) { keyInjector.spaceAsEnter(false, e.isAutoRepeat); e.accepted = true } }
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Space) keyInjector.spaceAsEnter(true, e.isAutoRepeat)
        else if (e.key === Qt.Key_Escape || e.key === Qt.Key_Back || e.key === Qt.Key_Backspace) { if (!e.isAutoRepeat && !pop()) close() }
        else if (e.key === Qt.Key_Up && depth > 0) focusCrumb()
        else app.keyMissed(e)
        // Keep every key inside the panel (see SubtitlePanel).
        e.accepted = true
    }
}
