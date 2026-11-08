import QtQuick

// Sort and filter options for one home category, kept per category: a
// modal over the grid, like the title menu (hold A). ▲▼ choose a row, ◀▶
// (or A) change it; every change applies at once. B closes.
FocusScope {
    id: panel
    property string category
    property string categoryName
    property var opts: ({})
    property var facets: ({ genres: [], decades: [] })
    property Item returnFocus: null
    signal closed()

    anchors.fill: parent
    // Fades in with the box settling from slightly small, as ConfirmDialog.
    property bool open: false
    onOpenChanged: sounds.play(open ? "menu-open" : "menu-close")
    visible: open || opacity > 0
    enabled: open
    opacity: open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: panel.open ? 180 : 120 } }

    readonly property var sorts: [
        { k: "title", t: qsTr("Name") }, { k: "year", t: qsTr("Year") }, { k: "added", t: qsTr("Recently added") },
        { k: "unwatched", t: qsTr("Unwatched first") }, { k: "runtime", t: qsTr("Runtime") },
    ]
    readonly property string sort: opts.sort || "title"
    readonly property string showFilter: opts.show || (opts.hideWatched ? "unwatched" : "")
    function showName(k) {
        switch (k) {
        case "unwatched": return qsTr("Unwatched")
        case "watched": return qsTr("Watched")
        case "favorites": return qsTr("Favorites")
        }
        return qsTr("All")
    }

    // row: 0 sort, 2 Show (Filter / X opens here)
    function show(cat, name, row, from) {
        category = cat
        categoryName = name
        opts = settings.gridOptions(cat)
        facets = library.gridFacets(cat)
        returnFocus = from || null
        open = true
        list.currentIndex = row || 0
        list.forceActiveFocus()
    }
    function close() {
        open = false
        if (returnFocus) returnFocus.forceActiveFocus()
        closed()
    }
    function setOpt(key, value) {
        var o = Object.assign({}, opts)
        if (value === undefined || value === "" || value === 0 || value === false) delete o[key]
        else o[key] = value
        opts = o
        settings.setGridOptions(category, o)
    }
    function cycle(list, current, dir) {
        var i = list.indexOf(current)
        return list[(i + dir + list.length) % list.length]
    }
    function orderText() {
        var r = opts.reverse === true
        switch (sort) {
        case "title": return r ? qsTr("Z–A") : qsTr("A–Z")
        case "year": case "added": return r ? qsTr("Oldest first") : qsTr("Newest first")
        case "unwatched": return r ? qsTr("Watched first") : qsTr("Unwatched first")
        case "runtime": return r ? qsTr("Longest first") : qsTr("Shortest first")
        }
        return ""
    }
    readonly property var rows: [
        { key: "sort", label: qsTr("Sort by"), value: function() { return (panel.sorts.filter(function(x) { return x.k === panel.sort })[0] || panel.sorts[0]).t },
          adjust: function(d) { panel.setOpt("sort", panel.cycle(panel.sorts.map(function(x) { return x.k }), panel.sort, d)) } },
        { key: "reverse", label: qsTr("Order"), value: function() { return panel.orderText() },
          adjust: function() { panel.setOpt("reverse", !panel.opts.reverse) } },
        // Which titles: all, or only unwatched / watched / favorites (X opens here).
        { key: "show", label: qsTr("Show"), value: function() { return panel.showName(panel.showFilter) },
          adjust: function(d) {
              var o = Object.assign({}, panel.opts)
              delete o.hideWatched   // the older on/off filter, now one of these
              panel.opts = o
              panel.setOpt("show", panel.cycle(["", "unwatched", "watched", "favorites"], panel.showFilter, d))
          } },
        { key: "genre", label: qsTr("Genre"),
          detail: function() { return panel.facets.genres.length === 0 ? qsTr("Genres come from TMDB metadata") : "" },
          value: function() { return panel.opts.genre || qsTr("Any") },
          adjust: function(d) {
              var names = [""].concat(panel.facets.genres.map(function(g) { return g.name }))
              panel.setOpt("genre", panel.cycle(names, panel.opts.genre || "", d))
          } },
        { key: "decade", label: qsTr("Decade"), value: function() { return panel.opts.decade ? panel.opts.decade + "s" : qsTr("Any") },
          adjust: function(d) {
              var ds = [0].concat(panel.facets.decades.map(function(x) { return x.decade }))
              panel.setOpt("decade", panel.cycle(ds, panel.opts.decade || 0, d))
          } },
        { key: "reset", label: qsTr("Reset to defaults"), value: function() { return "" },
          action: function() { panel.opts = {}; settings.setGridOptions(panel.category, {}) } },
    ]

    Rectangle { anchors.fill: parent; color: Theme.scrim }
    MouseArea { anchors.fill: parent; onClicked: panel.close(); onWheel: (w) => w.accepted = true }

    Rectangle {
        anchors.centerIn: parent
        width: Theme.px(520)
        height: col.implicitHeight + Theme.px(56)
        radius: Theme.radius * 2
        color: Theme.surface
        scale: panel.open || Theme.reduceMotion ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: panel.open ? 200 : 120; easing.type: Theme.enterEasing } }
        MouseArea { anchors.fill: parent; onWheel: (w) => w.accepted = true }   // clicks on the box don't close it

        Column {
            id: col
            anchors.centerIn: parent
            width: parent.width - Theme.px(56)
            spacing: Theme.px(6)
            Text {
                width: parent.width
                text: qsTr("Sort & filter")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontTitle
                font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
            }
            Text {
                width: parent.width
                text: panel.categoryName
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
                horizontalAlignment: Text.AlignHCenter
            }
            Item { width: 1; height: Theme.px(10) }

            ListView {
                id: list
                width: parent.width
                height: contentHeight
                interactive: false
                spacing: Theme.px(2)
                model: panel.rows
                delegate: SettingRow {
                    width: list.width
                    label: modelData.label
                    detail: modelData.detail ? modelData.detail() : ""
                    value: panel.opts !== undefined ? modelData.value() : ""
                    adjustable: modelData.adjust !== undefined
                    current: ListView.isCurrentItem && list.activeFocus
                    onClicked: { list.forceActiveFocus(); list.currentIndex = index; list.activate() }
                    onAdjust: (dir) => { list.forceActiveFocus(); list.currentIndex = index; modelData.adjust(dir) }
                }
                function activate() {
                    var r = panel.rows[currentIndex]
                    if (r.action) r.action()
                    else if (r.adjust) r.adjust(1)
                }
                Keys.onUpPressed: currentIndex = (currentIndex - 1 + count) % count
                Keys.onDownPressed: currentIndex = (currentIndex + 1) % count
                Keys.onLeftPressed: { var r = panel.rows[currentIndex]; if (r.adjust) r.adjust(-1) }
                Keys.onRightPressed: { var r = panel.rows[currentIndex]; if (r.adjust) r.adjust(1) }
                Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) activate() }
                Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) activate() }
            }

            // Hints only take room when they show (they are on demand).
            Item { width: 1; height: Theme.px(10); visible: boxHints.shown }
            HintBar {
                id: boxHints
                visible: shown
                anchors.horizontalCenter: parent.horizontalCenter
                hints: [{ btn: "◀▶", text: qsTr("Adjust") }, { btn: "B", text: qsTr("Close") }]
            }
        }
    }

    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Escape || e.key === Qt.Key_Back || e.key === Qt.Key_Backspace
                || e.key === Qt.Key_F1 || e.key === Qt.Key_F2) close()
        else app.keyMissed(e)
        e.accepted = true   // keep keys inside the panel
    }
}
