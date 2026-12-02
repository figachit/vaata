import QtQuick

// A tab in a row of pills (Home's categories, a show's seasons): the
// selected tab fills in, and lights up while its row has focus. `count`
// follows the name: as dim text, or (chip) in a small chip of its own, so
// "Season 1" and "22" don't read as one name.
Rectangle {
    id: pill
    property string label
    property string count: ""
    property int news: 0              // new episodes in this tab: an amber "+2" end cap on the count chip (a chip of its own without one)
    property bool sel: false
    property bool lit: false
    property bool selFill: true       // the selected tab fills in (Home's: only while browsing)
    property bool hovered: false
    property bool pressedLook: false
    property bool caps: false
    property bool chip: false
    property int fontSize: Theme.fontBody
    property int padding: Theme.pad(28)
    // News ends the count chip in amber, so a tab shows one chip, not two.
    readonly property bool capped: chip && count !== "" && news > 0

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
        // With no count chip to join, the news is a chip of its own.
        Badge {
            kind: "new"
            text: "+" + pill.news
            shown: pill.news > 0 && !pill.capped
            visible: opacity > 0 && shown   // takes no room otherwise
            anchors.verticalCenter: parent.verticalCenter
        }
        Rectangle {
            visible: pill.chip && pill.count !== ""
            anchors.verticalCenter: parent.verticalCenter
            height: Theme.chipH
            width: capped ? capEnd.x + capEnd.width : Math.max(height, chipText.implicitWidth + 2 * Theme.pad(8))
            radius: height / 2
            // Solid and the opposite of its surroundings, so the number reads over any backdrop: grey at rest, white on
            // the selected tab, dark on the lit (white) one.
            color: pill.lit ? Theme.bg : pill.sel ? Theme.text : Theme.textDim
            Behavior on color { ColorAnimation { duration: Theme.anim } }
            // The amber end cap: square where it meets the count, round at the chip's end.
            Rectangle {
                id: capEnd
                visible: pill.capped
                x: chipText.x + chipText.implicitWidth + Theme.pad(6)
                width: capText.implicitWidth + Theme.pad(6) + Theme.pad(8)
                height: parent.height
                radius: height / 2
                color: Theme.accent
                Rectangle { width: parent.radius; height: parent.height; color: parent.color }
                CapText {
                    id: capText
                    x: Theme.pad(6)
                    anchors.verticalCenter: parent.verticalCenter
                    text: "+" + pill.news
                    color: Theme.accentText
                    font.family: Theme.font
                    font.pixelSize: Theme.fontCaption
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
            CapText {
                id: chipText
                x: pill.capped ? Theme.pad(8) : Math.round((parent.width - width) / 2)
                anchors.verticalCenter: parent.verticalCenter
                text: pill.count
                color: pill.lit ? Theme.text : Theme.bg   // 8.5:1 or better on each chip
                Behavior on color { ColorAnimation { duration: Theme.anim } }
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }
}
