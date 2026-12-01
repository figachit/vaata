pragma ComponentBehavior: Bound
import QtQuick

// Settings → About → Licenses and credits: the notice TMDB asks for, then what the app is built from as a compact list
// of name, version and license. ▲▼ scroll a list too long for the screen; A or B closes.
Modal {
    id: root
    accessibleName: qsTr("Licenses and credits")
    cardWidth: Math.min(root.width - Theme.gutter * 2, Theme.even(Theme.px(560) * Theme.textScale))
    cardHeight: Math.min(root.height - Theme.px(48), head.height + body.height + footer.height + root.inset + root.section)
    property var credits: []
    property Item returnFocus: null

    function open() {
        credits = about.credits()
        returnFocus = parent.Window.activeFocusItem
        flick.contentY = 0
        shown = true
        closeBtn.forceActiveFocus()
    }
    onDismissed: close()
    function close() {
        shown = false
        if (returnFocus) returnFocus.forceActiveFocus()
    }

    Column {
        id: head
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: root.inset }
        spacing: Theme.gap(10)
        Text {
            width: parent.width
            text: qsTr("Licenses and credits")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontTitle
            font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
        Text {
            width: parent.width
            text: qsTr("Titles and artwork come from TMDB, online subtitles from OpenSubtitles.com. This product uses the TMDB API but is not endorsed or certified by TMDB.")
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontCaption
            lineHeight: 1.15
            wrapMode: Text.Wrap
        }
    }

    Flickable {
        id: flick
        anchors { left: head.left; right: head.right; top: head.bottom; topMargin: root.section; bottom: footer.top }
        contentHeight: body.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: body
            width: flick.width
            Repeater {
                model: root.credits
                // One line each, in three columns that line up down the list.
                Item {
                    id: row
                    required property var modelData
                    width: body.width
                    height: Theme.even(Theme.fontCaption * 1.9)
                    Text {
                        width: Math.round(parent.width * 0.38)
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.name
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontCaption
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        x: Math.round(parent.width * 0.40)
                        width: Math.round(parent.width * 0.22)
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.version
                        color: Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontCaption
                        font.features: { "tnum": 1 }
                        elide: Text.ElideRight
                    }
                    Text {
                        x: Math.round(parent.width * 0.64)
                        width: parent.width - x
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.license
                        color: Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontCaption
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    Item {
        id: footer
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: closeBtn.height + root.section + root.inset
        // A hint that more is below, when the list is longer than the box.
        Scrim {
            anchors { left: parent.left; right: parent.right; bottom: parent.top }
            height: Theme.px(28)
            visible: !flick.atYEnd
            tone: Theme.surface
            from: 0
            to: 1
        }
        Button {
            id: closeBtn
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: root.inset }
            primary: true
            text: qsTr("Close")
            onActivated: root.close()
            Keys.onUpPressed: flick.contentY = Math.max(0, flick.contentY - Theme.px(120))
            Keys.onDownPressed: flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height), flick.contentY + Theme.px(120))
        }
    }

    // Nothing reaches the page behind: L1 / R1 would change its section.
    onKeyPressed: (e) => {
        if (e.key === Qt.Key_Escape) { e.accepted = true; if (!e.isAutoRepeat) root.close(); return }
        if (!e.isAutoRepeat && (e.key === Qt.Key_Back || e.key === Qt.Key_Backspace)) root.close()
        e.accepted = true
    }
}
