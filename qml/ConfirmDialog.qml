import QtQuick

// Modal choice dialog. open(title, message, [{text, action}], cancelAction, options)
// options: {art: an Illustration name above the title, error: true for a
// problem (the illustration's detail in red)}.
FocusScope {
    id: root
    property string title
    property string message
    property var choices: []
    property var onCancel: null
    property Item returnFocus: null
    property string art: ""
    property bool error: false

    anchors.fill: parent
    // Fades in with the box settling from slightly small; closes faster.
    // Visible (so it can take focus) the moment it opens; takes no input
    // while it fades out.
    property bool shown: false
    onShownChanged: sounds.play(shown ? "menu-open" : "menu-close")
    visible: shown || opacity > 0
    enabled: shown
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: root.shown ? 180 : 120 } }
    z: 900

    function open(t, msg, list, cancel, opts) {
        if (opts && opts.error) sounds.notify("error")
        art = opts && opts.art ? opts.art : ""
        error = !!(opts && opts.error)
        title = t
        message = msg || ""
        choices = list
        onCancel = cancel || null
        returnFocus = parent.Window.activeFocusItem
        shown = true
        buttons.currentIndex = 0
        buttons.forceActiveFocus()
    }
    function close() {
        shown = false
        if (returnFocus) returnFocus.forceActiveFocus()
    }

    Rectangle { anchors.fill: parent; color: Theme.scrim }
    MouseArea {
        anchors.fill: parent
        onClicked: {
            var c = root.onCancel
            root.close()
            if (c) c()
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.max(Theme.px(420), buttons.width + Theme.px(64))
        height: col.implicitHeight + Theme.px(56)
        radius: Theme.radius * 2
        color: Theme.surface
        scale: root.shown || Theme.reduceMotion ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: root.shown ? 200 : 120; easing.type: Theme.enterEasing } }
        MouseArea { anchors.fill: parent } // clicks on the box don't cancel

        Column {
            id: col
            anchors.centerIn: parent
            spacing: Theme.px(20)
            width: parent.width - Theme.px(64)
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
                spacing: Theme.px(10)
                interactive: false
                keyNavigationEnabled: true
                model: root.choices
                keyNavigationWraps: true
                delegate: Button {
                    width: buttons.width
                    text: modelData.text
                    danger: modelData.danger === true
                    primary: index === 0 && !danger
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
    }

    Keys.onEscapePressed: {
        var c = onCancel
        close()
        if (c) c()
    }
}
