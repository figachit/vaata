pragma ComponentBehavior: Bound
import QtQuick

// Modal choice dialog. open(title, message, [{text, action}], cancelAction, options)
// options: {art: an Illustration name above the title, error: true for a
// problem (the illustration's detail in red), plain: true for a list of equal
// items, where the first is not the main action, detail: text set apart under
// the message (file paths)}. A choice with hold: true is done by holding A (or
// the pointer) down until its fill is full (holdTime in ms, default Theme.holdTime); a tap does nothing.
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
    property string detail

    z: 900
    accessibleName: title

    function open(t, msg, list, cancel, opts) {
        if (opts && opts.error) sounds.notify("error")
        art = opts && opts.art ? opts.art : ""
        error = !!(opts && opts.error)
        plain = !!(opts && opts.plain)
        detail = opts && opts.detail ? opts.detail : ""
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
        let c = root.onCancel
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
            lineHeight: 1.2
            // Long paths have no spaces to break at.
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            maximumLineCount: 12
            elide: Text.ElideRight
        }
        // Paths and the like, apart from the sentence: left aligned, smaller, on a quiet tile.
        Rectangle {
            visible: root.detail !== ""
            width: parent.width
            height: detailText.implicitHeight + 2 * Theme.pad(12)
            radius: Theme.radius
            color: Theme.fillSubtle
            Text {
                id: detailText
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: Theme.pad(14); rightMargin: Theme.pad(14) }
                text: root.detail
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
                lineHeight: 1.25
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                maximumLineCount: 6
                elide: Text.ElideRight
            }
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
                id: choice
                required property var modelData
                required property int index
                readonly property bool hold: modelData.hold === true
                property real progress: 0
                width: buttons.width
                text: modelData.text
                danger: modelData.danger === true
                // The main action is lit amber while it has focus only: at rest every button looks the same.
                primary: activeFocus && (modelData.primary !== undefined ? modelData.primary : !root.plain && index === 0 && !danger)
                // The gamepad glyph (B for Cancel, A for a hold) is shown only as extra help.
                hint: hold ? "A" : modelData.action === null ? "B" : ""
                hintOnDemand: true
                focus: ListView.isCurrentItem
                function choose() {
                    const act = modelData.action
                    root.close()
                    if (act) act()
                }
                function stopHold() { fill.stop(); progress = 0 }
                holdKeys: hold
                onKeyHeld: (repeat) => { if (!repeat) fill.restart() }
                onKeyReleased: stopHold()
                onActiveFocusChanged: if (!activeFocus) stopHold()
                // A click on a hold button does nothing: the pointer holds too (below).
                onActivated: if (!hold) choose()
                NumberAnimation { id: fill; target: choice; property: "progress"; from: 0; to: 1; duration: choice.modelData.holdTime || Theme.holdTime; onFinished: choice.choose() }
                // The hold's progress: the pill fills from the left..
                Rectangle {
                    visible: choice.progress > 0
                    height: parent.height
                    width: Math.max(height, Math.round(parent.width * choice.progress))
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.28)
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: choice.hold
                    visible: choice.hold
                    onPressed: { choice.forceActiveFocus(); fill.restart() }
                    onReleased: choice.stopHold()
                    onCanceled: choice.stopHold()
                }
            }
        }
    }

    // B, as on every panel: Escape (the gamepad), Back and Backspace.
    onKeyPressed: (e) => {
        if (e.key !== Qt.Key_Escape && e.key !== Qt.Key_Back && e.key !== Qt.Key_Backspace) return
        e.accepted = true
        if (e.isAutoRepeat) return
        let c = onCancel
        close()
        if (c) c()
    }
}
