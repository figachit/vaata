import QtQuick

Item {
    id: root
    property var card: null
    property bool dimmed: false
    property real dimLevel: 0.88
    property bool sideShade: true
    property bool bottomShade: true


    property int direction: 1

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

    readonly property int decodeWidth: Math.max(1280, root.width * Screen.devicePixelRatio)
    // The same source, width and fill as a layer's picture, or the pixmap cache misses.
    property var ahead: []
    Item {
        visible: false
        Repeater {
            model: root.ahead
            Image {   // never on screen
                required property string modelData
                source: modelData
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: root.decodeWidth
                onStatusChanged: if (status === Image.Ready) ArtKeeper.keep(source, root.decodeWidth, -1, fillMode)
            }
        }
    }

    property bool flip: false
    property bool animated: false
    function cutNext() {
        swapTimer.stop()
        animated = false
        // Also if the card turns out not to change.
        Qt.callLater(function() { root.animated = true })
    }
    function swap() {
        let c = root.card
        root.pending = c
        const src = c ? (c.fanart || c.still || "") : ""
        // The dot screen stands in if the picture fails to load.
        const tint = c ? Theme.tint(c.title || "") : "transparent"
        // Set to None (none & 2): no stand-in.
        const alts = c && !((c.none || 0) & 2) ? [c.poster || "", c.frame || ""] : []
        const waiting = !!c && c.framePending === true
        const front = root.flip ? b : a
        // Stand-ins count only while there is no backdrop: a new address of the cover is no change.
        const sameStandIns = !front.noBackdrop || (front.alts.join("|") === alts.join("|") && front.waiting === waiting)
        if (front.src === src && sameStandIns && Qt.colorEqual(front.tint, tint)) { root.announce(); return }
        const back = root.flip ? a : b
        back.tint = tint
        back.alts = alts
        back.waiting = waiting
        back.frameItem = c && c.frameItem ? c.frameItem : 0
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
    // After a rest: holding the D-pad must not start a fade for every tile.
    Timer {
        id: swapTimer
        interval: 180
        onTriggered: root.swap()
    }

    component Layer: Item {
        id: heroLayer
        property string src
        property color tint: "transparent"
        property var alts: []
        property bool waiting: false
        property int frameItem: 0
        property bool front: false
        readonly property bool noBackdrop: src === "" || img.status === Image.Error
        readonly property bool loading: noBackdrop && soft.exhausted && waiting
        readonly property bool dotScreen: tint.a > 0 && noBackdrop && soft.exhausted && !waiting
        readonly property bool shown: front && (dotScreen || loading || img.shown || (noBackdrop && soft.ready))
        onLoadingChanged: if (loading && front && frameItem > 0) library.requestFrame(frameItem)
        onFrontChanged: if (loading && front && frameItem > 0) library.requestFrame(frameItem)
        anchors.fill: parent
        opacity: shown ? 1 : 0
        Fade on opacity { enabled: root.animated; duration: Theme.beatIn; easing: Easing.InOutSine }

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
            // One may still run: it would leave the picture shifted, with a gap at one side.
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
        Picture {
            id: img
            failedLook: false
            anchors.fill: parent
            source: heroLayer.src
            fillMode: Image.PreserveAspectCrop
            // From the top right, so the subject stays clear of the text.
            horizontalAlignment: Image.AlignRight
            verticalAlignment: Image.AlignTop
            decodeWidth: root.decodeWidth
        }
        SoftArt {
            id: soft
            anchors.fill: parent
            sources: heroLayer.noBackdrop ? heroLayer.alts : []
            visible: heroLayer.noBackdrop
        }
        Rectangle { anchors.fill: parent; color: Theme.surface; visible: heroLayer.loading }
        // Made only when shown: about 50 items, and most titles have art.
        Loader {
            anchors.fill: parent
            active: heroLayer.dotScreen && heroLayer.opacity > 0
            sourceComponent: DotScreen { style: settings.emptyStyle }
        }
    }
    Layer { id: a; front: !root.flip }
    Layer { id: b; front: root.flip }

    Scrim {
        anchors.fill: parent
        visible: root.sideShade
        horizontal: true
        from: 0.85
        end: 0.9
    }
    Scrim {
        anchors.fill: parent
        visible: root.bottomShade
        from: 0
        to: 1
        start: 0.45
    }
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
        opacity: root.dimmed ? root.dimLevel : 0
        Fade on opacity { duration: Theme.dur.fadeSlow }
    }
}
