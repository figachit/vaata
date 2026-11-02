import QtQuick

// Sort and filter options for one home category, kept per category.
// ▲▼ choose a row, ◀▶ (or A) change it; every change applies at once.
SidePanel {
    id: panel
    title: qsTr("Sort & filter")
    property string category
    property string categoryName
    property var opts: ({})
    property var facets: ({ genres: [], decades: [] })
    property Item returnFocus: null
    signal closed()
    onDismissRequested: close()

    readonly property var sorts: [
        { k: "title", t: qsTr("Name") }, { k: "year", t: qsTr("Year") }, { k: "added", t: qsTr("Recently added") },
        { k: "unwatched", t: qsTr("Unwatched first") }, { k: "runtime", t: qsTr("Runtime") },
    ]
    readonly property string sort: opts.sort || "title"

    // row: 0 sort, 2 genre (Filter / X opens here)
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
    // A one-line summary for the options button on the category bar.
    function summary(o) {
        var s = sorts.filter(function(x) { return x.k === (o.sort || "title") })[0].t
        var f = (o.genre ? 1 : 0) + (o.decade ? 1 : 0) + (o.hideWatched ? 1 : 0)
        return f > 0 ? qsTr("%1 · %n filter(s)", "", f).arg(s) : s
    }

    readonly property var rows: [
        { key: "sort", label: qsTr("Sort by"), value: function() { return panel.sorts.filter(function(x) { return x.k === panel.sort })[0].t },
          adjust: function(d) { panel.setOpt("sort", panel.cycle(panel.sorts.map(function(x) { return x.k }), panel.sort, d)) } },
        { key: "reverse", label: qsTr("Order"), value: function() { return panel.orderText() },
          adjust: function() { panel.setOpt("reverse", !panel.opts.reverse) } },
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
        { key: "hideWatched", label: qsTr("Hide watched"), value: function() { return panel.opts.hideWatched ? qsTr("On") : qsTr("Off") },
          adjust: function() { panel.setOpt("hideWatched", !panel.opts.hideWatched) } },
        { key: "fadeWatched", label: qsTr("Fade watched"), detail: function() { return qsTr("Dim titles you've seen") },
          value: function() { return panel.opts.fadeWatched ? qsTr("On") : qsTr("Off") },
          adjust: function() { panel.setOpt("fadeWatched", !panel.opts.fadeWatched) } },
        { key: "reset", label: qsTr("Reset to defaults"), value: function() { return "" },
          action: function() { panel.opts = {}; settings.setGridOptions(panel.category, {}) } },
    ]

    Text {
        id: sub
        anchors { left: parent.left; leftMargin: Theme.px(8) }
        text: panel.categoryName
        color: Theme.textDim
        font.family: Theme.font
        font.pixelSize: Theme.fontBody
    }

    ListView {
        id: list
        anchors { top: sub.bottom; topMargin: Theme.px(14); left: parent.left; right: parent.right; bottom: hint.top }
        clip: true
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
        Keys.onLeftPressed: { var r = panel.rows[currentIndex]; if (r.adjust) r.adjust(-1) }
        Keys.onRightPressed: { var r = panel.rows[currentIndex]; if (r.adjust) r.adjust(1) }
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) activate() }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) activate() }
    }

    HintBar {
        id: hint
        anchors { left: parent.left; leftMargin: Theme.px(8); bottom: parent.bottom }
        hints: [{ btn: "◀▶", text: qsTr("Change") }, { btn: "B", text: qsTr("Close") }]
    }

    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Escape || e.key === Qt.Key_Back || e.key === Qt.Key_Backspace
                || e.key === Qt.Key_F1 || e.key === Qt.Key_F2) close()
        else app.keyMissed(e)
        e.accepted = true   // keep keys inside the panel
    }
}
