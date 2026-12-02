import QtQuick
import QtQuick.Templates as T

// What a hold does, said in a small pill under the pointer once it has rested on `target` (a poster, a tab): "Hold for
// menu". Only while the mouse is in use, and it goes when the pointer moves, leaves or presses, or a key is used. The
// pill is a popup, so a grid's clip does not cut it, and it is made only while it shows (there is one of these on every
// poster). Declare it beside the item it describes; it takes no room.
Item {
    id: root
    required property Item target
    property string text
    property int restTime: 800
    readonly property bool shown: tip.item !== null
    readonly property real pillWidth: tip.item ? (tip.item as T.Popup).width : 0
    readonly property real pillHeight: tip.item ? (tip.item as T.Popup).height : 0
    width: 0
    height: 0

    property bool rested: false
    // The pointer is really in `target` (a tap on the Deck leaves Qt's hover on) and the mouse is the input in use.
    readonly property bool armed: root.text !== "" && hover.hovered && keyInjector.mouseActive && app.hoverAt(root.target)
    onArmedChanged: {
        rested = false
        if (armed) timer.restart(); else timer.stop()
    }

    HoverHandler {
        id: hover
        parent: root.target
        // A move starts the rest again, and takes the pill away. (Qt also reports the pointer again when the pill itself
        // opens, without it having moved: that is no move, or the pill would flicker.)
        property point last: Qt.point(-100, -100)
        onPointChanged: {
            const p = point.position
            if (Math.abs(p.x - last.x) + Math.abs(p.y - last.y) < 3) return
            last = p
            root.rested = false
            if (root.armed) timer.restart()
        }
    }
    Timer { id: timer; interval: root.restTime; onTriggered: root.rested = root.armed }
    Connections {
        target: keyInjector
        function onPointerPressed() { root.rested = false; timer.stop() }
    }

    Loader {
        id: tip
        active: root.rested
        sourceComponent: T.ToolTip {
            parent: root.target
            // Under and to the right of where the pointer rests, clear of the pointer itself.
            x: Math.round(hover.point.position.x + Theme.px(8))
            y: Math.round(hover.point.position.y + Theme.px(28))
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
