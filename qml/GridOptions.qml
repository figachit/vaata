import QtQuick

Modal {
    id: panel
    accessibleName: pages.title
    cardWidth: Theme.px(420)
    cardHeight: pages.height
    property string place
    property string sectionName
    property var tab: ({ id: "all" })
    // The ids in the row, without All: what Position counts.
    property var order: []
    property var facets: ({ genres: [], decades: [] })
    property Item returnFocus: null
    readonly property string page: pages.page
    readonly property alias rowList: rootList
    readonly property bool isAll: tab.id === "all"
    readonly property var opts: tab.opts || ({})
    signal renameWanted()
    signal removeWanted()
    signal addWanted()
    signal finished()

    readonly property var sorts: [
        { k: "title", t: qsTr("Name") }, { k: "year", t: qsTr("Year") }, { k: "added", t: qsTr("Recently added") },
        { k: "unwatched", t: qsTr("Unwatched first") }, { k: "runtime", t: qsTr("Length") },
    ]
    readonly property string sort: opts.sort || "title"
    readonly property var pickedGenres: opts.genres || []
    readonly property var pickedDecades: opts.decades || []
    readonly property int under: opts.under || 0

    function show(where, whereName, id, row, from) {
        place = where
        sectionName = whereName
        tab = settings.tabs(where).find(function(t) { return t.id === id })
        facets = library.gridFacets(where)
        returnFocus = from || null
        pages.resetPages()
        shown = true
        const at = rootList.indexOfId(row)
        if (at >= 0) rootList.focusRow(at); else rootList.focusStart()
    }
    onDismissed: close()
    function close() {
        if (!shown) return
        shown = false
        if (returnFocus) returnFocus.forceActiveFocus()
        finished()
    }
    function save(changed) {
        tab = changed
        settings.setTabs(place, settings.tabs(place).map(function(t) { return t.id === changed.id ? changed : t }))
    }
    function rename(name) {
        const t = Object.assign({}, tab)
        delete t.name
        if (name && name !== Theme.tabName(t)) t.name = name
        save(t)
    }
    function setOpt(key, value) {
        const o = Object.assign({}, opts)
        if (value === undefined || value === "" || value === 0 || value === false || (Array.isArray(value) && value.length === 0)) delete o[key]
        else o[key] = value
        save(Object.assign({}, tab, { opts: o }))
    }
    function move(d) {
        const to = order[order.indexOf(tab.id) + d]
        if (to === undefined) return
        const list = settings.tabs(place).slice()
        const at = function(id) { return list.findIndex(function(t) { return t.id === id }) }
        const target = at(to)
        list.splice(target, 0, list.splice(at(tab.id), 1)[0])
        settings.setTabs(place, list)
    }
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
        case "show": setOpt("show", Theme.cycle(["", "unwatched", "watched", "favorites"], opts.show || "", d)); break
        case "under": setOpt("under", Theme.cycle([0, 40, 60, 90, 120], under, d)); break
        case "place": move(d); break
        }
    }

    readonly property var sortRows: [
        { id: "sort", label: qsTr("Sort by"), adjustable: true, value: function() { return (panel.sorts.filter(function(x) { return x.k === panel.sort })[0] || panel.sorts[0]).t } },
        { id: "reverse", label: qsTr("Order"), adjustable: true, value: function() { return panel.orderText() } },
    ]
    readonly property var filterRows: [
        { id: "name", label: qsTr("Name"), chevron: true, value: function() { return Theme.tabName(panel.tab) } },
        { id: "show", label: qsTr("Show"), adjustable: true, value: function() { return Theme.showName(panel.opts.show) } },
        { id: "genre", label: qsTr("Genre"), chevron: panel.genres.length > 0,
          detail: panel.genres.length === 0 ? qsTr("No genres yet. They come from TMDB.") : "",
          value: function() { return panel.genreText() } },
        { id: "decade", label: qsTr("Decade"), chevron: panel.decades.length > 0, value: function() { return panel.decadeText() } },
        { id: "under", label: qsTr("Length"), adjustable: true, value: function() { return panel.under > 0 ? Theme.underName(panel.under) : qsTr("Any") } },
    ].filter(function(r) { return r.id !== "under" || panel.place !== "shows" })
    readonly property var rootRows: [{ id: "section", kind: "header", label: panel.sectionName }]
        .concat(isAll ? sortRows.concat([{ id: "add", label: qsTr("Add a tab"), detail: qsTr("All shows everything. A tab can have filters.") }])
                      : filterRows.concat(sortRows, [
            { id: "place", label: qsTr("Position"), adjustable: true,
              value: function() { return qsTr("%1 of %2").arg(panel.order.indexOf(panel.tab.id) + 1).arg(panel.order.length) } },
            { id: "remove", label: qsTr("Remove tab") }]))
    // A pick stays listed when its last title is gone, so it can be taken back.
    function withPicked(listed, picked) { return listed.concat(picked.filter(function(p) { return listed.indexOf(p) < 0 })) }
    readonly property var genres: withPicked(facets.genres.map(function(g) { return g.name }), pickedGenres)
    readonly property var decades: withPicked(facets.decades.map(function(d) { return d.decade }), pickedDecades)
    readonly property var genreRows: [{ id: "any", label: qsTr("Any genre"), selected: function() { return panel.pickedGenres.length === 0 } }]
        .concat(genres.map(function(g) {
            return { id: "g:" + g, label: g, selected: function() { return panel.pickedGenres.indexOf(g) >= 0 } }
        }))
    readonly property var decadeRows: [{ id: "any", label: qsTr("Any decade"), selected: function() { return panel.pickedDecades.length === 0 } }]
        .concat(decades.map(function(d) {
            return { id: "d:" + d, label: d + "s", selected: function() { return panel.pickedDecades.indexOf(d) >= 0 } }
        }))

    // keep: from the title, back to the row you left, not the selected one.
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
        title: panel.isAll ? qsTr("Sort") : qsTr("Edit tab")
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
                    case "genre": if (panel.genres.length > 0) pages.push("genres", qsTr("Genre")); break
                    case "decade": if (panel.decades.length > 0) pages.push("decades", qsTr("Decade")); break
                    case "name": panel.renameWanted(); break
                    case "add": panel.close(); panel.addWanted(); break
                    case "remove": panel.close(); panel.removeWanted(); break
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
        e.accepted = true
    }
}
