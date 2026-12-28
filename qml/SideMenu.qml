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
        for (let i = 0; i < places.count; ++i)
            if (menu.sections[i].k === current) { places.itemAt(i).forceActiveFocus(); return }
        settingsRow.forceActiveFocus()
    }
    function close() {
        if (!shown) return
        shown = false
        if (returnFocus) returnFocus.forceActiveFocus()
    }
    function choose(key) { close(); chosen(key) }
    onDismissed: close()

    component Entry: Button {
        property string count
        property bool here: false
        width: parent ? parent.width : 0
        height: Theme.navRowH
        quiet: true
        atLeft: true
        dimRest: !here
        activeFocusOnTab: true
        Accessible.role: Accessible.MenuItem
        Accessible.name: count !== "" ? text + ", " + count : text
        Rectangle {
            id: dot
            visible: parent.here
            anchors { right: parent.right; rightMargin: Theme.pad(18); verticalCenter: parent.verticalCenter }
            width: Theme.px(8)
            height: width
            radius: height / 2
            color: Theme.accent
        }
        Label {
            role: "caption"
            anchors { right: parent.right; rightMargin: Theme.pad(18) + Theme.px(8) + Theme.pad(10); verticalCenter: parent.verticalCenter }
            text: parent.count
            color: parent.solid ? Theme.inkOnLight : Theme.textDim
        }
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
                  topMargin: Theme.edgeTop - Theme.pad(4); bottomMargin: Theme.edgeTop - Theme.pad(4) }
        restore: false
        Column {
            width: parent.width
            spacing: Theme.pad(4)
            Entry {
                visible: menu.sections.length > 0
                text: qsTr("Search")
                icon.name: "search"
                onActivated: menu.choose("search")
                ButtonGlyph {
                    visible: !keyInjector.mouseActive
                    anchors { right: parent.right; rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
                    btn: "Y"
                    size: Theme.px(22)
                }
            }
            Repeater {
                id: places
                model: menu.sections
                Entry {
                    required property var modelData
                    text: modelData.t
                    icon.name: menu.icons[modelData.k]
                    count: String(modelData.n)
                    here: modelData.k === menu.current
                    onActivated: menu.choose(modelData.k)
                }
            }
        }
        Entry {
            id: settingsRow
            anchors.bottom: parent.bottom
            text: qsTr("Settings")
            icon.name: "settings"
            onActivated: menu.choose("settings")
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
