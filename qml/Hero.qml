import QtQuick

// Full-screen backdrop for the focused title (Steam Big Picture style).
// Uses the fanart; titles without one get an aurora in their card colour.
// Cross-fades between two layers so focus moves don't flash.
Item {
    id: root
    property var card: null
    property bool dimmed: false     // darker while browsing the grid
    property real dimLevel: 0.88    // how dark `dimmed` is
    // Shade the left side, where Home's title and text sit over the art.
    // The title page keeps its text at the bottom and turns this off.
    property bool sideShade: true


    // The new picture is on screen (or 300 ms passed without it): Home
    // hands its title text over at this moment, so words and picture change
    // together.
    signal arrived(var card)
    property var pending: null
    function announce() {
        if (pending === null) return
        var c = pending
        pending = null
        arriveTimer.stop()
        arrived(c)
    }
    Timer { id: arriveTimer; interval: 300; onTriggered: root.announce() }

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
    // Waits until focus rests (a moment): stepping or holding the D-pad
    // across the row doesn't start a fade for every tile passed.
    Timer {
        id: swapTimer
        interval: 180
        onTriggered: {
            var c = root.card
            root.pending = c
            var src = c ? (c.fanart || c.still || "") : ""
            // Also when there is a picture: the aurora stands in if it fails to load.
            var tint = c ? Theme.tint(c.title || "") : "transparent"
            var front = root.flip ? b : a
            if (front.src === src && Qt.colorEqual(front.tint, tint)) { root.announce(); return }
            var back = root.flip ? a : b
            back.tint = tint
            back.src = src
            root.flip = !root.flip
            arriveTimer.restart()
            if (back.shown) root.announce()   // already loaded (cached)
        }
    }

    component Layer: Item {
        id: layer
        property string src
        property color tint: "transparent"
        property bool front: false
        readonly property bool aurora: tint.a > 0 && (src === "" || img.status === Image.Error)
        readonly property bool shown: front && (aurora || img.status === Image.Ready)
        anchors.fill: parent
        opacity: shown ? 1 : 0
        Behavior on opacity { enabled: root.animated; NumberAnimation { duration: 350 } }

        // Settle: the new picture arrives at 103% and eases to rest, like a
        // camera coming to a stop (a plain cross-fade with Reduce motion).
        property real zoom: 1
        transform: Scale { origin.x: layer.width / 2; origin.y: layer.height / 2; xScale: layer.zoom; yScale: layer.zoom }
        NumberAnimation {
            id: settleIn
            target: layer; property: "zoom"; from: 1.03; to: 1; duration: 600; easing.type: Easing.OutCubic
        }
        onShownChanged: {
            if (!shown) return
            root.announce()
            if (root.animated && !Theme.reduceMotion) settleIn.restart()
        }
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
    Scrim {
        anchors.fill: parent
        visible: root.sideShade
        horizontal: true
        from: 0.85
        end: 0.9
    }
    Scrim {
        anchors.fill: parent
        from: 0
        to: 1
        start: 0.45
    }
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
        opacity: root.dimmed ? root.dimLevel : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }
}
