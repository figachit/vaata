import QtQuick

// Sort and filter options for one home category, kept per category: a modal over the grid, like the title menu (hold A).
// ▲▼ choose a row, ◀▶ (or A) change it in place; every change applies at once. Genre and Decade take several picks: A
// opens a page of the ones the library has, sliding in from the right as the player's audio tracks do (a SidePanel
// inside the card). B goes back, then closes.
Modal {
    id: panel
    accessibleName: qsTr("Sort and filter")
    cardWidth: Theme.px(420)   // as wide as the player's side panels, the widest value (Unwatched first) with room to spare
    cardHeight: pages.height
    property string category
    property string categoryName
    property var opts: ({})
    property var facets: ({ genres: [], decades: [] })
    property Item returnFocus: null
    readonly property string page: pages.page
    signal closed()

    readonly property var sorts: [
        { k: "title", t: qsTr("Name") }, { k: "year", t: qsTr("Year") }, { k: "added", t: qsTr("Recently added") },
        { k: "unwatched", t: qsTr("Unwatched first") }, { k: "runtime", t: qsTr("Length") },
    ]
    readonly property string sort: opts.sort || "title"
    readonly property string showFilter: opts.show || (opts.hideWatched ? "unwatched" : "")
    readonly property var pickedGenres: opts.genres || []
    readonly property var pickedDecades: opts.decades || []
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
        pages.resetPages()
        shown = true
        rootList.focusRow((row || 0) + 1)   // (the category's name is the first row)
    }
    onDismissed: close()
    function close() {
        shown = false
        if (returnFocus) returnFocus.forceActiveFocus()
        closed()
    }
    function setOpt(key, value) {
        let o = Object.assign({}, opts)
        if (value === undefined || value === "" || value === 0 || value === false || (Array.isArray(value) && value.length === 0)) delete o[key]
        else o[key] = value
        opts = o
        settings.setGridOptions(category, o)
    }
    // A pick on or off in the list of Genre or Decade.
    function togglePick(key, value) {
        const now = (opts[key] || []).slice()
        const at = now.indexOf(value)
        if (at >= 0) now.splice(at, 1)
        else now.push(value)
        setOpt(key, now)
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
    // What the row says: nothing picked is "Any", one or two are named, more are counted.
    function genreText() {
        const g = pickedGenres
        return g.length === 0 ? qsTr("Any") : g.length <= 2 ? g.join(", ") : qsTr("%1 genres").arg(g.length)
    }
    function decadeText() {
        const d = pickedDecades.map(function(x) { return x + "s" })
        return d.length === 0 ? qsTr("Any") : d.length <= 2 ? d.join(", ") : qsTr("%1 decades").arg(d.length)
    }
    function adjust(id, d) {
        switch (id) {
        case "sort": setOpt("sort", Theme.cycle(sorts.map(function(x) { return x.k }), sort, d)); break
        case "reverse": setOpt("reverse", !opts.reverse); break
        case "show": {
            const from = showFilter   // read before hideWatched goes: it may be what shows "Unwatched"
            let o = Object.assign({}, opts)
            delete o.hideWatched   // the older on/off filter, now one of these
            opts = o
            setOpt("show", Theme.cycle(["", "unwatched", "watched", "favorites"], from, d))
            break
        }
        }
    }

    readonly property var rootRows: [
        { id: "category", kind: "header", label: panel.categoryName },
        { id: "sort", label: qsTr("Sort by"), adjustable: true, value: function() { return (panel.sorts.filter(function(x) { return x.k === panel.sort })[0] || panel.sorts[0]).t } },
        { id: "reverse", label: qsTr("Order"), adjustable: true, value: function() { return panel.orderText() } },
        // Which titles: all, or only unwatched / watched / favorites (X opens here).
        { id: "show", label: qsTr("Show"), adjustable: true, value: function() { return panel.showName(panel.showFilter) } },
        { id: "genre", label: qsTr("Genre"), chevron: panel.facets.genres.length > 0,
          detail: panel.facets.genres.length === 0 ? qsTr("No genres yet. They come from TMDB.") : "",
          value: function() { return panel.genreText() } },
        { id: "decade", label: qsTr("Decade"), chevron: panel.facets.decades.length > 0, value: function() { return panel.decadeText() } },
        { id: "reset", label: qsTr("Reset all") },
    ]
    readonly property var genreRows: [{ id: "any", label: qsTr("Any genre"), selected: function() { return panel.pickedGenres.length === 0 } }]
        .concat(facets.genres.map(function(g) {
            return { id: "g:" + g.name, label: g.name, selected: function() { return panel.pickedGenres.indexOf(g.name) >= 0 } }
        }))
    readonly property var decadeRows: [{ id: "any", label: qsTr("Any decade"), selected: function() { return panel.pickedDecades.length === 0 } }]
        .concat(facets.decades.map(function(d) {
            return { id: "d:" + d.decade, label: d.decade + "s", selected: function() { return panel.pickedDecades.indexOf(d.decade) >= 0 } }
        }))

    // keep: coming back down from the title keeps the row you left, not the selected one
    function focusPage(keep) {
        if (!shown) return
        if (pages.page === "genres") keep ? genreList.forceActiveFocus() : genreList.focusStart()
        else if (pages.page === "decades") keep ? decadeList.forceActiveFocus() : decadeList.focusStart()
        else rootList.forceActiveFocus()
    }

    SidePanel {
        id: pages
        inline: true
        open: panel.shown
        title: qsTr("Sort and filter")
        // The hints take room only while they show (they're on demand).
        hintRoom: boxHints.shown ? boxHints.height + Theme.px(12) : 0
        bodyHeight: pageHeight + hintRoom
        onPageChanged: Qt.callLater(panel.focusPage)
        onFocusPageRequested: panel.focusPage(true)

        PanelPage {
            host: pages
            name: "root"
            wanted: rootList.contentHeight
            PanelList {
                id: rootList
                anchors.fill: parent
                rows: panel.rootRows
                onUpAtTop: pages.focusCrumb()
                onActivated: (row) => {
                    switch (row.id) {
                    case "genre": if (panel.facets.genres.length > 0) pages.push("genres", qsTr("Genre")); break
                    case "decade": if (panel.facets.decades.length > 0) pages.push("decades", qsTr("Decade")); break
                    case "reset": panel.opts = {}; settings.setGridOptions(panel.category, {}); break
                    default: panel.adjust(row.id, 1)
                    }
                }
                onAdjusted: (row, dir) => panel.adjust(row.id, dir)
            }
        }
        PanelPage {
            host: pages
            name: "genres"
            wanted: genreList.contentHeight
            PanelList {
                id: genreList
                anchors.fill: parent
                rows: panel.genreRows
                onUpAtTop: pages.focusCrumb()
                onActivated: (row) => { if (row.id === "any") panel.setOpt("genres", []); else panel.togglePick("genres", row.id.slice(2)) }
            }
        }
        PanelPage {
            host: pages
            name: "decades"
            wanted: decadeList.contentHeight
            PanelList {
                id: decadeList
                anchors.fill: parent
                rows: panel.decadeRows
                onUpAtTop: pages.focusCrumb()
                onActivated: (row) => { if (row.id === "any") panel.setOpt("decades", []); else panel.togglePick("decades", Number(row.id.slice(2))) }
            }
        }

        HintBar {
            id: boxHints
            visible: panel.shown
            anchors { left: parent.left; leftMargin: Theme.pad(8); bottom: parent.bottom }
            hints: pages.page === "root" ? [{ btn: "◀▶", text: qsTr("Change") }, { btn: "B", text: qsTr("Close") }]
                                         : [{ btn: "A", text: qsTr("Pick") }, { btn: "B", text: qsTr("Back") }]
        }
    }

    onKeyPressed: (e) => {
        if (e.key === Qt.Key_Escape || e.key === Qt.Key_Back || e.key === Qt.Key_Backspace) { if (!e.isAutoRepeat && !pages.pop()) close() }
        else if (e.key === Qt.Key_F1 || e.key === Qt.Key_F2) close()
        else app.keyMissed(e)
        e.accepted = true   // keep keys inside the panel
    }
}
