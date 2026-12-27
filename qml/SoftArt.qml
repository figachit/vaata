import QtQuick
import QtQuick.Effects

// Decoded tiny and scaled up: blurred without an effect, cheap on the Deck.
Item {
    id: root
    property var sources: []
    property real radius: 0
    readonly property var usable: sources.filter(function(s) { return !!s })
    property int tried: 0
    readonly property bool ready: img.shown
    readonly property bool exhausted: usable.length === 0 || (tried >= usable.length - 1 && img.status === Image.Error)
    readonly property string key: usable.join("|")
    // The first picture may be the one that failed: nothing reloads, so go on now.
    onKeyChanged: tried = img.status === Image.Error && usable.length > 1 && img.source.toString() === usable[0] ? 1 : 0
    clip: true
    layer.enabled: radius > 0
    layer.effect: MultiEffect { maskEnabled: true; maskSource: corners }
    Rectangle { id: corners; anchors.fill: parent; radius: root.radius; visible: false; layer.enabled: true }
    Item {
        anchors.fill: parent
        opacity: root.ready ? 1 : 0
        Fade on opacity { duration: Theme.anim }
        Picture {
            id: img
            failedLook: false
            anchors.fill: parent
            source: root.usable[Math.min(root.tried, root.usable.length - 1)] || ""
            fillMode: Image.PreserveAspectCrop
            decodeWidth: 96
            smooth: true
            scale: 1.25
            onStatusChanged: if (status === Image.Error && root.tried < root.usable.length - 1) root.tried++
        }
        Rectangle { anchors.fill: parent; color: "black"; opacity: 0.2 }
    }
}
