import QtQuick

// Search and browse the whole library: keyboard on top, poster grid below.
LibraryPage {
    id: page
    followLibrary: true
    onLibraryChanged: refresh(true)
    backKeys: false   // its own Back handling, below
    property var results: []
    property string filter: "all"   // all, movies, shows, other
    property string initialText: ""

    // A search that led to a title goes to the front of the recent ones.
    function remember() {
        var q = kb.text.trim()
        if (q === "") return
        var list = settings.recentSearches.filter(function(s) { return s.toLowerCase() !== q.toLowerCase() })
        list.unshift(q)
        settings.recentSearches = list.slice(0, 6)
    }
    // keepPlace: the library changed under the results (a title hidden, say):
    // the grid stays on the same title. A new search starts at the top.
    function refresh(keepPlace) {
        results = library.search(kb.text, filter)
        if (keepPlace === true) Theme.syncView(grid, resultKeys, results, Theme.cardKey)
        else Theme.syncKeys(resultKeys, results, Theme.cardKey)
    }
    Timer { id: searchTimer; interval: 150; onTriggered: page.refresh() }
    Component.onCompleted: {
        kb.text = initialText
        kb.typing = initialText !== ""
        refresh()
        kb.forceActiveFocus()
    }
    ListModel { id: resultKeys }

    Row {
        id: top
        x: Theme.gutter
        y: Theme.edgeTop
        spacing: Theme.space(36)

        OnScreenKeyboard {
            id: kb
            focus: true
            doneLabel: qsTr("Results")
            wrapRight: false   // ▶ from the last key goes to the filters
            // Typing waits for a short pause, so the results don't rebuild
            // on every letter; Results applies it at once.
            onTextChanged: searchTimer.restart()
            onDone: {
                if (searchTimer.running) { searchTimer.stop(); page.refresh() }
                if (grid.count > 0) grid.forceActiveFocus()
            }
            onExitDown: if (grid.count > 0) grid.forceActiveFocus()
            onExitRight: filters.forceActiveFocus()
        }

        Column {
            spacing: Theme.pad(14)
            Text {
                width: page.width - kb.width - Theme.gutter * 2 - top.spacing
                text: kb.text === "" ? qsTr("Search movies and shows") : kb.displayText
                color: kb.text === "" ? Theme.textFaint : Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontPage
                font.letterSpacing: Theme.displaySpacing(Theme.fontPage)
                font.weight: Font.Bold
                elide: Text.ElideLeft
            }
            Text {
                text: page.results.length === 1 ? qsTr("1 title") : qsTr("%1 titles").arg(page.results.length)
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
            }
            ListView {
                id: filters
                width: Theme.px(480)
                height: Theme.controlH
                orientation: ListView.Horizontal
                spacing: Theme.pad(8)
                interactive: false
                // ListView only handles arrow keys while interactive unless asked.
                keyNavigationEnabled: true
                model: Theme.allCategories
                delegate: Button {
                    text: modelData.t
                    checked: page.filter === modelData.k
                    focus: ListView.isCurrentItem
                    onActivated: { filters.currentIndex = index; page.filter = modelData.k; page.refresh() }
                }
                Keys.onDownPressed: {
                    if (recent.visible) recent.forceActiveFocus()
                    else if (grid.count > 0) grid.forceActiveFocus()
                    else kb.forceActiveFocus()
                }
                Keys.onLeftPressed: if (currentIndex > 0) decrementCurrentIndex(); else kb.forceActiveFocus()
            }
            // Recent searches (ones that led to a title), while the field is
            // empty: one press instead of typing again.
            ListView {
                id: recent
                visible: kb.text === "" && count > 0
                width: page.width - kb.width - Theme.gutter * 2 - top.spacing
                height: Theme.controlH - Theme.pad(8)
                orientation: ListView.Horizontal
                spacing: Theme.pad(8)
                interactive: false
                keyNavigationEnabled: true
                clip: true
                model: settings.recentSearches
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
                    text: modelData
                    focus: ListView.isCurrentItem
                    onActivated: { kb.text = modelData; kb.typing = true; kb.forceActiveFocus() }
                }
                Keys.onUpPressed: filters.forceActiveFocus()
                Keys.onDownPressed: if (grid.count > 0) grid.forceActiveFocus()
                Keys.onLeftPressed: if (currentIndex > 0) decrementCurrentIndex(); else kb.forceActiveFocus()
            }
        }
    }

    CoverGrid {
        id: grid
        span: page.width - Theme.gutter * 2
        anchors { top: top.bottom; topMargin: Theme.gap(28) - layout.cardY + Theme.pad(10); bottom: hints.top; bottomMargin: Theme.pad(8) }
        clip: true
        model: resultKeys
        items: page.results
        onOpened: (card) => { page.remember(); app.openCard(card) }
        onUpFromTop: kb.forceActiveFocus()
        // (☰ is the grid's own.)
        Keys.onPressed: (e) => {
            var c = page.results[currentIndex]
            if (e.key === Qt.Key_F2 && c) { library.toggleFavorite(c.type, c.id); e.accepted = true }
            else if (e.text.length === 1 && e.text > " ") { kb.text += e.text; kb.typing = true; kb.forceActiveFocus(); e.accepted = true }
            else if (e.key === Qt.Key_Backspace) { kb.text = kb.text.slice(0, -1); kb.forceActiveFocus(); e.accepted = true }
        }
    }

    EmptyState {
        anchors.centerIn: grid
        visible: grid.count === 0
        art: "search"
        title: kb.text === "" ? qsTr("Nothing in this filter") : qsTr("Nothing found for “%1”").arg(kb.text)
        message: qsTr("Try fewer letters, part of the title, or another filter.")
        compact: true
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.gap(16) }
        hints: grid.activeFocus
               ? [{ btn: "A", text: qsTr("Open") }, { btn: "☰", text: qsTr("Options") }, { btn: "X", text: qsTr("Favorite") }, { btn: "B", text: qsTr("Back") }]
               : filters.activeFocus
               ? [{ btn: "A", text: qsTr("Select") }, { btn: "B", text: qsTr("Back") }]
               : [{ btn: "LB", text: qsTr("Delete word"), key: Qt.Key_PageUp }, { btn: "B", text: qsTr("Back") }]
    }

    Keys.onEscapePressed: (e) => {
        if (e.isAutoRepeat) return
        if (grid.activeFocus || filters.activeFocus) kb.forceActiveFocus()
        else app.back()
    }
}
