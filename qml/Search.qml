import QtQuick

LibraryPage {
    id: page
    followLibrary: true
    onLibraryChanged: refresh(true)
    backKeys: false
    property var results: null
    property string filter: "all"
    property string initialText: ""

    function remember() {
        const q = kb.text.trim()
        if (q === "") return
        const list = settings.recentSearches.filter(function(s) { return s.toLowerCase() !== q.toLowerCase() })
        list.unshift(q)
        settings.recentSearches = list.slice(0, 6)
    }
    // keepPlace: the library changed under the results, so the grid stays on the same title.
    property var counts: ({})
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
    // Waits for the presses to rest: a screen of new covers takes a frame or more.
    Timer { id: showTimer; interval: Theme.dur.enterQuick; onTriggered: page.show("newList") }
    // "keepPlace", "keepCovers" (a new search: covers still found are not loaded again) or "newList" (another filter:
    // a reset is cheaper than matching a thousand keys).
    function show(how) {
        showTimer.stop()
        results = found[filter] || null
        const keys = results ? results.keys : []
        if (how === "keepPlace") Theme.syncViewKeys(grid, resultKeys, keys)
        else if (how === "keepCovers") Theme.syncKeyList(resultKeys, keys)
        else Theme.resetKeyList(resultKeys, keys)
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
            // The same source, width and fill as in PosterCard, or Qt decodes it again.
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
    readonly property Item belowField: recent.visible ? recent : filters
    readonly property real fieldWidth: page.width - Theme.gutter * 2 - (kb.shown ? kb.width + top.spacing : 0)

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
            wrapRight: false
            // So the results don't rebuild on every letter.
            onTextChanged: searchTimer.restart()
            onDone: {
                if (searchTimer.running) { searchTimer.stop(); page.refresh() }
                if (grid.count > 0) grid.forceActiveFocus()
            }
            onExitDown: if (!shown) page.belowField.forceActiveFocus(); else if (grid.count > 0) grid.forceActiveFocus()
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
                onButtonLeft: if (kb.shown) { kb.row = 0; kb.col = kb.layout[0].length - 1; kb.forceActiveFocus() }
            }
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
                // The empty entry is Clear: the TV is shared.
                model: settings.recentSearches.length > 0 ? settings.recentSearches.concat([""]) : []
                header: Label {
                    width: implicitWidth + Theme.px(12)
                    height: Theme.controlH - Theme.pad(8)
                    verticalAlignment: Text.AlignVCenter
                    text: qsTr("Recent")
                    color: Theme.textFaint
                    role: "caption"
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
                    count: n > 0 || sel ? String(n) : ""
                    sel: page.filter === modelData.k
                    lit: sel && filters.activeFocus
                    onActivated: { filters.choose(index); filters.forceActiveFocus() }
                }
                Keys.onDownPressed: if (grid.count > 0) grid.forceActiveFocus(); else kb.forceActiveFocus()
                Keys.onUpPressed: (recent.visible ? recent : kb.shown ? field.button : kb).forceActiveFocus()
                Keys.onLeftPressed: if (currentIndex > 0) choose(currentIndex - 1); else kb.forceActiveFocus()
                Keys.onRightPressed: choose(currentIndex + 1)
                Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat && grid.count > 0) grid.forceActiveFocus() }
                Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat && grid.count > 0) grid.forceActiveFocus() }
            }
        }
    }

    GlassPanel {
        z: 1
        width: page.width
        height: page.headerHeight
        sourceItem: resultArea
        sourceRect: Qt.rect(0, 0, width, height)
        // The results under it must not take clicks; the wheel still scrolls them.
        MouseArea { anchors.fill: parent; hoverEnabled: true }
    }

    Item {
        id: resultArea
        anchors.fill: parent
        clip: true

        CoverGrid {
            id: grid
            span: page.width - Theme.gutter * 2
            anchors { top: parent.top; bottom: parent.bottom; bottomMargin: bottomBar.height }
            topMargin: page.headerHeight + Theme.pad(12) - layout.cardY
            onTopMarginChanged: if (currentIndex < columns) contentY = originY - topMargin
            onCurrentIndexChanged: pageCover.restart()
            Timer { id: pageCover; interval: 180; onTriggered: ArtKeeper.keepPageCover(grid.cardAt(grid.currentIndex)) }
            preferredHighlightBegin: topMargin + Theme.px(10)
            preferredHighlightEnd: height - Theme.px(80)
            model: resultKeys
            items: page.results
            onOpened: (card) => { page.remember(); app.openCard(card) }
            onUpFromTop: kb.forceActiveFocus()
            // The covers catch up first, so A never opens the old tab's title.
            onActiveFocusChanged: if (activeFocus && showTimer.running) page.show("newList")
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

    GlassPanel {
        id: bottomBar
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Theme.hintStrip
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
