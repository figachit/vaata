import QtQuick
import QtQuick.Effects

// A stand-in for missing artwork made from the title's other pictures: a cover from its backdrop, a backdrop from its cover, either from a frame of the video. Decoded tiny and scaled up smoothly, so it is blurred without a blur effect (cheap on the Deck), then enlarged and darkened a little.
Item {
    id: root
    // Tried in order: the next one when a picture won't load. Empty entries are skipped.
    property var sources: []
    property real radius: 0     // rounded corners, for a cover
    readonly property var usable: sources.filter(function(s) { return !!s })
    property int tried: 0
    readonly property bool ready: img.shown
    // Every picture failed, or there was none to try.
    readonly property bool exhausted: usable.length === 0 || (tried >= usable.length - 1 && img.status === Image.Error)
    readonly property string key: usable.join("|")
    // A new list starts over. If the first picture is the one that already failed, go on to the next at once: nothing reloads, so no status change would say so.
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
            failedLook: false   // a stand-in already: the next picture, then the owner's own look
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
