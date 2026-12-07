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
    function refresh(keepPlace) {
        let found = {}, n = {}
        for (let i = 0; i < Theme.allCategories.length; ++i) {
            const k = Theme.allCategories[i].k
            found[k] = library.search(kb.text, k)
            n[k] = found[k].length
        }
        counts = n
        results = found[filter]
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
                fill: Theme.surfaceHi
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
                    subtle: modelData === ""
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
                // ListView only handles arrow keys while interactive unless asked.
                keyNavigationEnabled: true
                model: Theme.allCategories
                // Tabs like Home's categories: the selected one filled, the focused one lit, the count in a chip.
                delegate: FocusScope {
                    id: tab
                    required property var modelData
                    required property int index
                    readonly property int n: page.counts[modelData.k] || 0
                    width: pill.width
                    height: pill.height
                    focus: ListView.isCurrentItem
                    function choose() {
                        sounds.play("activate")
                        filters.currentIndex = index
                        page.filter = modelData.k
                        page.refresh()
                    }
                    TabPill {
                        id: pill
                        label: tab.modelData.t
                        // A filter with nothing in it shows no number, unless it is the one being looked at.
                        count: tab.n > 0 || sel ? String(tab.n) : ""
                        chip: true
                        sel: page.filter === tab.modelData.k
                        lit: tab.activeFocus
                        hovered: tabMouse.containsMouse && app.hoverAt(pill)
                        pressedLook: tabMouse.pressed
                    }
                    MouseArea { id: tabMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tab.choose() }
                    Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) tab.choose() }
                    Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) tab.choose() }
                }
                Keys.onDownPressed: if (grid.count > 0) grid.forceActiveFocus(); else kb.forceActiveFocus()
                Keys.onUpPressed: (recent.visible ? recent : kb.shown ? field.button : kb).forceActiveFocus()
                Keys.onLeftPressed: if (currentIndex > 0) decrementCurrentIndex(); else kb.forceActiveFocus()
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
            anchors { top: parent.top; bottom: parent.bottom; bottomMargin: hints.height + Theme.gap(16) + Theme.pad(8) }
            topMargin: page.headerHeight + Theme.pad(12) - layout.cardY
            // The margin changes with the keyboard shown or hidden: the first row stays in view.
            onTopMarginChanged: if (currentIndex < columns) contentY = originY - topMargin
            preferredHighlightBegin: topMargin + Theme.px(10)
            preferredHighlightEnd: height - Theme.px(80)
            model: resultKeys
            items: page.results
            onOpened: (card) => { page.remember(); app.openCard(card) }
            onUpFromTop: kb.forceActiveFocus()
            // (☰ is the grid's own.)
            Keys.onPressed: (e) => {
                const c = page.results[currentIndex]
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

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.gap(16) }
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
