import QtQuick

// 2:3 poster with focus ring, progress bar and badges. Falls back to a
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
    property bool showCount: true     // the new-episode badge on show covers
    // A / Enter held on this card: a bar fills toward the title menu, which opens when full. A tap releases before the bar shows.
    property bool holding: false
    property bool pressed: false        // touch / mouse press, until the menu opens (the delegate's MouseArea)
    // Held by any means: the same bar and sink for A, a mouse button or a finger.
    readonly property bool held: holding || pressed
    property int holdTime: Theme.holdTime
    // The hold ring is made on the first hold, not with every cover.
    property bool everHeld: false
    onHeldChanged: if (held) everHeld = true

    // New titles (arrived in a later scan, never focused): a light outline until focused, and a light sweep when the grid comes into view.
    property bool showNew: false
    property bool newWord: true        // the "New" badge on a film or episode; off in the grid, where the outline says it
    property bool shineActive: false   // the grid is on screen
    property int shineDelay: 0         // a short stagger across the grid
    property bool seenHere: false      // focused this session (the card data catches up on the next load)
    readonly property bool isNew: showNew && card.isNew === true && !seenHere
    onFocusedChanged: {
        if (focused && isNew) {
            seenHere = true
            newSeen()
            library.markSeen(card.type === "show" ? "show" : "movie", card.id)
        }
    }
    onCardChanged: seenHere = false
    // Emitted when a new card is focused: the list remembers it.
    signal newSeen()
    // Emitted for the shine, which only new titles get.
    signal shineNow()
    function shine() { if (isNew && !Theme.reduceMotion) shineNow() }
    onShineActiveChanged: if (shineActive) shine()
    Component.onCompleted: if (shineActive) shine()
    // Watched titles and episodes are dimmed until focused or hovered: a dark layer over the art, not transparency (which would show the backdrop through the cover).
    property bool showProgress: true      // off on the title page's cover: its buttons already say where you are
    property bool fadeWhenWatched: true   // off on the title page's big cover
    readonly property bool dimmed: fadeWhenWatched && card.watched === true && !(card.progress > 0) && !focused && !hoverShown

    property real artWidth: landscape ? Theme.px(240) : Theme.px(150)
    // Decode size, and background loading (grids scroll smoothly). A cover whose size settles over the first frames fixes the first and turns the second off, so it is not reloaded at each size.
    property real artSourceWidth: artWidth * 1.15
    property bool loadAsync: true
    property real artHeight: landscape ? Theme.px(135) : Theme.px(225)
    readonly property string art: landscape ? (card.still || card.fanart || "") : (card.poster || "")

    width: artWidth
    height: artHeight + (showLabel ? Theme.px(48) : 0)

    Item {
        id: frame
        width: root.artWidth
        height: root.artHeight
        // Grows by whole pixels a side (5 when focused). Held: sinks back a little over the hold, like a button being pressed.
        transform: PixelScale {
            item: frame
            lift: root.held && !Theme.reduceMotion ? Theme.px(5) * 0.3 : root.focused ? Theme.px(5) : root.hoverShown ? Theme.px(5) / 2 : 0
            duration: Theme.move(root.held ? root.holdTime : Theme.anim)
        }
        z: root.focused || root.hoverShown ? 2 : 0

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
                anchors.margins: Theme.pad(12)
                text: (root.landscape ? root.card.episodeTitle : "") || root.card.title || ""
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: root.landscape ? Theme.fontTitle : Theme.fontBody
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
            sourceWidth: root.artSourceWidth
            asynchronous: root.loadAsync
            cache: true
        }

        Rectangle {
            anchors.fill: parent
            radius: Theme.coverRadius   // the same corners as the art under it
            color: Theme.bg
            opacity: root.dimmed ? 0.65 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.anim } }
        }

        // A hairline inside the edge, so dark covers do not melt into a dark background.
        Rectangle {
            anchors.fill: parent
            radius: Theme.coverRadius
            color: "transparent"
            border.width: 1
            border.color: Theme.hairline
        }

        // Progress: a thin bar flush with the bottom edge. A film or episode shows how far in it is. A show shows episodes watched, only while under way. The dark track keeps it readable on light covers.
        readonly property bool progressShown: root.showProgress && (root.card.progress || 0) > 0
        Rectangle {
            id: progressTrack
            visible: frame.progressShown
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Theme.px(6)
            // A plain rectangle; only the bottom corners follow the cover's own.
            bottomLeftRadius: Theme.coverRadius
            bottomRightRadius: Theme.coverRadius
            color: Theme.trackOnArt
            Rectangle {
                width: Math.max(1, Math.round(parent.width * Math.min(1, root.card.progress || 0)))
                height: parent.height
                bottomLeftRadius: parent.bottomLeftRadius
                bottomRightRadius: width >= parent.width ? parent.bottomRightRadius : 0
                color: Theme.accent
            }
        }

        // Badges: state at the top right. The heart sits in the corner; other state to its left.
        Badge {
            id: favBadge
            kind: "favorite"
            // Episodes show their own favorite, not the show's.
            shown: root.showFavorite && (root.card.type === "episode" ? root.card.episodeFavorite === true : root.card.favorite === true)
            anchors { top: parent.top; right: parent.right; margins: Theme.pad(6) }
        }
        // New: amber "+2" on a show (new episodes since last looked), "New" on an episode or film. Clears as they are looked at (see DESIGN.md).
        readonly property bool isShow: root.card.type === "show"
        readonly property int fresh: root.card.newEpisodes || 0
        Badge {
            id: newBadge
            kind: "new"
            shown: root.showCount && (frame.isShow ? frame.fresh > 0 : root.isNew && root.newWord)
            text: frame.isShow ? "+" + frame.fresh : qsTr("New")
            anchors { top: parent.top; right: parent.right; topMargin: Theme.pad(6)
                      rightMargin: Theme.pad(6) + (favBadge.shown ? favBadge.width + Theme.pad(4) : 0) }
            Behavior on anchors.rightMargin { NumberAnimation { duration: Theme.move(150); easing.type: Easing.OutCubic } }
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

        // New: a light outline on the focus ring's line until focused. Not the accent: a hint, quieter than a favourite's heart.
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
        // A light band crosses the cover once. Made only for new titles.
        Loader {
            id: shineLoader
            anchors.fill: parent
            active: root.isNew
            onLoaded: if (root.shineActive) root.shine()
            sourceComponent: Item {
                Connections { target: root; function onShineNow() { shineAnim.restart() } }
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
        }

        // Hold progress around the cover (see HoldRing).
        Loader {
            anchors.fill: parent
            active: root.everHeld
            sourceComponent: HoldRing { active: root.held; holdTime: root.holdTime; radius: Theme.coverRadius }   // same width and line as the white focus ring, so it covers it exactly
        }
    }

    Column {
        opacity: root.dimmed ? 0.45 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.anim } }
        visible: root.showLabel
        anchors { top: frame.bottom; topMargin: Theme.pad(12); left: parent.left; right: parent.right }
        spacing: Theme.px(1)
        Text {
            width: parent.width
            // An episode (or a film's part): its code and title, not the show's.
            text: root.landscape && (root.card.type === "episode" || root.card.type === "part")
                  ? ((root.card.code || "") + "  " + (root.card.episodeTitle || "")).trim() : (root.card.title || "")
            color: root.focused ? Theme.text : Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontCaption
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
