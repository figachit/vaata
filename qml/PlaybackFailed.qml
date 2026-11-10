import QtQuick

// Playback failed: a card that says why (the drive is away, the file moved,
// or it won't play), with Try again (or Rescan) and Back. It stays until you
// choose: no timer closes the player under you.
Item {
    id: failView
    property var playback   // the Player: failure, failedDrive, info, load(), exit()
    function focusCard() { failCard.forceActiveFocus() }
    anchors.fill: parent
    z: 6
    visible: failView.playback.failure !== ""
    // "No signal": the test card, dimmed enough that the card's text and
    // buttons stay clear on it.
    TestCard { anchors.fill: parent }
    Rectangle { anchors.fill: parent; color: "#B3000000" }
    MouseArea { anchors.fill: parent }
    EmptyState {
        id: failCard
        anchors.centerIn: parent
        error: true
        art: failView.playback.failure === "drive" ? "drive" : failView.playback.failure === "missing" ? "file" : "film"
        title: failView.playback.failure === "drive" ? qsTr("%1 isn't connected").arg(failView.playback.failedDrive || qsTr("The drive"))
             : failView.playback.failure === "missing" ? qsTr("This file was moved or renamed")
             : qsTr("Couldn't play this file")
        message: failView.playback.failure === "drive" ? qsTr("Plug the drive back in, then try again. Your place is saved.")
               : failView.playback.failure === "missing" ? qsTr("Rescan the library to find it again.") + "\n" + (failView.playback.info.path || "")
               : qsTr("It may be damaged, or in a format that can't be played.")
        actionText: failView.playback.failure === "missing" ? qsTr("Rescan library") : qsTr("Try again")
        secondaryText: qsTr("Back")
        onAction: {
            if (failView.playback.failure === "missing") { library.rescan(); app.toast(qsTr("Rescanning the library…")); failView.playback.exit() }
            else failView.playback.load(failView.playback.itemId, library.playInfo(failView.playback.itemId).position || 0)
        }
        onSecondary: failView.playback.exit()
    }
}
