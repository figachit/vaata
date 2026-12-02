import QtQuick
import QtQuick.Templates as T

// What a hold does, said in a small pill under the pointer once it has rested on something (a poster, a tab): "Hold for
// menu". `over` is whether the pointer is on that item (its MouseArea's containsMouse). Only while the mouse is in use, and
// it goes when the pointer moves, leaves or presses, or a key is used. The pill is a popup, so a grid's clip does not cut
// it, and it is made only while it shows (there is one of these on every poster). It takes no room.
//
// The pointer comes from KeyInjector (the same moves that drive hover looks everywhere else) and `over` from the item's own
// hover, not from a pointer handler of its own: those are what the rest of the app relies on.
Item {
    id: root
    required property Item target
    property bool over: false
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
    // The pointer is on the item (a tap on the Deck leaves Qt's hover on: ask where it really is) and the mouse is in use.
    readonly property bool armed: root.text !== "" && root.over && keyInjector.mouseActive && app.hoverAt(root.target)
    onArmedChanged: {
        rested = false
        if (armed) timer.restart(); else timer.stop()
    }

    property point last: Qt.point(-100, -100)
    Connections {
        target: keyInjector
        // A move starts the rest again, and takes the pill away. (Only real moves: Qt also reports the pointer again when
        // the pill itself opens.)
        function onPointerMoved(pos) {
            if (Math.abs(pos.x - root.last.x) + Math.abs(pos.y - root.last.y) < 3) return
            root.last = pos
            root.at = root.target.mapFromItem(null, pos.x, pos.y)
            root.rested = false
            if (root.armed) timer.restart()
        }
        function onPointerPressed() { root.rested = false; timer.stop() }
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
