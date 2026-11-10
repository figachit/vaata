import QtQuick

// A badge on a tile. One size and shape everywhere (22 px pill, 12 px
// semi-bold, even-width digits), four kinds:
//   "current"   amber, dark text: this is the one in use (Now, In use)
//   "new"       the same amber, for what arrived since you last looked (New);
//               the word says which of the two it is
//   "favorite"  red circle with a white heart
//   "neutral"   dark with a hairline edge, white text: information (an
//               watched of all episodes, an image's size)
// Placement is the tile's: state at the top right (the heart always in the
// very corner, others to its left), facts at the bottom right, never the top
// left. `shown` pops it in and fades it out.
Rectangle {
    id: root
    property string kind: "neutral"
    property string text
    property bool shown: true

    readonly property bool isFavorite: kind === "favorite"
    height: Theme.px(22)
    width: isFavorite ? height : Math.max(height, label.implicitWidth + Theme.px(16))
    radius: height / 2
    color: kind === "current" || kind === "new" ? Theme.accent
         : isFavorite ? Theme.danger
         : Theme.panel(0.8)
    border.width: kind === "neutral" ? 1 : 0
    border.color: Theme.hairline

    visible: opacity > 0
    opacity: shown ? 1 : 0
    scale: shown || Theme.reduceMotion ? 1 : 0.6
    Behavior on opacity { NumberAnimation { duration: root.shown ? 150 : 100 } }
    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

    Text {
        id: label
        visible: !root.isFavorite
        anchors.centerIn: parent
        text: root.text
        color: root.kind === "current" || root.kind === "new" ? Theme.accentText : Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontCaption
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }
    // 14 in 22: an even gap (4 px a side) keeps the heart on whole pixels;
    // 13 left it half a pixel off and small. One pixel lower than the
    // middle: its weight is in the lobes, and the thin tip reads lighter.
    // Only a shown favourite makes its heart: every cover has a hidden one.
    Loader {
        active: root.isFavorite && root.visible
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2 + Theme.px(1))
        sourceComponent: Icon { name: "heart"; size: Math.round(Theme.px(14)); color: "white" }
    }
}
