import QtQuick

// Search and browse the whole library: keyboard on top, poster grid below.
LibraryPage {
    id: page
    followLibrary: true
    onLibraryChanged: refresh(true)
    backKeys: false   // its own Back handling, below
    property var results: null      // a CardList
    property string filter: "all"   // all, movies, shows, other
    property string initialText: ""

    // A search that led to a title goes to the front of the recent ones.
    function remember() {
        const q = kb.text.trim()
        if (q === "") return
        const list = settings.recentSearches.filter(function(s) { return s.toLowerCase() !== q.toLowerCase() })
        list.unshift(q)
        settings.recentSearches = list.slice(0, 6)
    }
    // keepPlace: the library changed under the results (a title hidden, say):
    // the grid stays on the same title. A new search starts at the top.
    // How many titles each filter finds for the text: the number on its pill, as on Home's categories and a show's seasons.
    property var counts: ({})
    // Every filter's titles for the text, found once a search: switching filters only shows another list, it doesn't search again.
    property var found: ({})
    function refresh(keepPlace) {
        let f = {}, n = {}
        for (let i = 0; i < Theme.allCategories.length; ++i) {
            const k = Theme.allCategories[i].k
            f[k] = library.searchList(kb.text, k)
            n[k] = f[k].count
        }
        found = f
        counts = n
        show(keepPlace === true ? "keepPlace" : "keepCovers")
    }
    // A filter change: the tab lights at once and the covers follow when the presses rest, so stepping across several
    // filters builds only the last one's grid (a screen of new covers takes a frame or more).
    Timer { id: showTimer; interval: Theme.dur.enterQuick; onTriggered: page.show("newList") }
    // how: "keepPlace" (the library changed: the grid stays on the same title), "keepCovers" (a new search: the titles
    // still found keep their covers, already drawn, instead of loading them again) or "newList" (another filter: one reset
    // is cheaper than matching a thousand keys, and it starts at the top anyway).
    function show(how) {
        showTimer.stop()
        results = found[filter] || null
        const keys = results ? results.keys : []
        if (how === "keepPlace") Theme.syncViewKeys(grid, resultKeys, keys)
        else if (how === "keepCovers") Theme.syncKeyList(resultKeys, keys)
        else Theme.resetKeyList(resultKeys, keys)
        // The first rows of every filter, decoded now (below): switching filters shows finished covers, not placeholders.
        let urls = []
        for (let i = 0; i < Theme.allCategories.length; ++i) {
            const list = found[Theme.allCategories[i].k]
            for (let j = 0; list && j < Math.min(list.count, grid.columns * 3); ++j) {
                const p = list.at(j).poster
                if (p && urls.indexOf(p) < 0) urls.push(p)
            }
        }
        Theme.syncKeyList(aheadKeys, urls)
    }
    ListModel { id: aheadKeys }
    Item {
        visible: false
        Repeater {
            model: aheadKeys
            // The same source and decode width as a cover in the grid (PosterCard), so the cover takes this picture as is.
            Image {   // never on screen
                required property string uid
                source: uid
                asynchronous: true
                fillMode: Image.PreserveAspectCrop   // as the cover's: part of what Qt finds a picture by
                sourceSize.width: Theme.coverDecodeWidth(grid.layout.coverWidth, Screen.devicePixelRatio)
                onStatusChanged: if (status === Image.Ready) ArtKeeper.keep(source, Theme.coverDecodeWidth(grid.layout.coverWidth, Screen.devicePixelRatio), -1, fillMode)
            }
        }
    }
    Timer { id: searchTimer; interval: 150; onTriggered: page.refresh() }
    Component.onCompleted: {
        kb.text = initialText
        kb.typing = initialText !== ""
        refresh()
        kb.forceActiveFocus()
    }
    ListModel { id: resultKeys }
    // The field and the recent searches fill what the keys leave, or the whole width while they are hidden.
    // The row under the field: the recent searches while they show, else the filters.
    readonly property Item belowField: recent.visible ? recent : filters
    readonly property real fieldWidth: page.width - Theme.gutter * 2 - (kb.shown ? kb.width + top.spacing : 0)

    // The header (keyboard, field, recent searches, filters) is a frosted bar over the results, which scroll under it.
    readonly property real headerHeight: top.y + top.height + Theme.pad(14)

    Row {
        id: top
        z: 2
        x: Theme.gutter
        y: Theme.edgeTop
        spacing: Theme.space(36)

        OnScreenKeyboard {
            id: kb
            focus: true
            wrapRight: false   // ▶ from the last key goes to the filters, or to the keyboard button from the top row
            // Typing waits for a short pause, so the results don't rebuild
            // on every letter; Results applies it at once.
            onTextChanged: searchTimer.restart()
            onDone: {
                if (searchTimer.running) { searchTimer.stop(); page.refresh() }
                if (grid.count > 0) grid.forceActiveFocus()
            }
            onExitDown: if (!shown) page.belowField.forceActiveFocus(); else if (grid.count > 0) grid.forceActiveFocus()
            // Hidden keys: EntryField moves ▶ on to its buttons itself. Shown: the keyboard button is beside the top row.
            onExitRight: if (shown) { if (row === 0) field.button.forceActiveFocus(); else page.belowField.forceActiveFocus() }
        }

        Column {
            spacing: Theme.pad(14)
            EntryField {
                id: field
                width: page.fieldWidth
                board: kb
                placeholder: qsTr("Search movies and shows")
                onButtonDown: page.belowField.forceActiveFocus()
                // Shown, the keys are to its left: their top row ends here.
                onButtonLeft: if (kb.shown) { kb.row = 0; kb.col = kb.layout[0].length - 1; kb.forceActiveFocus() }
            }
            // Recent searches (ones that led to a title), while the field is
            // empty: one press instead of typing again.
            ListView {
                id: recent
                visible: kb.text === "" && settings.recentSearches.length > 0
                width: page.fieldWidth
                height: Theme.controlH - Theme.pad(8)
                orientation: ListView.Horizontal
                spacing: Theme.pad(8)
                interactive: false
                keyNavigationEnabled: true
                clip: true
                // The searches, then Clear (the empty entry) to forget them: the TV is shared.
                model: settings.recentSearches.length > 0 ? settings.recentSearches.concat([""]) : []
                header: Text {
                    width: implicitWidth + Theme.px(12)
                    height: Theme.controlH - Theme.pad(8)
                    verticalAlignment: Text.AlignVCenter
                    text: qsTr("Recent")
                    color: Theme.textFaint
                    font.family: Theme.font
                    font.pixelSize: Theme.fontCaption
                }
                delegate: Button {
                    required property string modelData
                    required property int index
                    height: Theme.controlH - Theme.pad(8)
                    text: modelData !== "" ? modelData : qsTr("Clear")
                    icon.name: modelData !== "" ? "" : "close"
                    revealLabel: modelData === ""
                    focus: ListView.isCurrentItem
                    onActivated: {
                        if (modelData === "") { settings.recentSearches = []; kb.forceActiveFocus(); app.toast(qsTr("Recent searches cleared")); return }
                        kb.text = modelData; kb.typing = true; kb.forceActiveFocus()
                    }
                }
                Keys.onUpPressed: (kb.shown ? field.button : kb).forceActiveFocus()
                Keys.onDownPressed: filters.forceActiveFocus()
                Keys.onLeftPressed: if (currentIndex > 0) decrementCurrentIndex(); else kb.forceActiveFocus()
            }
            ListView {
                id: filters
                width: Math.min(contentWidth, page.fieldWidth)
                height: Theme.tabH
                orientation: ListView.Horizontal
                spacing: Theme.pad(8)
                interactive: false
                model: Theme.allCategories
                // Tabs like Home's categories and a show's seasons: the row keeps the focus, ◀ ▶ select the next filter
                // at once, the selected one is lit while the row has the focus, the count in a chip.
                keyNavigationEnabled: false
                currentIndex: Math.max(0, Theme.allCategories.findIndex(function(c) { return c.k === page.filter }))
                function choose(i) {
                    if (i < 0 || i >= count || Theme.allCategories[i].k === page.filter) return
                    sounds.play("activate")
                    page.filter = Theme.allCategories[i].k
                    showTimer.restart()
                }
                delegate: TabPill {
                    id: pill
                    required property var modelData
                    required property int index
                    readonly property int n: page.counts[modelData.k] || 0
                    label: modelData.t
                    // A filter with nothing in it shows no number, unless it is the one being looked at.
                    count: n > 0 || sel ? String(n) : ""
                    sel: page.filter === modelData.k
                    lit: sel && filters.activeFocus
                    onActivated: { filters.choose(index); filters.forceActiveFocus() }
                }
                Keys.onDownPressed: if (grid.count > 0) grid.forceActiveFocus(); else kb.forceActiveFocus()
                Keys.onUpPressed: (recent.visible ? recent : kb.shown ? field.button : kb).forceActiveFocus()
                Keys.onLeftPressed: if (currentIndex > 0) choose(currentIndex - 1); else kb.forceActiveFocus()
                Keys.onRightPressed: choose(currentIndex + 1)
                // A goes down to the results, as on Home's tabs.
                Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat && grid.count > 0) grid.forceActiveFocus() }
                Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat && grid.count > 0) grid.forceActiveFocus() }
            }
        }
    }

    // Frosted while the results pass under it, as Home's category bar.
    GlassPanel {
        z: 1
        width: page.width
        height: page.headerHeight
        sourceItem: resultArea
        sourceRect: Qt.rect(0, 0, width, height)
        // The results under it are not there to click, hover or drag (the wheel still scrolls them).
        MouseArea { anchors.fill: parent; hoverEnabled: true }
    }

    // The results' own area: the whole page, so the frosted bar blurs a full-width copy.
    Item {
        id: resultArea
        anchors.fill: parent
        clip: true

        CoverGrid {
            id: grid
            span: page.width - Theme.gutter * 2
            anchors { top: parent.top; bottom: parent.bottom; bottomMargin: bottomBar.height }
            topMargin: page.headerHeight + Theme.pad(12) - layout.cardY
            // The margin changes with the keyboard shown or hidden: the first row stays in view.
            onTopMarginChanged: if (currentIndex < columns) contentY = originY - topMargin
            // The title page's cover, decoded while focus rests here (as on Home), so opening it shows it at once.
            onCurrentIndexChanged: pageCover.restart()
            Timer { id: pageCover; interval: 180; onTriggered: ArtKeeper.keepPageCover(grid.cardAt(grid.currentIndex)) }
            preferredHighlightBegin: topMargin + Theme.px(10)
            preferredHighlightEnd: height - Theme.px(80)
            model: resultKeys
            items: page.results
            onOpened: (card) => { page.remember(); app.openCard(card) }
            onUpFromTop: kb.forceActiveFocus()
            // Going down before the covers followed the tab: they catch up first, so A never opens the old tab's title.
            onActiveFocusChanged: if (activeFocus && showTimer.running) page.show("newList")
            // (☰ is the grid's own.)
            Keys.onPressed: (e) => {
                const c = cardAt(currentIndex)
                if (e.key === Qt.Key_F2 && c) { library.toggleFavorite(c.type, c.id); e.accepted = true }
                else if (e.text.length === 1 && e.text > " ") { kb.text += e.text; kb.typing = true; kb.forceActiveFocus(); e.accepted = true }
                else if (e.key === Qt.Key_Backspace) { kb.text = kb.text.slice(0, -1); kb.forceActiveFocus(); e.accepted = true }
            }
        }
    }

    EmptyState {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: Math.round(page.headerHeight / 2)
        visible: grid.count === 0
        art: "search"
        title: kb.text === "" ? qsTr("Nothing here yet") : qsTr("Nothing found for “%1”").arg(kb.text)
        message: qsTr("Try fewer letters or another filter.")
        compact: true
    }

    // The results scroll under the hints too: they sit on a frosted strip, as on Home.
    GlassPanel {
        id: bottomBar
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Theme.px(60)
        sourceItem: resultArea
        sourceRect: Qt.rect(0, resultArea.height - height, width, height)
        opacity: hints.shown && grid.count > 0 ? 1 : 0
        Fade on opacity { duration: Theme.dur.fade }
    }
    HintBar {
        id: hints
        x: Theme.gutter
        y: bottomBar.y + Math.round((bottomBar.height - height) / 2)
        hints: grid.activeFocus
               ? [{ btn: "A", text: qsTr("Open") }, { btn: "A", text: qsTr("More options"), hold: true }, { btn: "☰", text: qsTr("More options") }, { btn: "X", text: qsTr("Favorite") }, { btn: "B", text: qsTr("Back") }]
               : filters.activeFocus || recent.activeFocus
               ? [{ btn: "A", text: qsTr("Select") }, { btn: "B", text: qsTr("Back") }]
               : [{ btn: "A", text: qsTr("Type") }, { btn: "LB", text: qsTr("Delete word") }, { btn: "B", text: qsTr("Back") }].filter(function(h) { return h.btn !== "A" || (!kb.shown && launchedFromSteam) })
    }

    Keys.onEscapePressed: (e) => {
        if (e.isAutoRepeat) return
        if (grid.activeFocus || filters.activeFocus || recent.activeFocus || field.controlFocused) kb.forceActiveFocus()
        else app.back()
    }
}
