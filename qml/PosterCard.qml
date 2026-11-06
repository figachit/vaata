import QtQuick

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

    // New titles (arrived in a later scan, never focused; the grid only):
    // an accent outline until first focused, and a light sweeps across the
    // cover when the grid comes into view.
    property bool showNew: false
    property bool shineActive: false   // the grid is on screen
    property int shineDelay: 0         // a short stagger across the grid
    property bool seenHere: false      // focused this session (the card data catches up on the next load)
    readonly property bool isNew: showNew && card.isNew === true && !seenHere
    onFocusedChanged: {
        if (focused && isNew) {
            seenHere = true
            library.markSeen(card.type === "show" ? "show" : "movie", card.id)
        }
    }
    onCardChanged: seenHere = false
    function shine() { if (isNew && !Theme.reduceMotion) shineAnim.restart() }
    onShineActiveChanged: if (shineActive) shine()
    Component.onCompleted: if (shineActive) shine()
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
            radius: Theme.coverRadius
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

        RoundedImage {
            id: img
            anchors.fill: parent
            source: root.art
            sourceWidth: root.artWidth * 1.15
            asynchronous: true
            cache: true
        }

        Rectangle {
            anchors.fill: parent
            radius: Theme.coverRadius   // the same corners as the art under it
            color: Theme.bg
            opacity: root.dimmed ? 0.65 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.anim } }
        }

        // A hairline just inside the edge, so dark covers don't melt into a
        // dark background (and light ones get a crisp edge on light art).
        Rectangle {
            anchors.fill: parent
            radius: Theme.coverRadius
            color: "transparent"
            border.width: 1
            border.color: Theme.hairline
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
        Rectangle {
            // Episodes show their own favorite, not the show's.
            id: favBadge
            readonly property bool shown: root.showFavorite && (root.card.type === "episode" ? root.card.episodeFavorite === true : root.card.favorite === true)
            visible: opacity > 0
            opacity: shown ? 1 : 0
            scale: shown || Theme.reduceMotion ? 1 : 0.6
            Behavior on opacity { NumberAnimation { duration: favBadge.shown ? 150 : 100 } }
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            // All badges sit at the top right: the ✓ or the episode count in
            // the corner, the heart just left of it.
            anchors { top: parent.top; right: parent.right; topMargin: Theme.px(6)
                      rightMargin: Theme.px(6) + (watchedBadge.shown ? watchedBadge.width + Theme.px(4)
                                                  : countBadge.shown ? countBadge.width + Theme.px(4) : 0) }
            // A red heart on a solid chip, the size of the ✓ badge: easy to
            // spot at a glance, on light covers too.
            width: Theme.px(24); height: width; radius: width / 2
            color: Theme.danger
            Icon { anchors.centerIn: parent; name: "heart"; size: Theme.px(14); color: "white" }
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -Theme.px(3)
            radius: Theme.coverRadius + Theme.px(3)
            color: "transparent"
            border.width: Theme.px(3)
            border.color: Theme.text
            opacity: root.focused ? 1 : root.hoverShown ? 0.5 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.anim } }
        }

        // New: a soft light outline on the focus ring's line, until focused.
        // Not the accent: it's a hint, quieter than a favourite's heart.
        Rectangle {
            anchors.fill: parent
            anchors.margins: -Theme.px(3)
            radius: Theme.coverRadius + Theme.px(3)
            color: "transparent"
            border.width: Theme.px(2)
            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.4)
            opacity: root.isNew && !root.focused ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.anim } }
        }
        // ...and a soft band of light that crosses it once.
        Item {
            anchors.fill: parent
            clip: true
            visible: shineAnim.running
            Rectangle {
                id: shineBand
                width: parent.width * 0.45
                height: parent.height * 1.6
                y: -parent.height * 0.3
                x: -width * 1.5
                rotation: 18
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0) }
                    GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.28) }
                    GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0) }
                }
            }
            SequentialAnimation {
                id: shineAnim
                PauseAnimation { duration: 250 + root.shineDelay }
                NumberAnimation {
                    target: shineBand; property: "x"
                    from: -shineBand.width * 1.5; to: shineBand.parent.width + shineBand.width * 0.5
                    duration: 900; easing.type: Easing.InOutSine
                }
            }
        }

        // Hold progress around the cover (see HoldRing).
        HoldRing { active: root.held; holdTime: root.holdTime; radius: Theme.coverRadius }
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
