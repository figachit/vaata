import QtQuick

// Pick a folder or a file with the D-pad: a library folder, unless the page that opens it says otherwise. A opens a folder,
// the top row picks the one on show, B goes back to the folder you came from (and closes where it started). Every row has an icon in one fixed column, so
// the labels line up.
LibraryPage {
    id: page
    backKeys: false   // its own Back handling, below
    property string path: ""
    property string title: qsTr("Add a library folder")
    property string hint: qsTr("Choose a folder")
    property string useText: qsTr("Add this folder")   // "" when only a file will do
    property var files: null   // function(folder), giving the files to show: [{name, path}]
    property string fileIcon: "restart"
    property var chosen: function(p) {
        app.toast(settings.addRoot(p, "auto") ? qsTr("Added %1 to the library").arg(p) : qsTr("%1 is already in your library").arg(p))
    }
    readonly property var entries: {
        const out = []
        if (path === "") {
            const q = library.quickLocations()
            for (let i = 0; i < q.length; ++i) out.push({ kind: "dir", group: "places", icon: q[i].icon, name: q[i].name, path: q[i].path, detail: q[i].path })
            return out
        }
        if (useText !== "") out.push({ kind: "use", group: "actions", icon: "check", name: useText, path: path })
        if (path !== "/")
            out.push({ kind: "up", group: "actions", icon: "arrowUp", name: qsTr("Up one level"), path: path.substring(0, path.lastIndexOf("/")) || "/" })
        // Folders first, then files, as file managers list them.
        const d = library.listDirs(path)
        for (let j = 0; j < d.length; ++j) out.push({ kind: "dir", group: "folders", icon: "folder", name: d[j].name, path: d[j].path })
        for (const f of files ? files(path) : []) out.push({ kind: "use", group: "files", icon: fileIcon, name: f.name, path: f.path })
        return out
    }
    // The folders opened on the way here, so B goes back along them (like a browser) and closes at the start.
    property var trail: []
    function open(p) { trail = trail.concat([path]); path = p; list.currentIndex = 0 }
    function goBack() {
        if (trail.length === 0) { app.back(); return }
        const left = path
        path = trail[trail.length - 1]
        trail = trail.slice(0, -1)
        // On the folder just left, when it is in this list.
        const i = entries.findIndex(function(e) { return e.path === left && e.kind === "dir" })
        list.currentIndex = Math.max(0, i)
    }

    Column {
        id: head
        x: Theme.gutter
        y: Theme.edgeTop
        spacing: Theme.pad(6)
        Label {
            role: "page"
            text: page.title
        }
        Label {
            role: "body"
            text: page.path === "" ? page.hint : page.path
            color: Theme.textDim
        }
    }

    FocusList {
        id: list
        anchors { top: head.bottom; topMargin: Theme.gap(20); bottom: hints.top; bottomMargin: Theme.pad(10); horizontalCenter: parent.horizontalCenter }
        width: Math.min(parent.width - Theme.gutter * 2, Theme.px(860))
        clip: true
        focus: true
        spacing: Theme.pad(2)
        model: page.entries
        preferredHighlightBegin: height * 0.3
        preferredHighlightEnd: height * 0.7
        // A thin line sets the folders apart from the actions above them, and the files from the folders.
        section.property: "group"
        section.criteria: ViewSection.FullString
        section.delegate: Item {
            required property string section
            width: list.width
            height: section === "folders" || section === "files" ? Theme.px(14) : 0
            Rectangle { visible: parent.height > 0; anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: Theme.pad(14); rightMargin: Theme.pad(14) } height: 1; color: Theme.hairline }
        }
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool current: ListView.isCurrentItem && list.activeFocus
            readonly property bool hovered: rowMouse.hovering
            width: list.width
            height: Theme.controlH + Theme.pad(4)
            radius: Theme.radius
            border.width: current ? Theme.ringRowWidth : 0
            border.color: Theme.ringRow
            color: current ? Theme.fillRow : rowMouse.pressed ? Theme.fillRowPressed : hovered ? Theme.fillRowHover : "transparent"
            TapArea {
                id: rowMouse
                anchors.fill: parent
                onClicked: { list.forceActiveFocus(); list.currentIndex = row.index; list.activate() }
            }
            Icon {
                id: glyph
                x: Theme.pad(14)
                anchors.verticalCenter: parent.verticalCenter
                name: row.modelData.icon
                size: Theme.px(24)
                color: row.modelData.kind === "use" && row.modelData.group === "actions" ? Theme.accent : row.current ? Theme.text : Theme.textDim
            }
            Label {
                role: "body"
                anchors { left: glyph.right; leftMargin: Theme.pad(14); right: tail.left; rightMargin: Theme.pad(10); verticalCenter: parent.verticalCenter }
                text: row.modelData.name
                color: row.modelData.kind === "use" && row.modelData.group === "actions" ? Theme.accent : Theme.text
                elide: Text.ElideMiddle
            }
            // The path of a place, and a chevron on whatever opens.
            Row {
                id: tail
                anchors { right: parent.right; rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
                spacing: Theme.pad(10)
                Label {
                    role: "caption"
                    anchors.verticalCenter: parent.verticalCenter
                    visible: text !== ""
                    text: row.modelData.detail || ""
                    color: row.current ? Theme.textDim : Theme.textFaint
                }
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: row.modelData.kind === "dir"
                    name: "chevron"
                    size: Theme.px(20)
                    color: row.current ? Theme.textSoft : Theme.textFaint
                }
            }
        }
        // Held A must not keep opening folders.
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) activate() }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) activate() }
        function activate() {
            const e = page.entries[currentIndex]
            if (!e) return
            if (e.kind === "use") {
                page.chosen(e.path)
                app.back()
            } else {
                page.open(e.path)
            }
        }
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.gap(16) }
        hints: [{ btn: "A", text: qsTr("Open") }, { btn: "B", text: qsTr("Back") }]
    }

    Keys.onPressed: (e) => { if (e.key === Qt.Key_Backspace) { if (!e.isAutoRepeat) keyInjector.tap(Qt.Key_Escape); e.accepted = true } }
    Keys.onEscapePressed: (e) => {
        if (e.isAutoRepeat) return
        page.goBack()
    }
}
