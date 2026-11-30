import QtQuick

// Pick a library folder with the D-pad. A opens a folder, "Use this folder"
// adds it, B goes up a level (or closes at the top). Every row has an icon in one fixed column, so the labels line up.
LibraryPage {
    id: page
    backKeys: false   // its own Back handling, below
    property string path: ""
    readonly property var entries: {
        const out = []
        if (path === "") {
            const q = library.quickLocations()
            for (let i = 0; i < q.length; ++i) out.push({ kind: "dir", group: "places", icon: q[i].icon, name: q[i].name, path: q[i].path, detail: q[i].path })
            return out
        }
        out.push({ kind: "use", group: "actions", icon: "check", name: qsTr("Add this folder"), path: path })
        if (path !== "/")
            out.push({ kind: "up", group: "actions", icon: "arrowUp", name: qsTr("Up one level"), path: path.substring(0, path.lastIndexOf("/")) || "/" })
        const d = library.listDirs(path)
        for (let j = 0; j < d.length; ++j) out.push({ kind: "dir", group: "folders", icon: "folder", name: d[j].name, path: d[j].path })
        return out
    }
    function open(p) { path = p; list.currentIndex = 0 }

    Column {
        id: head
        x: Theme.gutter
        y: Theme.edgeTop
        spacing: Theme.pad(6)
        Text {
            text: qsTr("Add a library folder")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontPage
            font.letterSpacing: Theme.displaySpacing(Theme.fontPage)
            font.weight: Font.Bold
        }
        Text {
            text: page.path === "" ? qsTr("Choose a folder") : page.path
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
        }
    }

    ListView {
        id: list
        anchors { top: head.bottom; topMargin: Theme.gap(20); bottom: hints.top; bottomMargin: Theme.pad(10); horizontalCenter: parent.horizontalCenter }
        width: Math.min(parent.width - Theme.gutter * 2, Theme.px(860))
        clip: true
        focus: true
        spacing: Theme.pad(2)
        model: page.entries
        highlightMoveDuration: 100
        preferredHighlightBegin: height * 0.3
        preferredHighlightEnd: height * 0.7
        highlightRangeMode: ListView.ApplyRange
        // A thin line sets the folders apart from the two actions above them.
        section.property: "group"
        section.criteria: ViewSection.FullString
        section.delegate: Item {
            required property string section
            width: list.width
            height: section === "folders" ? Theme.px(14) : 0
            Rectangle { visible: parent.height > 0; anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: Theme.pad(14); rightMargin: Theme.pad(14) } height: 1; color: Theme.hairline }
        }
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool current: ListView.isCurrentItem && list.activeFocus
            readonly property bool hovered: rowMouse.containsMouse && app.hoverAt(row)
            width: list.width
            height: Theme.controlH + Theme.pad(4)
            radius: Theme.radius
            border.width: current ? Theme.ringRowWidth : 0
            border.color: Theme.ringRow
            color: current ? Theme.fillRow : rowMouse.pressed ? Theme.fillSelected : hovered ? Theme.fillRowHover : "transparent"
            MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { list.forceActiveFocus(); list.currentIndex = row.index; list.activate() }
            }
            Icon {
                id: glyph
                x: Theme.pad(14)
                anchors.verticalCenter: parent.verticalCenter
                name: row.modelData.icon
                size: Theme.px(24)
                color: row.modelData.kind === "use" ? Theme.accent : row.current ? Theme.text : Theme.textDim
            }
            Text {
                anchors { left: glyph.right; leftMargin: Theme.pad(14); right: tail.left; rightMargin: Theme.pad(10); verticalCenter: parent.verticalCenter }
                text: row.modelData.name
                color: row.modelData.kind === "use" ? Theme.accent : Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
                elide: Text.ElideMiddle
            }
            // The path of a place, and a chevron on whatever opens.
            Row {
                id: tail
                anchors { right: parent.right; rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
                spacing: Theme.pad(10)
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: text !== ""
                    text: row.modelData.detail || ""
                    color: row.current ? Theme.textDim : Theme.textFaint
                    font.family: Theme.font
                    font.pixelSize: Theme.fontCaption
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
                app.toast(settings.addRoot(e.path, "auto") ? qsTr("Added %1 to the library").arg(e.path)
                                                          : qsTr("%1 is already in your library").arg(e.path))
                app.back()
            } else {
                page.open(e.path)
            }
        }
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.gap(16) }
        hints: [{ btn: "A", text: qsTr("Open") }, { btn: "B", text: qsTr("Up (or Back at the top)") }]
    }

    Keys.onPressed: (e) => { if (e.key === Qt.Key_Backspace) { if (!e.isAutoRepeat) keyInjector.tap(Qt.Key_Escape); e.accepted = true } }
    Keys.onEscapePressed: (e) => {
        if (e.isAutoRepeat) return
        if (path === "") app.back()
        else {
            // Back to the list of places at a place or at "/" (above Home via
            // Up one level), so B always gets out in the end.
            const quick = library.quickLocations().map(function(q) { return q.path })
            open(quick.indexOf(path) >= 0 || path === "/" ? "" : (path.substring(0, path.lastIndexOf("/")) || "/"))
        }
    }
}
