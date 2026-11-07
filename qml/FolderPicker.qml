import QtQuick

// Pick a library folder with the D-pad. A opens a folder, "Use this folder"
// adds it, B goes up a level (or closes at the top).
FocusScope {
    id: page
    // Opaque, so Home doesn't show through while this page fades in over it
    // (and then vanish at once when the fade ends).
    Rectangle { anchors.fill: parent; color: Theme.bg }
    property string path: ""
    readonly property var entries: {
        var out = []
        if (path === "") {
            var q = library.quickLocations()
            for (var i = 0; i < q.length; ++i) out.push({ kind: "dir", name: q[i].name, path: q[i].path, detail: q[i].path })
            return out
        }
        out.push({ kind: "use", name: qsTr("Use this folder"), path: path })
        if (path !== "/")
            out.push({ kind: "up", name: qsTr("Up one level"), path: path.substring(0, path.lastIndexOf("/")) || "/" })
        var d = library.listDirs(path)
        for (var j = 0; j < d.length; ++j) out.push({ kind: "dir", name: d[j].name, path: d[j].path })
        return out
    }
    function open(p) { path = p; list.currentIndex = 0 }

    Column {
        id: head
        x: Theme.gutter
        y: Theme.edgeTop
        spacing: Theme.px(6)
        Text {
            text: qsTr("Add a library folder")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontPage
            font.letterSpacing: Theme.displaySpacing(Theme.fontPage)
            font.weight: Font.Bold
        }
        Text {
            text: page.path === "" ? qsTr("Choose a location") : page.path
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
        }
    }

    ListView {
        id: list
        anchors { top: head.bottom; topMargin: Theme.px(20); bottom: hints.top; bottomMargin: Theme.px(10); horizontalCenter: parent.horizontalCenter }
        width: Math.min(parent.width - Theme.gutter * 2, Theme.px(860))
        clip: true
        focus: true
        spacing: Theme.px(2)
        model: page.entries
        highlightMoveDuration: 100
        preferredHighlightBegin: height * 0.3
        preferredHighlightEnd: height * 0.7
        highlightRangeMode: ListView.ApplyRange
        delegate: SettingRow {
            width: list.width
            label: (modelData.kind === "use" ? "✓  " : modelData.kind === "up" ? "↑  " : "▸  ") + modelData.name
            detail: modelData.detail || ""
            current: ListView.isCurrentItem && list.activeFocus
            onClicked: { list.forceActiveFocus(); list.currentIndex = index; list.activate() }
        }
        // Held A must not keep opening folders.
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) activate() }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) activate() }
        function activate() {
            var e = page.entries[currentIndex]
            if (!e) return
            if (e.kind === "use") {
                app.toast(settings.addRoot(e.path, "auto") ? qsTr("Added %1").arg(e.path)
                                                          : qsTr("%1 is already in the library").arg(e.path))
                app.back()
            } else {
                page.open(e.path)
            }
        }
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.edgeBottom }
        hints: [{ btn: "A", text: qsTr("Open") }, { btn: "B", text: qsTr("Up / Back") }]
    }

    Keys.onPressed: (e) => { if (e.key === Qt.Key_Backspace) { keyInjector.tap(Qt.Key_Escape); e.accepted = true } }
    Keys.onEscapePressed: {
        if (path === "") app.back()
        else {
            // Back to the list of places at a place or at "/" (above Home via
            // Up one level), so B always gets out in the end.
            var quick = library.quickLocations().map(function(q) { return q.path })
            open(quick.indexOf(path) >= 0 || path === "/" ? "" : (path.substring(0, path.lastIndexOf("/")) || "/"))
        }
    }
}
