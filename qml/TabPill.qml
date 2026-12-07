import QtQuick

// A tab in a row of pills (Home's categories, a show's seasons): the
// selected tab fills in, and lights up while its row has focus. `count`
// follows the name: as dim text, or (chip) in a small chip of its own, so
// "Season 1" and "22" don't read as one name.
Rectangle {
    id: pill
    property string label
    property string count: ""
    property int news: 0              // new episodes in this tab: the count chip turns the accent colour
    property bool sel: false
    property bool lit: false
    property bool selFill: true       // the selected tab fills in (Home's: only while browsing)
    property bool hovered: false
    property bool pressedLook: false
    property bool caps: false
    property bool chip: false
    property int fontSize: Theme.fontBody
    property int padding: Theme.pad(28)

    height: Theme.lineBody + 2 * Theme.pad(10)
    width: row.implicitWidth + padding
    radius: height / 2
    color: lit ? Theme.text : sel && selFill ? Theme.fillSelected : hovered ? Theme.fillControl : "transparent"
    Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
    scale: pressedLook ? 0.96 : 1
    Behavior on scale { NumberAnimation { duration: Theme.move(100); easing.type: Easing.OutCubic } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.pad(8)
        CapText {
            id: name
            anchors.verticalCenter: parent.verticalCenter
            text: pill.label
            color: pill.lit ? Theme.bg : pill.sel || pill.hovered ? Theme.text : Theme.textDim
            Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
            font.family: Theme.font
            font.pixelSize: pill.fontSize
            font.weight: pill.caps ? Font.Bold : Font.DemiBold
            font.capitalization: pill.caps ? Font.AllUppercase : Font.MixedCase
            font.letterSpacing: pill.caps ? Theme.capsSpacing : 0
        }
        CapText {
            visible: !pill.chip && pill.count !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: pill.count
            color: pill.lit ? Theme.inkOnLight : Theme.textFaint   // 5.5:1 on the lit pill
            Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
            font.family: Theme.font
            font.pixelSize: pill.fontSize
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Rectangle {
            visible: pill.chip && pill.count !== ""
            anchors.verticalCenter: parent.verticalCenter
            height: Theme.chipH
            width: Math.max(height, chipText.implicitWidth + 2 * Theme.pad(8))
            radius: height / 2
            // Solid and the opposite of its surroundings, so the number reads over any backdrop: grey at rest, white on
            // the selected tab, dark on the lit (white) one. With new episodes: the accent, whatever the tab's state.
            color: pill.news > 0 ? Theme.accent : pill.lit ? Theme.bg : pill.sel ? Theme.text : Theme.textDim
            Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
            CapText {
                id: chipText
                anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
                text: pill.count
                color: pill.news > 0 ? Theme.accentText : pill.lit ? Theme.text : Theme.bg   // 8.5:1 or better on each chip
                Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }
}
