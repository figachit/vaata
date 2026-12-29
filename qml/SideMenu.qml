pragma ComponentBehavior: Bound
import QtQuick

Modal {
    id: menu
    property var sections: []   // [{ k, t, n }]
    property string current
    property Item returnFocus: null
    signal chosen(string key)
    readonly property var icons: ({ movies: "film", shows: "tv", other: "folder" })

    accessibleName: qsTr("Menu")
    drawer: true
    backdrop: Theme.dimVideo
    cardWidth: Math.max(Theme.px(300), names.implicitWidth + Theme.px(170))

    function open(from) {
        returnFocus = from
        shown = true
        const at = Theme.categories.findIndex(function(c) { return c.k === current })
        const here = sections.some(function(s) { return s.k === current }) ? places.itemAt(at) : settingsRow
        here.forceActiveFocus()
    }
    function close() {
        if (!shown) return
        shown = false
        if (returnFocus) returnFocus.forceActiveFocus()
    }
    function choose(key) { close(); chosen(key) }
    onDismissed: close()
    // Its rows get their places with the next frame, and a key may come sooner.
    onVisibleChanged: if (visible) top.forceLayout()
    // The row in focus may have gone with its last title.
    onSectionsChanged: Qt.callLater(keepFocus)
    function keepFocus() {
        if (shown && rows.focused && !rows.focused.visible) settingsRow.forceActiveFocus()
    }

    // Unseen, only measured.
    Column {
        id: names
        visible: false
        Repeater {
            model: [qsTr("Search"), qsTr("Settings")].concat(menu.sections.map(function(s) { return s.t }))
            Label { required property string modelData; text: modelData; font.weight: Font.DemiBold }
        }
    }

    FocusGroup {
        id: rows
        anchors { fill: parent; leftMargin: Math.max(Theme.pad(14), Theme.safeX - Theme.pad(18)); rightMargin: Theme.pad(14)
                  topMargin: Theme.edgeTop - Theme.pad(4) }
        restore: false
        readonly property Item focused: Window.activeFocusItem
        Column {
            id: top
            width: parent.width
            spacing: Theme.pad(4)
            MenuRow {
                width: parent.width
                visible: menu.sections.length > 0
                text: qsTr("Search")
                icon.name: "search"
                hint: "Y"
                onActivated: menu.choose("search")
            }
            Repeater {
                id: places
                // Not the sections: a scan changes their numbers, and new rows would lose the focus.
                model: Theme.categories
                MenuRow {
                    required property var modelData
                    readonly property var place: menu.sections.find(function(s) { return s.k === modelData.k })
                    visible: place !== undefined
                    width: parent ? parent.width : 0
                    text: modelData.t
                    icon.name: menu.icons[modelData.k]
                    count: place ? String(place.n) : ""
                    here: modelData.k === menu.current
                    onActivated: menu.choose(modelData.k)
                }
            }
        }
        MenuRow {
            id: settingsRow
            width: parent.width
            anchors { bottom: parent.bottom; bottomMargin: Theme.hintStrip }
            text: qsTr("Settings")
            icon.name: "settings"
            onActivated: menu.choose("settings")
        }
        HintBar {
            id: hints
            inDialog: true
            visible: menu.shown
            anchors { left: parent.left; leftMargin: Theme.pad(18) }
            // As the hints under the grid.
            y: parent.height - Theme.hintStrip + Math.round((Theme.hintStrip - height) / 2)
            hints: [{ btn: "A", text: qsTr("Open") }, { btn: "B", text: qsTr("Close") }]
        }
    }

    onKeyPressed: (e) => {
        switch (e.key) {
        case Qt.Key_Escape: case Qt.Key_Back: case Qt.Key_Backspace: case Qt.Key_F3: case Qt.Key_Right:
        case Qt.Key_Menu: case Qt.Key_F10:
            if (!e.isAutoRepeat) close()
            break
        case Qt.Key_F1: case Qt.Key_Slash:
            if (sections.length > 0) choose("search")
            break
        default: app.keyMissed(e)
        }
        e.accepted = true
    }
}
