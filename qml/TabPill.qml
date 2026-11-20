import QtQuick

// A tab in a row of pills (Home's categories, a show's seasons): the
// selected tab fills in, and lights up while its row has focus. `count`
// follows the name: as dim text, or (chip) in a small chip of its own, so
// "Season 1" and "22" don't read as one name.
Rectangle {
    id: pill
    property string label
    property string count: ""
    property int news: 0              // new episodes in this tab: an amber "+2" chip before the count
    property bool sel: false
    property bool lit: false
    property bool selFill: true       // the selected tab fills in (Home's: only while browsing)
    property bool hovered: false
    property bool pressedLook: false
    property bool caps: false
    property bool chip: false
    property bool countAccent: false  // a filter is on: the number reads "shown/total", and the chip takes the accent while the tab is lit
    property int fontSize: Theme.fontBody
    property int padding: Theme.pad(28)

    height: Theme.lineBody + 2 * Theme.pad(10)
    width: row.implicitWidth + padding
    radius: height / 2
    color: lit ? Theme.text : sel && selFill ? Theme.fillSelected : hovered ? Theme.fillControl : "transparent"
    Behavior on color { ColorAnimation { duration: Theme.anim } }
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
            Behavior on color { ColorAnimation { duration: Theme.anim } }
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
            Behavior on color { ColorAnimation { duration: Theme.anim } }
            font.family: Theme.font
            font.pixelSize: pill.fontSize
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Badge {
            kind: "new"
            text: "+" + pill.news
            shown: pill.news > 0
            visible: opacity > 0 && pill.news > 0   // takes no room otherwise
            anchors.verticalCenter: parent.verticalCenter
        }
        Rectangle {
            visible: pill.chip && pill.count !== ""
            anchors.verticalCenter: parent.verticalCenter
            height: Theme.chipH
            width: Math.max(height, chipText.implicitWidth + 2 * Theme.pad(8))
            radius: height / 2
            // Solid, so the number reads over any backdrop (a translucent
            // chip on a translucent tab vanished on light ones); on the lit
            // (white) tab, a shade of it.
            color: pill.countAccent && pill.lit ? Theme.accent : pill.lit ? Qt.rgba(0, 0, 0, 0.12) : Theme.surfaceHi
            Behavior on color { ColorAnimation { duration: Theme.anim } }
            CapText {
                id: chipText
                anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
                text: pill.count
                color: pill.countAccent && pill.lit ? Theme.accentText : pill.lit ? Qt.rgba(0, 0, 0, 0.7) : pill.sel ? Theme.text : Theme.textDim
                Behavior on color { ColorAnimation { duration: Theme.anim } }
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }
}
