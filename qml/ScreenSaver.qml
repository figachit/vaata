import QtQuick
import QtQuick.Templates as T

// Nothing stays in one place for long: an OLED screen can burn in.
T.Popup {
    id: saver
    parent: T.Overlay.overlay
    z: 10000
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    padding: 0
    modal: true
    dim: false
    focus: false
    closePolicy: T.Popup.NoAutoClose
    background: null
    visible: keyInjector.asleep
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.dur.fadeSlow } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Theme.dur.exit } }

    contentItem: Loader { active: saver.visible; sourceComponent: slides }
    Component {
        id: slides
        Rectangle {
            id: show
            color: "black"
            readonly property var backdrops: library.screenSaverBackdrops(60)
            property int at: 0
            function backdrop(i) { return backdrops[i % backdrops.length] }
            MouseArea { anchors.fill: parent; hoverEnabled: true }
            Timer { interval: 12000; repeat: true; running: show.backdrops.length > 1; onTriggered: ++show.at }
            Loader {
                anchors.fill: parent
                active: show.backdrops.length > 0
                sourceComponent: ImmersiveBackdrop {
                    sideShade: false
                    bottomShade: false
                    card: ({ fanart: show.backdrop(show.at) })
                    ahead: [show.backdrop(show.at + 1)]
                }
            }
            Rectangle { anchors.fill: parent; color: "black"; opacity: 0.3 }
        }
    }
}
