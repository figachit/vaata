import QtQuick

// A TV test card (SMPTE colour bars) for the backdrop of "nothing to show"
// states: the old "no signal" picture says it at a glance and costs nothing
// to draw (plain rectangles, no animation). Dim it with a scrim where text
// sits on it. The colours are the broadcast standard's, so they are fixed
// here and don't follow the theme.
Item {
    id: card
    readonly property var bars: ["#C0C0C0", "#C0C000", "#00C0C0", "#00C000", "#C000C0", "#C00000", "#0000C0"]
    readonly property var strip: ["#0000C0", "#131313", "#C000C0", "#131313", "#00C0C0", "#131313", "#C0C0C0"]

    Row {
        width: parent.width
        height: parent.height * 0.67
        Repeater { model: card.bars; Rectangle { required property string modelData; width: card.width / card.bars.length; height: parent.height; color: modelData } }
    }
    Row {
        y: parent.height * 0.67
        width: parent.width
        height: parent.height * 0.08
        Repeater { model: card.strip; Rectangle { required property string modelData; width: card.width / card.strip.length; height: parent.height; color: modelData } }
    }
    Row {
        y: parent.height * 0.75
        width: parent.width
        height: parent.height * 0.25
        Rectangle { width: parent.width * 5 / 28; height: parent.height; color: "#00214C" }
        Rectangle { width: parent.width * 5 / 28; height: parent.height; color: "#FFFFFF" }
        Rectangle { width: parent.width * 5 / 28; height: parent.height; color: "#32006A" }
        Rectangle { width: parent.width * 13 / 28; height: parent.height; color: "#131313" }
    }
}
