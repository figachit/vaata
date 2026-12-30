import QtQuick

Dialog {
    id: root
    property var onCancel: null
    property Item returnFocus: null
    property string paths: ""
    // Stays open after an answer, for what comes next.
    property bool stays: false
    // Gives { value, text }, a value below 0 while the end is not known.
    property var progress: null
    bodyHeight: progress ? progressBox.height : paths !== "" ? Math.min(pathList.height, Theme.px(200)) : 0
    ScrollPane {
        id: pathPane
        anchors.fill: parent
        contentHeight: pathList.height
        layer.enabled: pathEdges.active
        layer.effect: pathEdges.effect
        Label {
            id: pathList
            role: "caption"
            width: pathPane.width
            text: root.paths
            color: Theme.textDim
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        }
    }
    Loader {
        id: progressBox
        width: parent.width
        active: root.progress !== null
        visible: active
        sourceComponent: Column {
            id: box
            readonly property var now: root.progress ? root.progress() : ({ value: 0, text: "" })
            spacing: Theme.pad(12)
            Spinner { visible: box.now.value < 0; anchors.horizontalCenter: parent.horizontalCenter }
            Rectangle {
                visible: box.now.value >= 0
                width: parent.width
                height: Theme.even(Theme.px(6))
                radius: height / 2
                color: Theme.track
                Accessible.role: Accessible.ProgressBar
                Accessible.name: box.now.text
                Rectangle {
                    width: Math.max(height, Math.round(parent.width * Math.min(1, box.now.value)))
                    height: parent.height
                    radius: height / 2
                    color: Theme.accent
                }
            }
            Label {
                role: "body"
                width: parent.width
                text: box.now.text
                color: Theme.textDim
                font.features: { "tnum": 1 }
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
        }
    }
    EdgeMask { id: pathEdges; view: pathPane; vertical: true }
    onKeyPressed: (e) => {
        if (paths !== "" && (e.key === Qt.Key_Up || e.key === Qt.Key_Down)) { pathPane.scrollBy(e.key === Qt.Key_Up ? -1 : 1); e.accepted = true }
    }
    z: 900

    function open(t, msg, list, cancel, opts) {
        if (opts && opts.error) sounds.notify("error")
        art = opts && opts.art ? opts.art : ""
        error = !!(opts && opts.error)
        plain = !!(opts && opts.plain)
        stays = !!(opts && opts.stays)
        progress = opts && opts.progress ? opts.progress : null
        const note = opts && opts.detail ? opts.detail : ""
        const many = note.split("\n").length > 3
        detail = many ? "" : note
        paths = many ? note : ""
        pathPane.toTop()
        detailFirst = !!(opts && opts.detailFirst)
        title = t
        message = msg || ""
        actions = list
        onCancel = cancel || null
        // Opened again while shown, the focus is the dialog's own button.
        if (!shown) returnFocus = parent.Window.activeFocusItem
        shown = true
        actionList.focusFirst()
    }
    function close() {
        shown = false
        if (returnFocus && returnFocus.visible) returnFocus.forceActiveFocus()
        // The page may have changed under the dialog.
        else app.focusPage()
    }
    onPicked: (act) => { if (!stays || !act) close(); if (act) act() }
    onCancelled: { const c = onCancel; close(); if (c) c() }
}
