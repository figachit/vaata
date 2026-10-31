import QtQuick

// Search and browse the whole library: keyboard on top, poster grid below.
FocusScope {
    id: page
    property var results: []
    property string filter: "all"   // all, movies, shows
    property string initialText: ""

    function refresh() {
        var all = library.search(kb.text)
        if (filter !== "all") {
            var want = filter === "movies" ? "movie" : "show"
            all = all.filter(function(c) { return c.type === want })
        }
        results = all
    }
    onResultsChanged: Theme.syncKeys(resultKeys, results, Theme.cardKey)
    Component.onCompleted: {
        kb.text = initialText
        kb.typing = initialText !== ""
        refresh()
        kb.forceActiveFocus()
    }
    Connections { target: library; function onRevisionChanged() { page.refresh() } }
    ListModel { id: resultKeys }

    Row {
        id: top
        x: Theme.gutter
        y: Theme.px(32)
        spacing: Theme.px(36)

        OnScreenKeyboard {
            id: kb
            focus: true
            doneLabel: qsTr("Results")
            onTextChanged: page.refresh()
            onDone: if (grid.count > 0) grid.forceActiveFocus()
            onExitDown: if (grid.count > 0) grid.forceActiveFocus()
            onExitRight: filters.forceActiveFocus()
        }

        Column {
            spacing: Theme.px(14)
            Text {
                width: page.width - kb.width - Theme.gutter * 2 - top.spacing
                text: kb.text === "" ? qsTr("Search movies and shows") : kb.text + "▏"
                color: kb.text === "" ? Theme.textFaint : Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontHero * 0.8
                font.weight: Font.Bold
                elide: Text.ElideLeft
            }
            Text {
                text: qsTr("%n title(s)", "", page.results.length)
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
            }
            ListView {
                id: filters
                width: Theme.px(420)
                height: Theme.px(44)
                orientation: ListView.Horizontal
                spacing: Theme.px(8)
                interactive: false
                model: [{ k: "all", t: qsTr("All") }, { k: "movies", t: qsTr("Movies") }, { k: "shows", t: qsTr("TV Shows") }]
                delegate: Button {
                    text: modelData.t
                    checked: page.filter === modelData.k
                    focus: ListView.isCurrentItem
                    onActivated: { page.filter = modelData.k; page.refresh() }
                }
                Keys.onDownPressed: if (grid.count > 0) grid.forceActiveFocus(); else kb.forceActiveFocus()
                Keys.onLeftPressed: if (currentIndex > 0) decrementCurrentIndex(); else kb.forceActiveFocus()
            }
        }
    }

    GridView {
        id: grid
        anchors { top: top.bottom; topMargin: Theme.px(28); left: parent.left; right: parent.right; bottom: hints.top; bottomMargin: Theme.px(8) }
        leftMargin: Theme.gutter
        rightMargin: Theme.gutter
        clip: true
        cellWidth: Theme.px(150) + Theme.px(22)
        cellHeight: Theme.px(225) + Theme.px(70)
        model: resultKeys
        keyNavigationEnabled: true
        highlightFollowsCurrentItem: true
        preferredHighlightBegin: Theme.px(10)
        preferredHighlightEnd: height - Theme.px(10)
        highlightRangeMode: GridView.ApplyRange
        cacheBuffer: Theme.px(600)
        delegate: Item {
            required property int index
            width: grid.cellWidth
            height: grid.cellHeight
            PosterCard {
                anchors.centerIn: parent
                card: page.results[index] || ({})
                focused: GridView.isCurrentItem && grid.activeFocus
                hovered: gridMouse.containsMouse
            }
            MouseArea {
                id: gridMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: app.openCard(page.results[index])
            }
        }
        Keys.onReturnPressed: if (currentIndex >= 0) app.openCard(page.results[currentIndex])
        Keys.onUpPressed: (e) => {
            if (currentIndex < Math.floor(width / cellWidth)) kb.forceActiveFocus()
            else moveCurrentIndexUp()
        }
        Keys.onPressed: (e) => {
            var c = page.results[currentIndex]
            if (e.key === Qt.Key_F2 && c) { library.toggleFavorite(c.type, c.id); e.accepted = true }
            else if (e.text.length === 1 && e.text > " ") { kb.text += e.text; kb.typing = true; kb.forceActiveFocus(); e.accepted = true }
            else if (e.key === Qt.Key_Backspace) { kb.text = kb.text.slice(0, -1); kb.forceActiveFocus(); e.accepted = true }
        }
    }

    Text {
        anchors.centerIn: grid
        visible: grid.count === 0
        text: qsTr("Nothing found")
        color: Theme.textFaint
        font.family: Theme.font
        font.pixelSize: Theme.fontTitle
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(16) }
        hints: grid.activeFocus
               ? [{ btn: "A", text: qsTr("Open") }, { btn: "X", text: qsTr("Favorite") }, { btn: "B", text: qsTr("Back") }]
               : [{ btn: "A", text: qsTr("Type") }, { btn: "X", text: qsTr("Delete") }, { btn: "Y", text: qsTr("Space") }, { btn: "☰", text: qsTr("Results") }, { btn: "B", text: qsTr("Back") }]
    }

    Keys.onEscapePressed: {
        if (grid.activeFocus) kb.forceActiveFocus()
        else app.back()
    }
}
