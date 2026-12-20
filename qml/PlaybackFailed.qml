import QtQuick

// Playback failed: a card that says why (the drive is away, the file moved,
// or it won't play), with Back and Try again (or Update library). It stays until you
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
        title: failView.playback.failure === "drive" ? qsTr("%1 isn't plugged in").arg(failView.playback.failedDrive || qsTr("The drive"))
             : failView.playback.failure === "missing" ? qsTr("Can't find this video")
             : qsTr("Couldn't play this video")
        message: failView.playback.failure === "drive" ? qsTr("Plug the drive back in, then try again.\nYour place is saved.")
               : failView.playback.failure === "missing" ? qsTr("Update your library to find it again.") + "\n" + (failView.playback.info.path || "")
               : qsTr("The file may be damaged or not supported.")
        actionText: failView.playback.failure === "missing" ? qsTr("Update library") : qsTr("Try again")
        secondaryText: qsTr("Back")
        onAction: {
            if (failView.playback.failure === "missing") { library.rescan(); app.toast(qsTr("Updating your library…")); failView.playback.exit() }
            else failView.playback.load(failView.playback.itemId, library.playInfo(failView.playback.itemId).position || 0)
        }
        onSecondary: failView.playback.exit()
    }
}
