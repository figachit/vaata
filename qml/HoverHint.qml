import QtQuick
import QtQuick.Templates as T

// What a hold does, said in a small pill under the pointer once it has rested on something (a poster, a tab): "Hold for
// menu". `target` is the item's hold area (a MouseArea with hoverEnabled), which says where the pointer is and whether
// it is over it. Only while the mouse is in use, and it goes when the pointer moves, leaves or presses, or a key is used.
// The pill is a popup, so a grid's clip does not cut it, and it is made only while it shows (there is one of these on
// every poster). It takes no room.
//
// It needs nothing but the hold area's own hover and the "mouse in use" flag: no pointer handler of its own, and not
// the cursor-hiding timer.
Item {
    id: root
    required property MouseArea target
    property string text
    property int restTime: 800
    readonly property bool shown: tip.item !== null
    readonly property real pillWidth: tip.item ? (tip.item as T.Popup).width : 0
    readonly property real pillHeight: tip.item ? (tip.item as T.Popup).height : 0
    width: 0
    height: 0

    property bool rested: false
    // Where the pointer last was, in the target's own coordinates.
    property point at: Qt.point(0, 0)
    readonly property bool armed: root.text !== "" && root.target.containsMouse && keyInjector.mouseActive
    onArmedChanged: {
        rested = false
        if (armed) timer.restart(); else timer.stop()
    }

    Connections {
        target: root.target
        ignoreUnknownSignals: true
        // A move starts the rest again, and takes the pill away. (Only real moves: Qt also reports the pointer again when
        // the pill itself opens.)
        function onPositionChanged(mouse) {
            if (Math.abs(mouse.x - root.at.x) + Math.abs(mouse.y - root.at.y) < 3) return
            root.at = Qt.point(mouse.x, mouse.y)
            root.rested = false
            if (root.armed) timer.restart()
        }
        function onPressed() { root.rested = false; timer.stop() }
    }
    Timer { id: timer; interval: root.restTime; onTriggered: root.rested = root.armed }

    Loader {
        id: tip
        active: root.rested
        sourceComponent: T.ToolTip {
            parent: root.target
            // Under and to the right of where the pointer rests, clear of the pointer itself.
            x: Math.round(root.at.x + Theme.px(8))
            y: Math.round(root.at.y + Theme.px(28))
            // A popup template has no size of its own: the pill is as big as its text, and keeps clear of the window's edge.
            implicitWidth: Math.ceil(contentItem.implicitWidth)
            implicitHeight: Math.ceil(contentItem.implicitHeight)
            margins: Theme.pad(8)
            visible: true
            closePolicy: T.Popup.NoAutoClose
            padding: 0
            text: root.text
            background: Rectangle {
                radius: height / 2
                color: Theme.glass
                border.width: 1
                border.color: Theme.hairline
            }
            contentItem: Text {
                text: root.text
                leftPadding: Theme.pad(12)
                rightPadding: Theme.pad(12)
                topPadding: Theme.pad(6)
                bottomPadding: Theme.pad(6)
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
            }
        }
    }
}
