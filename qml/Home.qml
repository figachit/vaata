import QtQuick

FocusScope {
    id: home
    property var rowData: []
    property var focusedCard: rows.currentItem ? rows.currentItem.currentCard : null

    function refresh() {
        var data = library.homeRows()
        rowData = data
        if (Theme.syncKeys(rowKeys, data, function(r) { return r.key }))
            rows.currentIndex = 0
    }
    Connections {
        target: library
        function onRevisionChanged() { home.refresh() }
    }
    Component.onCompleted: refresh()

    // Rows appear asynchronously after the first scan; make sure something
    // inside the page always holds focus.
    function focusContent() {
        if (!home.activeFocus || topBar.activeFocus) return
        if (rows.count > 0) { if (!rows.activeFocus) rows.forceActiveFocus() }
        else if (!emptyState.activeFocus) addBtn.forceActiveFocus()
    }
    onActiveFocusChanged: if (activeFocus) Qt.callLater(focusContent)

    ListModel { id: rowKeys }

    Hero {
        id: hero
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: parent.height * 0.52
        card: home.focusedCard
    }

    // --- Top bar ---------------------------------------------------------
    FocusScope {
        id: topBar
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: Theme.px(64)

        Text {
            x: Theme.gutter
            anchors.verticalCenter: parent.verticalCenter
            text: "KINAZAL"
            color: Theme.accent
            font.family: Theme.font
            font.pixelSize: Theme.px(22)
            font.weight: Font.Black
            font.letterSpacing: Theme.px(3)
        }
        Row {
            anchors { right: parent.right; rightMargin: Theme.gutter; verticalCenter: parent.verticalCenter }
            spacing: Theme.px(12)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: library.status
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontSmall
            }
            Button {
                id: searchBtn
                text: qsTr("Search")
                icon: "⌕"
                focus: true
                KeyNavigation.right: settingsBtn
                onActivated: app.openSearch()
            }
            Button {
                id: settingsBtn
                text: qsTr("Settings")
                icon: "⚙"
                onActivated: app.openSettings()
            }
        }
        Keys.onDownPressed: if (rows.count > 0) rows.forceActiveFocus(); else emptyState.forceActiveFocus()
    }

    // --- Rows --------------------------------------------------------------
    ListView {
        id: rows
        anchors { left: parent.left; right: parent.right; top: hero.bottom; bottom: hints.top; topMargin: Theme.px(8) }
        clip: true
        focus: true
        model: rowKeys
        spacing: Theme.px(20)
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: 0
        preferredHighlightEnd: Theme.px(60)
        highlightMoveDuration: 260
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: true
        visible: count > 0
        onCountChanged: Qt.callLater(home.focusContent)

        delegate: CardRow {
            required property int index
            width: rows.width
            title: home.rowData[index] ? home.rowData[index].title : ""
            items: home.rowData[index] ? home.rowData[index].items : []
            focus: ListView.isCurrentItem
            opacity: ListView.isCurrentItem ? 1 : 0.55
            Behavior on opacity { NumberAnimation { duration: Theme.anim } }
            onActivated: (card) => app.openCard(card)
            onSecondary: (card) => {
                library.toggleFavorite(card.type, card.type === "episode" ? card.showId : card.id)
                app.toast(card.favorite ? qsTr("Removed from favorites") : qsTr("Added to favorites"))
            }
        }

        Keys.onUpPressed: (e) => {
            if (currentIndex > 0) decrementCurrentIndex()
            else searchBtn.forceActiveFocus()
        }
    }

    // --- Empty library -----------------------------------------------------
    FocusScope {
        id: emptyState
        anchors.centerIn: parent
        width: Theme.px(560)
        height: emptyCol.implicitHeight
        visible: rows.count === 0

        Column {
            id: emptyCol
            width: parent.width
            spacing: Theme.px(18)
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: library.scanning ? qsTr("Scanning your library…") : qsTr("Your library is empty")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontTitle
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: !library.scanning
                text: qsTr("Add a folder with movies or TV shows. Kinazal groups episodes by show and season automatically.")
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
            }
            Button {
                id: addBtn
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !library.scanning
                primary: true
                focus: true
                text: qsTr("Add folder")
                onActivated: app.openFolderPicker()
            }
        }
        Keys.onUpPressed: searchBtn.forceActiveFocus()
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(16) }
        hints: [
            { btn: "A", text: qsTr("Open") },
            { btn: "X", text: qsTr("Favorite") },
            { btn: "Y", text: qsTr("Search") },
            { btn: "☰", text: qsTr("Settings") },
            { btn: "B", text: qsTr("Quit") },
        ]
    }

    Keys.onPressed: (e) => {
        switch (e.key) {
        case Qt.Key_F1: case Qt.Key_F3: case Qt.Key_Slash:
            app.openSearch(); e.accepted = true; break
        case Qt.Key_Menu: case Qt.Key_F10:
            app.openSettings(); e.accepted = true; break
        case Qt.Key_Backspace:
        case Qt.Key_Escape: case Qt.Key_Back:
            if (!rows.activeFocus && rows.count > 0) rows.forceActiveFocus()
            else app.confirmQuit()
            e.accepted = true; break
        default:
            var t = e.text
            // Letters (any script) or digits start a search.
            if (t.length === 1 && (t.toLowerCase() !== t.toUpperCase() || (t >= "0" && t <= "9"))) {
                app.openSearch(t); e.accepted = true
            }
        }
    }
}
