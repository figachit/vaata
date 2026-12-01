import QtQuick

// Sort and filter options for one home category, kept per category: a
// modal over the grid, like the title menu (hold A). ▲▼ choose a row, ◀▶
// (or A) change it; every change applies at once. B closes.
Modal {
    id: panel
    accessibleName: qsTr("Sort and filter")
    cardWidth: Theme.px(520)
    cardHeight: col.implicitHeight + 2 * inset
    property string category
    property string categoryName
    property var opts: ({})
    property var facets: ({ genres: [], decades: [] })
    property Item returnFocus: null
    signal closed()

    readonly property var sorts: [
        { k: "title", t: qsTr("Name") }, { k: "year", t: qsTr("Year") }, { k: "added", t: qsTr("Recently added") },
        { k: "unwatched", t: qsTr("Unwatched first") }, { k: "runtime", t: qsTr("Length") },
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
        shown = true
        list.currentIndex = row || 0
        list.forceActiveFocus()
    }
    onDismissed: close()
    function close() {
        shown = false
        if (returnFocus) returnFocus.forceActiveFocus()
        closed()
    }
    function setOpt(key, value) {
        let o = Object.assign({}, opts)
        if (value === undefined || value === "" || value === 0 || value === false) delete o[key]
        else o[key] = value
        opts = o
        settings.setGridOptions(category, o)
    }
    function orderText() {
        let r = opts.reverse === true
        switch (sort) {
        case "title": return r ? qsTr("Z to A") : qsTr("A to Z")
        case "year": case "added": return r ? qsTr("Oldest first") : qsTr("Newest first")
        case "unwatched": return r ? qsTr("Watched first") : qsTr("Unwatched first")
        case "runtime": return r ? qsTr("Longest first") : qsTr("Shortest first")
        }
        return ""
    }
    readonly property var rows: [
        { key: "sort", label: qsTr("Sort by"), value: function() { return (panel.sorts.filter(function(x) { return x.k === panel.sort })[0] || panel.sorts[0]).t },
          adjust: function(d) { panel.setOpt("sort", Theme.cycle(panel.sorts.map(function(x) { return x.k }), panel.sort, d)) } },
        { key: "reverse", label: qsTr("Order"), value: function() { return panel.orderText() },
          adjust: function() { panel.setOpt("reverse", !panel.opts.reverse) } },
        // Which titles: all, or only unwatched / watched / favorites (X opens here).
        { key: "show", label: qsTr("Show"), value: function() { return panel.showName(panel.showFilter) },
          adjust: function(d) {
              const from = panel.showFilter   // read before hideWatched goes: it may be what shows "Unwatched"
              let o = Object.assign({}, panel.opts)
              delete o.hideWatched   // the older on/off filter, now one of these
              panel.opts = o
              panel.setOpt("show", Theme.cycle(["", "unwatched", "watched", "favorites"], from, d))
          } },
        { key: "genre", label: qsTr("Genre"),
          detail: function() { return panel.facets.genres.length === 0 ? qsTr("No genres yet. They come from TMDB.") : "" },
          value: function() { return panel.opts.genre || qsTr("Any") },
          adjust: function(d) {
              const names = [""].concat(panel.facets.genres.map(function(g) { return g.name }))
              panel.setOpt("genre", Theme.cycle(names, panel.opts.genre || "", d))
          } },
        { key: "decade", label: qsTr("Decade"), value: function() { return panel.opts.decade ? panel.opts.decade + "s" : qsTr("Any") },
          adjust: function(d) {
              const ds = [0].concat(panel.facets.decades.map(function(x) { return x.decade }))
              panel.setOpt("decade", Theme.cycle(ds, panel.opts.decade || 0, d))
          } },
        { key: "reset", label: qsTr("Reset all"), value: function() { return "" },
          action: function() { panel.opts = {}; settings.setGridOptions(panel.category, {}) } },
    ]

    Column {
        id: col
        x: panel.inset
        y: panel.inset
        width: parent.width - 2 * panel.inset
        spacing: Theme.pad(4)
        Text {
            width: parent.width
            text: qsTr("Sort and filter")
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
        Item { width: 1; height: Theme.pad(10) }

        ListView {
            id: list
            width: parent.width
            height: contentHeight
            interactive: false
            spacing: Theme.pad(2)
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
                let r = panel.rows[currentIndex]
                if (r.action) r.action()
                else if (r.adjust) r.adjust(1)
            }
            Keys.onUpPressed: currentIndex = (currentIndex - 1 + count) % count
            Keys.onDownPressed: currentIndex = (currentIndex + 1) % count
            Keys.onLeftPressed: { let r = panel.rows[currentIndex]; if (r.adjust) r.adjust(-1) }
            Keys.onRightPressed: { let r = panel.rows[currentIndex]; if (r.adjust) r.adjust(1) }
            Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) activate() }
            Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) activate() }
        }

        // Hints only take room when they show (they are on demand).
        Item { width: 1; height: Theme.pad(10); visible: boxHints.shown }
        HintBar {
            id: boxHints
            visible: shown
            anchors.horizontalCenter: parent.horizontalCenter
            hints: [{ btn: "◀▶", text: qsTr("Change") }, { btn: "B", text: qsTr("Close") }]
        }
    }

    onKeyPressed: (e) => {
        if (e.key === Qt.Key_Escape || e.key === Qt.Key_Back || e.key === Qt.Key_Backspace
                || e.key === Qt.Key_F1 || e.key === Qt.Key_F2) close()
        else app.keyMissed(e)
        e.accepted = true   // keep keys inside the panel
    }
}
