import QtQuick

Rectangle {
    id: root
    property string kind: "neutral"
    property string text
    property bool shown: true

    readonly property bool isFavorite: kind === "favorite"
    height: Theme.chipH
    width: isFavorite ? height : Math.max(height, label.implicitWidth + 2 * Theme.pad(8))
    radius: height / 2
    color: kind === "current" || kind === "new" ? Theme.accent
         : isFavorite ? Theme.danger
         : Theme.panel(0.8)
    border.width: kind === "neutral" ? 1 : 0
    border.color: Theme.hairline

    visible: opacity > 0
    opacity: shown ? 1 : 0
    scale: shown || Theme.reduceMotion ? 1 : 0.6
    Fade on opacity { duration: root.shown ? Theme.dur.enterQuick : Theme.dur.exitQuick }
    Behavior on scale { NumberAnimation { duration: Theme.dur.enterQuick; easing.type: Easing.OutCubic } }

    CapText {
        id: label
        visible: !root.isFavorite
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
        text: root.text
        color: root.kind === "current" || root.kind === "new" ? Theme.accentText : Theme.text
        role: "caption"
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }
    // 14 in 22 keeps the heart on whole pixels.
    Loader {
        active: root.isFavorite && root.visible
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        sourceComponent: Icon { name: "heart"; size: Math.round(Theme.px(14)); color: "white" }
    }
}
