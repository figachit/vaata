import QtQuick

// Full-screen backdrop of the immersive list (Home) and the title page, for the focused title. Titles without fanart get an aurora in their card colour. Two layers cross-fade so focus moves do not flash.
Item {
    id: root
    property var card: null
    property bool dimmed: false     // darker while browsing the grid
    property real dimLevel: 0.88    // how dark `dimmed` is
    // Shade the left side, where Home's title and text sit over the art.
    // The title page keeps its text at the bottom and turns this off.
    property bool sideShade: true


    // Focus direction (+1 forward, -1 back): the new picture comes in from that side, so going back plays the change in reverse.
    property int direction: 1

    // The new picture is on screen (or 300 ms passed without it): Home
    // hands its title text over at this moment, so words and picture change
    // together.
    signal arrived(var card)
    property var pending: null
    function announce() {
        if (pending === null) return
        let c = pending
        pending = null
        arriveTimer.stop()
        arrived(c)
    }
    Timer { id: arriveTimer; interval: 300; onTriggered: root.announce() }

    property bool flip: false
    // The first backdrop of a page appears at once (it's usually the image
    // the previous page already showed); later changes cross-fade.
    property bool animated: false
    // The next change is a cut, as the first one is: no wait, fade or settle
    // (Home leaving the grid, under the dim).
    function cutNext() {
        swapTimer.stop()
        animated = false
        // Back to animated changes after this one (or right away, if the
        // card turns out not to change).
        Qt.callLater(function() { root.animated = true })
    }
    // Shows the card's picture: after the timer, or at once for a cut.
    function swap() {
        let c = root.card
        root.pending = c
        const src = c ? (c.fanart || c.still || "") : ""
        // Also when there is a picture: the aurora stands in if it fails to load.
        const tint = c ? Theme.tint(c.title || "") : "transparent"
        const front = root.flip ? b : a
        if (front.src === src && Qt.colorEqual(front.tint, tint)) { root.announce(); return }
        const back = root.flip ? a : b
        back.tint = tint
        back.src = src
        root.flip = !root.flip
        arriveTimer.restart()
        if (back.shown) root.announce()
    }
    onCardChanged: {
        if (!animated && card) {
            root.swap()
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
        onTriggered: root.swap()
    }

    component Layer: Item {
        id: heroLayer
        property string src
        property color tint: "transparent"
        property bool front: false
        readonly property bool aurora: tint.a > 0 && (src === "" || img.status === Image.Error)
        readonly property bool shown: front && (aurora || img.status === Image.Ready)
        anchors.fill: parent
        opacity: shown ? 1 : 0
        Behavior on opacity { enabled: root.animated; NumberAnimation { duration: Theme.beatIn; easing.type: Easing.InOutSine } }

        // Settle: the new picture arrives at 103% and eases to rest 1.5% toward the side focus moved to, like a camera stopping. The old one eases 1% the other way. Reduce motion: a plain cross-fade.
        property real zoom: 1
        property real shift: 0
        transform: [
            Scale { origin.x: heroLayer.width / 2; origin.y: heroLayer.height / 2; xScale: heroLayer.zoom; yScale: heroLayer.zoom },
            Translate { x: heroLayer.shift * heroLayer.width }
        ]
        ParallelAnimation {
            id: settleIn
            NumberAnimation { target: heroLayer; property: "zoom"; from: 1.03; to: 1; duration: Theme.beatSettle; easing.type: Theme.enterEasing }
            NumberAnimation { target: heroLayer; property: "shift"; to: 0; duration: Theme.beatSettle; easing.type: Theme.enterEasing }
        }
        NumberAnimation {
            id: leave
            target: heroLayer; property: "shift"; duration: Theme.beatIn; easing.type: Easing.InOutSine
        }
        onShownChanged: {
            // Either animation may still be running, also when this change is a cut
            // (animated is off): a leave left running would carry on to its end,
            // and the picture would stay shifted, with a gap at one side.
            leave.stop()
            settleIn.stop()
            if (shown) {
                root.announce()
                if (!root.animated || Theme.reduceMotion) { zoom = 1; shift = 0; return }
                shift = 0.015 * root.direction
                settleIn.restart()
            } else if (root.animated && !Theme.reduceMotion) {
                leave.to = shift - 0.01 * root.direction
                leave.restart()
            }
        }
        Image {
            id: img
            anchors.fill: parent
            source: heroLayer.src
            fillMode: Image.PreserveAspectCrop
            // Cropped from the top right, so the subject stays clear of the text on the left (Android TV's immersive list).
            horizontalAlignment: Image.AlignRight
            verticalAlignment: Image.AlignTop
            asynchronous: true
            // Decode at screen size: sharp on a 4K TV, light on the Deck.
            sourceSize.width: Math.max(1280, root.width * Screen.devicePixelRatio)
        }
        // Made only when shown: about 50 items, and most titles have art.
        Loader {
            anchors.fill: parent
            active: heroLayer.aurora && heroLayer.opacity > 0
            sourceComponent: Aurora { base: heroLayer.tint }
        }
    }
    Layer { id: a; front: !root.flip }
    Layer { id: b; front: root.flip }

    // Dark at the left and bottom, where Home's title and text sit. The top is not shaded.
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
