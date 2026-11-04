import QtQuick
import QtQuick.Shapes

// 2:3 poster with focus ring, progress bar and watched badge. Falls back to a
// generated title card when there is no artwork.
Item {
    id: root
    property var card: ({})
    property bool focused: false
    property bool hovered: false
    // Hover looks only while the cursor shows and is really over this card
    // (see app.hoverAt).
    readonly property bool hoverShown: hovered && app.hoverAt(root)
    property bool landscape: false   // 16:9 episode stills
    property bool showLabel: true
    property bool showFavorite: true
    property bool showCount: true     // unwatched-episode count on show covers
    // A / Enter held on this card (HoldAction.down): a bar fills toward the
    // title menu, which opens when it is full. A tap releases before the
    // bar shows, so it doesn't flash on every press.
    property bool holding: false
    property bool pressed: false        // touch / mouse press, until the menu opens (the delegate's MouseArea)
    // Held by any means: the same bar and sink for A, a mouse button or a finger.
    readonly property bool held: holding || pressed
    property int holdTime: 550
    property real holdFill: 0
    // Released early, it is a tap and the title opens over the card; a press
    // that turned into a scroll should just scroll. Either way the outline
    // simply goes, with no animation of its own.
    onHeldChanged: {
        if (held) holdAnim.restart()
        else { holdAnim.stop(); holdFill = 0 }
    }
    SequentialAnimation {
        id: holdAnim
        PauseAnimation { duration: 150 }
        NumberAnimation { target: root; property: "holdFill"; from: 0; to: 1; duration: root.holdTime - 150 }
    }
    // Settings → Fade watched: watched titles/episodes are dimmed (instead of
    // the ✓ badge) until focused or hovered.
    readonly property bool fadeWatched: settings.fadeWatched
    readonly property bool showWatched: !fadeWatched
    // Dimmed with a dark layer over the art (not transparency, which would
    // let the backdrop show through the cover).
    property bool fadeWhenWatched: true   // off on the title page's big cover
    readonly property bool dimmed: fadeWhenWatched && fadeWatched && card.watched === true && !focused && !hoverShown

    property real artWidth: landscape ? Theme.px(240) : Theme.px(150)
    property real artHeight: landscape ? Theme.px(135) : Theme.px(225)
    readonly property string art: landscape ? (card.still || card.fanart || "") : (card.poster || "")

    width: artWidth
    height: artHeight + (showLabel ? Theme.px(48) : 0)

    Item {
        id: frame
        width: root.artWidth
        height: root.artHeight
        // Grow by about the same number of pixels whatever the tile width:
        // 5 px a side, so with the 3 px ring it stays clear of the title
        // 12 px below.
        readonly property real grow: Theme.px(10) / Math.max(1, root.artWidth)
        // Held: sinks back a little over the hold, like a button being pressed.
        scale: root.held && !Theme.reduceMotion ? 1 + grow * 0.3
             : root.focused ? 1 + grow : root.hoverShown ? 1 + grow / 2 : 1.0
        z: root.focused || root.hoverShown ? 2 : 0
        transformOrigin: Item.Center
        Behavior on scale {
            NumberAnimation { duration: Theme.move(root.held ? root.holdTime : Theme.anim); easing.type: Easing.OutCubic }
        }

        Rectangle {
            id: placeholder
            anchors.fill: parent
            radius: Theme.radius
            color: Theme.tint(root.card.title || "")
            visible: img.status !== Image.Ready
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.lighter(placeholder.color, 1.35) }
                GradientStop { position: 1; color: placeholder.color }
            }
            Text {
                anchors.fill: parent
                anchors.margins: Theme.px(12)
                text: (root.landscape ? root.card.episodeTitle : "") || root.card.title || ""
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: root.landscape ? Theme.fontBody : Theme.px(18)
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
        }

        Image {
            id: img
            anchors.fill: parent
            source: root.art
            sourceSize.width: root.artWidth * 1.15
            asynchronous: true
            cache: true
            fillMode: Image.PreserveAspectCrop
        }

        Rectangle {
            anchors.fill: parent
            // Same corners as what's under it: artwork is square, the
            // placeholder card rounded (else bright corners peek out).
            radius: img.status === Image.Ready ? 0 : Theme.radius
            color: Theme.bg
            opacity: root.dimmed ? 0.65 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.anim } }
        }

        // Progress
        Rectangle {
            visible: (root.card.progress || 0) > 0
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.px(8) }
            height: Theme.px(4)
            radius: height / 2
            color: Theme.track
            Rectangle {
                width: parent.width * Math.min(1, root.card.progress || 0)
                height: parent.height
                radius: height / 2
                color: Theme.accent
            }
        }

        // Watched badge
        Rectangle {
            // Badges pop in when the state changes and simply fade out.
            id: watchedBadge
            readonly property bool shown: root.card.watched === true && root.showWatched
            visible: opacity > 0
            opacity: shown ? 1 : 0
            scale: shown || Theme.reduceMotion ? 1 : 0.6
            Behavior on opacity { NumberAnimation { duration: watchedBadge.shown ? 150 : 100 } }
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            anchors { top: parent.top; right: parent.right; margins: Theme.px(6) }
            width: Theme.px(24); height: width; radius: width / 2
            color: Theme.good
            Text { anchors.centerIn: parent; text: "✓"; color: "white"; font.pixelSize: Theme.px(14); font.bold: true }
        }
        // Unwatched episode count for shows
        Rectangle {
            id: countBadge
            readonly property bool shown: root.showCount && root.card.type === "show" && (root.card.unwatched || 0) > 0 && !root.card.watched
            visible: opacity > 0
            opacity: shown ? 1 : 0
            scale: shown || Theme.reduceMotion ? 1 : 0.6
            Behavior on opacity { NumberAnimation { duration: countBadge.shown ? 150 : 100 } }
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            anchors { top: parent.top; right: parent.right; margins: Theme.px(6) }
            width: Math.max(height, countText.implicitWidth + Theme.px(10)); height: Theme.px(22); radius: height / 2
            color: Theme.accent
            Text { id: countText; anchors.centerIn: parent; text: root.card.unwatched || ""; color: Theme.accentText; font.pixelSize: Theme.fontCaption; font.bold: true }
        }
        // Favourite
        Text {
            // Episodes show their own favorite, not the show's.
            id: favBadge
            readonly property bool shown: root.showFavorite && (root.card.type === "episode" ? root.card.episodeFavorite === true : root.card.favorite === true)
            visible: opacity > 0
            opacity: shown ? 1 : 0
            scale: shown || Theme.reduceMotion ? 1 : 0.6
            Behavior on opacity { NumberAnimation { duration: favBadge.shown ? 150 : 100 } }
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            anchors { top: parent.top; left: parent.left; margins: Theme.px(8) }
            text: "♥"
            color: Theme.danger
            font.pixelSize: Theme.px(18)
            style: Text.Outline; styleColor: "#80000000"
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -Theme.px(3)
            radius: Theme.radius + Theme.px(3)
            color: "transparent"
            border.width: Theme.px(3)
            border.color: Theme.text
            opacity: root.focused ? 1 : root.hoverShown ? 0.5 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.anim } }
        }

        // Hold progress: the accent draws itself around the cover on the
        // focus ring's line, from the bottom-left corner up the left side and
        // round, and is complete when the title menu opens.
        Shape {
            id: holdRing
            visible: root.holdFill > 0
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            // The ring's centre line: 1.5 px outside the art, radius to match.
            readonly property real o: Theme.px(3) / 2
            readonly property real r: Theme.radius + o
            readonly property real x0: -o
            readonly property real y0: -o
            readonly property real x1: width + o
            readonly property real y1: height + o
            ShapePath {
                strokeColor: Theme.accent
                strokeWidth: Theme.px(3)
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                trim.end: root.holdFill
                startX: holdRing.x0; startY: holdRing.y1 - holdRing.r
                PathLine { x: holdRing.x0; y: holdRing.y0 + holdRing.r }
                PathArc { x: holdRing.x0 + holdRing.r; y: holdRing.y0; radiusX: holdRing.r; radiusY: holdRing.r }
                PathLine { x: holdRing.x1 - holdRing.r; y: holdRing.y0 }
                PathArc { x: holdRing.x1; y: holdRing.y0 + holdRing.r; radiusX: holdRing.r; radiusY: holdRing.r }
                PathLine { x: holdRing.x1; y: holdRing.y1 - holdRing.r }
                PathArc { x: holdRing.x1 - holdRing.r; y: holdRing.y1; radiusX: holdRing.r; radiusY: holdRing.r }
                PathLine { x: holdRing.x0 + holdRing.r; y: holdRing.y1 }
                PathArc { x: holdRing.x0; y: holdRing.y1 - holdRing.r; radiusX: holdRing.r; radiusY: holdRing.r }
            }
        }
    }

    Column {
        opacity: root.dimmed ? 0.45 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.anim } }
        visible: root.showLabel
        anchors { top: frame.bottom; topMargin: Theme.px(12); left: parent.left; right: parent.right }
        spacing: Theme.px(1)
        Text {
            width: parent.width
            text: root.landscape && root.card.type === "episode" ? (root.card.code || "") + "  " + (root.card.episodeTitle || "") : (root.card.title || "")
            color: root.focused ? Theme.text : Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontSmall
            // Always bold; focus only changes the colour (no width jump).
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            text: root.landscape ? Theme.episodeFacts(root.card) : (root.card.type === "episode" ? (root.card.code || "") : (root.card.subtitle || ""))
            color: Theme.textFaint
            font.family: Theme.font
            font.pixelSize: Theme.fontCaption
            elide: Text.ElideRight
        }
    }
}
