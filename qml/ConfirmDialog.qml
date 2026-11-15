import QtQuick

// Modal choice dialog. open(title, message, [{text, action}], cancelAction, options)
// options: {art: an Illustration name above the title, error: true for a
// problem (the illustration's detail in red), plain: true for a list of equal
// items, where the first is not the main action}.
Modal {
    id: root
    cardWidth: Math.max(Theme.px(420), buttons.width + 2 * inset)
    cardHeight: col.implicitHeight + 2 * inset
    property string title
    property string message
    property var choices: []
    property var onCancel: null
    property Item returnFocus: null
    property string art: ""
    property bool error: false
    property bool plain: false

    z: 900

    function open(t, msg, list, cancel, opts) {
        if (opts && opts.error) sounds.notify("error")
        art = opts && opts.art ? opts.art : ""
        error = !!(opts && opts.error)
        plain = !!(opts && opts.plain)
        title = t
        message = msg || ""
        choices = list
        onCancel = cancel || null
        // Opened again while shown, the focus is the dialog's own button: keep the page's item.
        if (!shown) returnFocus = parent.Window.activeFocusItem
        shown = true
        buttons.currentIndex = 0
        buttons.forceActiveFocus()
    }
    onDismissed: {
        var c = root.onCancel
        root.close()
        if (c) c()
    }
    function close() {
        shown = false
        if (returnFocus && returnFocus.visible) returnFocus.forceActiveFocus()
        // That item is gone or hidden (the page changed under the dialog).
        else app.focusPage()
    }

    Column {
        id: col
        x: root.inset
        y: root.inset
        spacing: root.section
        width: parent.width - 2 * root.inset
        Illustration {
            visible: root.art !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            name: root.art
            tone: root.error ? Theme.danger : Theme.accent
            size: Theme.px(88)
        }
        Text {
            width: parent.width
            text: root.title
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontTitle
            font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
        Text {
            width: parent.width
            visible: text !== ""
            text: root.message
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            horizontalAlignment: Text.AlignHCenter
            // Long paths have no spaces to break at.
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            maximumLineCount: 12
            elide: Text.ElideRight
        }
        ListView {
            id: buttons
            anchors.horizontalCenter: parent.horizontalCenter
            orientation: ListView.Vertical
            width: Theme.px(340)
            height: contentHeight
            spacing: Theme.pad(10)
            interactive: false
            keyNavigationEnabled: true
            model: root.choices
            keyNavigationWraps: true
            delegate: Button {
                width: buttons.width
                text: modelData.text
                danger: modelData.danger === true
                primary: !root.plain && index === 0 && !danger
                // B closes the dialog like Cancel; shown only as extra help.
                hint: modelData.action === null ? "B" : ""
                hintOnDemand: true
                focus: ListView.isCurrentItem
                onActivated: {
                    var act = modelData.action
                    root.close()
                    if (act) act()
                }
            }
        }
    }

    Keys.onEscapePressed: (e) => {
        if (e.isAutoRepeat) return
        var c = onCancel
        close()
        if (c) c()
    }
}
