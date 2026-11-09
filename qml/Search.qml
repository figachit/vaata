import QtQuick
import QtQuick.Controls as QQC

// Search and browse the whole library: keyboard on top, poster grid below.
FocusScope {
    id: page
    // Opaque, so Home doesn't show through while this page fades in over it
    // (and then vanish at once when the fade ends).
    Rectangle { anchors.fill: parent; color: Theme.bg }
    property var results: []
    property string filter: "all"   // all, movies, shows
    property string initialText: ""

    // A search that led to a title goes to the front of the recent ones.
    function remember() {
        var q = kb.text.trim()
        if (q === "") return
        var list = settings.recentSearches.filter(function(s) { return s.toLowerCase() !== q.toLowerCase() })
        list.unshift(q)
        settings.recentSearches = list.slice(0, 6)
    }
    function refresh() {
        stale = false
        results = library.search(kb.text, filter)
    }
    onResultsChanged: Theme.syncKeys(resultKeys, results, Theme.cardKey)
    Timer { id: searchTimer; interval: 150; onTriggered: page.refresh() }
    Component.onCompleted: {
        kb.text = initialText
        kb.typing = initialText !== ""
        refresh()
        kb.forceActiveFocus()
    }
    // Library changes while another page is on top (the player saves its
    // progress every few seconds) are caught up on when this page is back.
    readonly property bool onTop: QQC.StackView.status === QQC.StackView.Active
    property bool stale: false
    onOnTopChanged: if (onTop && stale) refresh()
    Connections { target: library; function onRevisionChanged() { if (page.onTop) page.refresh(); else page.stale = true } }
    ListModel { id: resultKeys }

    Row {
        id: top
        x: Theme.gutter
        y: Theme.edgeTop
        spacing: Theme.px(36)

        OnScreenKeyboard {
            id: kb
            focus: true
            doneLabel: qsTr("Results")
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
            spacing: Theme.px(14)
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
                height: Theme.px(44)
                orientation: ListView.Horizontal
                spacing: Theme.px(8)
                interactive: false
                // ListView only handles arrow keys while interactive unless asked.
                keyNavigationEnabled: true
                model: [{ k: "all", t: qsTr("All") }, { k: "movies", t: qsTr("Movies") }, { k: "shows", t: qsTr("Series") }, { k: "other", t: qsTr("Other") }]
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
                height: Theme.px(36)
                orientation: ListView.Horizontal
                spacing: Theme.px(8)
                interactive: false
                keyNavigationEnabled: true
                clip: true
                model: settings.recentSearches
                header: Text {
                    width: implicitWidth + Theme.px(12)
                    height: Theme.px(36)
                    verticalAlignment: Text.AlignVCenter
                    text: qsTr("Recent")
                    color: Theme.textFaint
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSmall
                }
                delegate: Button {
                    required property string modelData
                    required property int index
                    height: Theme.px(36)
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

    GridView {
        id: grid
        // Fills the width between the gutters (see CoverGridLayout). Placed
        // with x and an exact width: margins kept a stale offset when the
        // window was resized after start-up.
        readonly property CoverGridLayout layout: CoverGridLayout { span: page.width - Theme.gutter * 2 }
        readonly property int columns: layout.columns
        anchors { top: top.bottom; topMargin: Theme.px(28) - layout.cardY + Theme.px(10); bottom: hints.top; bottomMargin: Theme.px(8) }
        x: layout.x
        width: layout.width
        clip: true
        cellWidth: layout.cellWidth
        cellHeight: layout.cellHeight
        model: resultKeys
        keyNavigationEnabled: true
        // Down into a shorter last row lands on its last item instead of doing nothing.
        Keys.onDownPressed: {
            var cols = columns
            if (currentIndex + cols < count) moveCurrentIndexDown()
            else if (Math.floor(currentIndex / cols) < Math.floor((count - 1) / cols)) currentIndex = count - 1
        }
        highlightFollowsCurrentItem: true
        preferredHighlightBegin: Theme.px(10)
        preferredHighlightEnd: height - Theme.px(10)
        highlightRangeMode: GridView.ApplyRange
        cacheBuffer: Theme.px(600)
        delegate: Item {
            id: cell
            required property int index
            // Attached properties only exist on the delegate root.
            readonly property bool isCurrent: GridView.isCurrentItem
            width: grid.cellWidth
            height: grid.cellHeight
            PosterCard {
                anchors.horizontalCenter: parent.horizontalCenter
                y: grid.layout.cardY
                artWidth: grid.layout.coverWidth
                artHeight: grid.layout.coverHeight
                showLabel: grid.layout.labels
                card: page.results[index] || ({})
                focused: cell.isCurrent && grid.activeFocus
                holding: focused && gridHold.down
                pressed: gridMouse.pressed && !gridMouse.menuOpened
                hovered: gridMouse.containsMouse
            }
            MouseArea {
                id: gridMouse
                pressAndHoldInterval: 550   // as holding A
                property bool menuOpened: false   // the hold opened the menu: the card stops looking pressed
                onPressed: menuOpened = false
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { grid.currentIndex = index; grid.forceActiveFocus(); page.remember(); app.openCard(page.results[index]) }
                onPressAndHold: { gridMouse.menuOpened = true;  grid.currentIndex = index; grid.forceActiveFocus(); app.titleMenu(page.results[index]) }
            }
        }
        flickableDirection: Flickable.VerticalFlick
        HoldAction {
            id: gridHold
            onTap: if (grid.currentIndex >= 0) { page.remember(); app.openCard(page.results[grid.currentIndex]) }
            onHeld: app.titleMenu(page.results[grid.currentIndex])
        }
        Keys.onReturnPressed: (e) => gridHold.pressed(e)
        Keys.onEnterPressed: (e) => gridHold.pressed(e)
        Keys.onReleased: (e) => { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) gridHold.released(e) }
        Keys.onUpPressed: (e) => {
            if (currentIndex < columns) kb.forceActiveFocus()
            else moveCurrentIndexUp()
        }
        Keys.onPressed: (e) => {
            var c = page.results[currentIndex]
            if (e.key === Qt.Key_F2 && c) { library.toggleFavorite(c.type, c.id); e.accepted = true }
            else if ((e.key === Qt.Key_Menu || e.key === Qt.Key_F10) && c) { app.titleMenu(c); e.accepted = true }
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
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(16) }
        hints: grid.activeFocus
               ? [{ btn: "A", text: qsTr("Open") }, { btn: "☰", text: qsTr("Options") }, { btn: "X", text: qsTr("Favorite") }, { btn: "B", text: qsTr("Back") }]
               : filters.activeFocus
               ? [{ btn: "A", text: qsTr("Select") }, { btn: "B", text: qsTr("Back") }]
               : [{ btn: "LB", text: qsTr("Delete word"), key: Qt.Key_PageUp }, { btn: "B", text: qsTr("Back") }]
    }

    Keys.onEscapePressed: {
        if (grid.activeFocus || filters.activeFocus) kb.forceActiveFocus()
        else app.back()
    }
}
