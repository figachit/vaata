pragma ComponentBehavior: Bound
import QtQuick

// Settings → About → Licenses and credits: the notice TMDB asks for, then what the app is built from as a compact list
// of name, version and license. ▲▼ scroll a list too long for the screen; A or B closes.
Dialog {
    id: root
    title: qsTr("Licenses and credits")
    message: qsTr("Titles and artwork come from TMDB, online subtitles from OpenSubtitles.com. This product uses the TMDB API but is not endorsed or certified by TMDB.")
    size: "medium"
    bodyHeight: body.height
    actions: [{ text: qsTr("Close"), action: null }]
    property var credits: []
    property Item returnFocus: null

    function open() {
        credits = about.credits()
        returnFocus = parent.Window.activeFocusItem
        flick.toTop()
        shown = true
        actionList.focusFirst()
    }
    onCancelled: close()
    onPicked: close()
    function close() {
        shown = false
        if (returnFocus) returnFocus.forceActiveFocus()
    }

    ScrollPane {
        id: flick
        anchors.fill: parent
        contentHeight: body.height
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
                    Label {
                        role: "caption"
                        width: Math.round(parent.width * 0.38)
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.name
                        color: Theme.text
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Label {
                        role: "caption"
                        x: Math.round(parent.width * 0.40)
                        width: Math.round(parent.width * 0.22)
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.version
                        font.features: { "tnum": 1 }
                        elide: Text.ElideRight
                    }
                    Label {
                        role: "caption"
                        x: Math.round(parent.width * 0.64)
                        width: parent.width - x
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.license
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    // A hint that more is below, when the list is longer than the box.
    Scrim {
        parent: root.card
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: root.inset + root.actionList.height + root.section }
        height: Theme.px(28)
        visible: !flick.atYEnd
        tone: Theme.surface
        from: 0
        to: 1
    }

    // ▲▼ scroll a list too long for the box. Nothing reaches the page behind: L1 / R1 would change its section.
    onKeyPressed: (e) => {
        if (e.key === Qt.Key_Up) flick.scrollBy(-1)
        else if (e.key === Qt.Key_Down) flick.scrollBy(1)
        e.accepted = true
    }
}
