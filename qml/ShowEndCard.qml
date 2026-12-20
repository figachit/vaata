import QtQuick

// The end of a show's last episode (see Player.finish()): its logo, that
// it was the last episode, and the way back.
Item {
    id: endCard
    property var playback   // the Player: finished, info, exit()
    anchors.fill: parent
    z: 5
    visible: opacity > 0
    opacity: endCard.playback.finished ? 1 : 0
    Fade on opacity { duration: Theme.dur.fadeSlow }
    // Dims the final frame.
    Rectangle { anchors.fill: parent; color: "#B3000000" }
    MouseArea { anchors.fill: parent; enabled: endCard.playback.finished; onClicked: endCard.playback.exit() }
    Column {
        anchors.centerIn: parent
        width: Math.min(Math.round(parent.width * 0.6), Theme.px(640))
        spacing: Theme.gap(20)
        // The logo settles in, a little slower than routine motion: this
        // happens once per show.
        transform: Translate {
            y: endCard.playback.finished ? 0 : Theme.px(16)
            Behavior on y { NumberAnimation { duration: Theme.move(Theme.dur.entrance); easing.type: Theme.enterEasing } }
        }
        TitleLogo {
            width: parent.width
            maxLogoWidth: width
            maxLogoHeight: Theme.px(180)
            centered: true
            title: endCard.playback.info.title || ""
            logo: endCard.playback.info.logo || ""
        }
        Label {
            role: "title"
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: qsTr("That was the last episode.")
        }
        Label {
            role: "body"
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: (endCard.playback.info.code || "") + (endCard.playback.info.episodeTitle ? " · " + endCard.playback.info.episodeTitle : "")
            color: Theme.textDim
            elide: Text.ElideRight
        }
        Button {
            anchors.horizontalCenter: parent.horizontalCenter
            tone: "accent"
            hint: "A"
            hintOnDemand: true
            text: qsTr("Back to the series")
            selected: endCard.playback.finished      // drawn focused; the player handles the keys
            onActivated: endCard.playback.exit()
        }
    }
}
