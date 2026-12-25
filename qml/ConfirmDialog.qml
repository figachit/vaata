import QtQuick

// Modal choice dialog. open(title, message, [{text, action}], cancelAction, options): the main action first, Cancel
// (action: null) last; see DialogActions for how they are laid out.
// options: {art: an Illustration name above the title, error: true for a problem (the illustration's detail in red),
// plain: true for a list of equal items, where the first is not the main action, detail: text set apart under the
// message (file paths), detailFirst: true to put it between the title and the message}. A choice with hold: true is done by holding A (or the pointer) down until its fill is full
// (holdTime in ms, default Theme.holdTime); a tap does nothing.
Dialog {
    id: root
    property var onCancel: null
    property Item returnFocus: null
    // Many paths (deleting every version of a movie): all of them can be read, ▲▼ scroll. A few stand in the text.
    property string paths: ""
    bodyHeight: paths !== "" ? Math.min(pathList.height, Theme.px(200)) : 0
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
        // Opened again while shown, the focus is the dialog's own button: keep the page's item.
        if (!shown) returnFocus = parent.Window.activeFocusItem
        shown = true
        actionList.focusFirst()
    }
    function close() {
        shown = false
        if (returnFocus && returnFocus.visible) returnFocus.forceActiveFocus()
        // That item is gone or hidden (the page changed under the dialog).
        else app.focusPage()
    }
    onPicked: (act) => { close(); if (act) act() }
    onCancelled: { const c = onCancel; close(); if (c) c() }
}
