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
    z: 900

    function open(t, msg, list, cancel, opts) {
        if (opts && opts.error) sounds.notify("error")
        art = opts && opts.art ? opts.art : ""
        error = !!(opts && opts.error)
        plain = !!(opts && opts.plain)
        detail = opts && opts.detail ? opts.detail : ""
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
