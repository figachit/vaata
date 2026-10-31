import QtQuick
import QtQuick.Window
import QtQuick.Controls as QQC

Window {
    id: app
    width: 1280
    height: 800
    visible: true
    color: Theme.bg
    title: "Kinazal"
    visibility: startFullScreen ? Window.FullScreen : Window.Windowed

    Binding { target: Theme; property: "scale"; value: Math.max(0.6, Math.min(app.width / 1280, app.height / 800)) }

    function openCard(card) {
        if (card.type === "episode")
            playItem(card.id, card)
        else
            stack.push(detailsComp, { type: card.type, itemId: card.id })
    }
    function openDetails(type, id) { stack.push(detailsComp, { type: type, itemId: id }) }
    function openSearch(text) { stack.push(searchComp, { initialText: text || "" }) }
    function openSettings() { stack.push(settingsComp) }
    function openFolderPicker() { stack.push(folderComp) }
    function openIdentify(type, id, title, year) {
        stack.push(identifyComp, { type: type, itemId: id, initialQuery: title + (year > 0 ? " " + year : "") })
    }
    function back() { if (stack.depth > 1) stack.pop() }
    function toast(msg) { toastItem.show(msg) }

    // Ask resume / start over when there is a saved position.
    function playItem(itemId, card) {
        var info = library.playInfo(itemId)
        if (!info.path) return
        if (info.position > 30) {
            dialog.open(info.title, info.subtitle || "", [
                { text: qsTr("Resume from %1").arg(Theme.formatTime(info.position)),
                  action: function() { startPlayer(itemId, info.position) } },
                { text: qsTr("Play from beginning"), action: function() { startPlayer(itemId, 0) } },
            ])
        } else {
            startPlayer(itemId, 0)
        }
    }
    function startPlayer(itemId, position) {
        stack.push(playerComp, { itemId: itemId, startPosition: position })
    }
    function confirmQuit() {
        dialog.open(qsTr("Quit Kinazal?"), "", [
            { text: qsTr("Quit"), action: function() { Qt.quit() } },
            { text: qsTr("Cancel"), action: null },
        ])
    }

    QQC.StackView {
        id: stack
        anchors.fill: parent
        initialItem: homeComp
        focus: true
        onCurrentItemChanged: if (currentItem) currentItem.forceActiveFocus()

        pushEnter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 180 } }
        pushExit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 180 } }
        popEnter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 180 } }
        popExit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 180 } }
    }

    Component { id: homeComp; Home {} }
    Component { id: detailsComp; Details {} }
    Component { id: searchComp; Search {} }
    Component { id: settingsComp; Settings {} }
    Component { id: folderComp; FolderPicker {} }
    Component { id: identifyComp; Identify {} }
    Component { id: playerComp; Player {} }

    ConfirmDialog { id: dialog }
    Toast { id: toastItem }

    // Mouse: the cursor hides after a moment of inactivity (it's mostly the
    // Deck trackpad), right-click or the mouse "back" button acts as Back.
    // The overlay sits on top but only takes right/back clicks; left clicks
    // and hover still reach the UI underneath.
    Item {
        anchors.fill: parent
        z: 10000
        HoverHandler {
            onPointChanged: cursorTimer.restart()
            cursorShape: cursorTimer.running ? Qt.ArrowCursor : Qt.BlankCursor
        }
        TapHandler {
            acceptedButtons: Qt.RightButton | Qt.BackButton
            onTapped: keyInjector.tap(Qt.Key_Escape)
        }
    }
    Timer { id: cursorTimer; interval: 2500 }

    function toggleFullScreen() {
        app.visibility = app.visibility === Window.FullScreen ? Window.Windowed : Window.FullScreen
    }
    Shortcut { sequences: ["F11"]; onActivated: app.toggleFullScreen() }
}
