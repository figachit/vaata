import QtQuick

// The volume level (app.volume, app.muted), shown briefly after a change.
Rectangle {
    width: volRow.width + Theme.px(32)
    height: Theme.controlH + Theme.pad(4)
    radius: height / 2
    color: "#CC161A21"
    Row {
        id: volRow
        anchors.centerIn: parent
        spacing: Theme.pad(12)
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            name: app.muted || app.volume <= 0 ? "mute" : app.volume < 50 ? "volumeLow" : "volume"
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.px(160); height: Theme.px(6); radius: height / 2
            color: Theme.track
            Rectangle {
                width: parent.width * (app.muted ? 0 : Math.min(1, app.volume / Theme.maxVolume))
                height: parent.height; radius: height / 2
                color: Theme.accent
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: app.muted ? qsTr("Muted") : Math.round(app.volume) + "%"
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            font.features: { "tnum": 1 }
        }
    }
}
