import QtQuick

// Full-screen backdrop for the focused title (Steam Big Picture style).
// Uses the fanart; titles without one get an aurora in their card colour.
// Cross-fades between two layers so focus moves don't flash.
Item {
    id: root
    property var card: null
    property bool dimmed: false     // darker while browsing the grid
    // Shade the left side, where Home's title and text sit over the art.
    // The title page keeps its text at the bottom and turns this off.
    property bool sideShade: true

    property bool flip: false
    // The first backdrop of a page appears at once (it's usually the image
    // the previous page already showed); later changes cross-fade.
    property bool animated: false
    onCardChanged: {
        if (!animated && card) {
            swapTimer.triggered()
            Qt.callLater(function() { root.animated = true })
        } else {
            swapTimer.restart()
        }
    }
    Timer {
        id: swapTimer
        interval: 140
        onTriggered: {
            var c = root.card
            var src = c ? (c.fanart || c.still || "") : ""
            // Also when there is a picture: the aurora stands in if it fails to load.
            var tint = c ? Theme.tint(c.title || "") : "transparent"
            var front = root.flip ? b : a
            if (front.src === src && Qt.colorEqual(front.tint, tint)) return
            var back = root.flip ? a : b
            back.tint = tint
            back.src = src
            root.flip = !root.flip
        }
    }

    component Layer: Item {
        id: layer
        property string src
        property color tint: "transparent"
        property bool front: false
        readonly property bool aurora: tint.a > 0 && (src === "" || img.status === Image.Error)
        anchors.fill: parent
        opacity: front && (aurora || img.status === Image.Ready) ? 1 : 0
        Behavior on opacity { enabled: root.animated; NumberAnimation { duration: 500 } }
        Image {
            id: img
            anchors.fill: parent
            source: layer.src
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            // Decode at screen size: sharp on a 4K TV, light on the Deck.
            sourceSize.width: Math.max(1280, root.width * Screen.devicePixelRatio)
        }
        Aurora {
            anchors.fill: parent
            visible: layer.aurora && layer.opacity > 0
            base: layer.tint
        }
    }
    Layer { id: a; front: !root.flip }
    Layer { id: b; front: root.flip }

    // Keep text and tiles readable: dark at the left and bottom. (Nothing
    // sits at the top any more, so the top isn't shaded.)
    Rectangle {
        anchors.fill: parent
        visible: root.sideShade
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.85) }
            GradientStop { position: 0.55; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.25) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.5; color: "transparent" }
            GradientStop { position: 1.0; color: Theme.bg }
        }
    }
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
        opacity: root.dimmed ? 0.88 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }
}
