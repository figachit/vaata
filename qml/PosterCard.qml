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
    onCardChanged: { seenHere = false; frameCame = false; newFrame = "" }
    // Emitted when a new card is focused: the list remembers it.
    signal newSeen()
    // Emitted for the shine, which only new titles get.
    signal shineNow()
    function shine() { if (isNew && !Theme.reduceMotion) shineNow() }
    onShineActiveChanged: if (shineActive) shine()
    Component.onCompleted: {
        if (shineActive) shine()
        askFrame()
    }
    // No picture of its own (an episode or a film's part without a still in a row, a cover with no poster and no backdrop):
    // a frame of the video is asked for. Frames are taken only for what is shown.
    readonly property bool wantsFrame: card.framePending === true && card.frameItem > 0
                                       && (landscape ? (card.type === "episode" || card.type === "version" || card.part > 0) && !card.still
                                                     : !card.poster && !card.fanart)
    onWantsFrameChanged: askFrame()
    property int frameAsked: 0
    function askFrame() {
        if (!wantsFrame || frameAsked === card.frameItem) return
        frameAsked = card.frameItem
        library.requestFrame(frameAsked)
    }
    // A title's page: until its frame is taken a tile shimmers, rather than showing the title's backdrop and switching.
    property bool waitForFrame: false
    property real shimmerPhase: 0       // the page's (see Shimmer)
    property bool frameCame: false      // taken, or it can't be: the card's own data follows with the page's refresh
    property string newFrame: ""
    readonly property bool awaitingFrame: waitForFrame && wantsFrame && !frameCame
    readonly property bool shimmering: awaitingFrame || (waitForFrame && img.status === Image.Loading)
    // Watched titles and episodes are dimmed until focused or hovered: a dark layer over the art, not transparency (which would show the backdrop through the cover).
    property bool showProgress: true      // off on the title page's cover: its buttons already say where you are
    property bool fadeWhenWatched: true   // off on the title page's big cover
    readonly property bool dimmed: watchedDim && !focused && !hoverShown
    // The two parts change apart: a cover given another title (a tab switch reuses covers) is dimmed or not at once, and
    // only focus and hover, what the user just did, fade the dim (lift: 1 = lifted).
    readonly property bool watchedDim: fadeWhenWatched && card.watched === true && !(card.progress > 0)
    property real lift: focused || hoverShown ? 1 : 0
    Behavior on lift { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }

    property real artWidth: landscape ? Theme.px(240) : Theme.px(150)
    // Decode size, and background loading (grids scroll smoothly). A cover whose size settles over the first frames fixes the first and turns the second off, so it is not reloaded at each size.
    // In device pixels: on a screen scaled above 1 the cover is drawn wider than its logical size, and a decode at the logical size would be stretched soft.
    property real artSourceWidth: Theme.coverDecodeWidth(artWidth, Screen.devicePixelRatio)
    property bool loadAsync: true
    property real artHeight: landscape ? Theme.px(135) : Theme.px(225)
    // Set to None by the user (card.none: 1 cover, 2 backdrop, 4 still): the plain placeholder, no stand-in.
    readonly property bool chosenNone: ((card.none || 0) & (!landscape ? 1 : card.type === "episode" ? 4 : 2)) !== 0
    readonly property string art: chosenNone ? "" : landscape ? (card.still || newFrame || (awaitingFrame ? "" : card.fanart) || "") : (card.poster || "")
    // No picture, or it won't load: the title's other ones, blurred, stand in (a cover from the backdrop; a landscape card from the cover), then a frame of the video. The title stays on it.
    readonly property var softArt: !chosenNone && !awaitingFrame && (art === "" || img.status === Image.Error) ? [landscape ? card.poster : card.fanart, card.frame] : []

    // An episode (or a film's part): its code and title, not the show's.
    readonly property string line1: landscape && card.type === "version" ? Theme.versionTitle(card)
                                    : landscape && (card.type === "episode" || card.type === "part")
                                    ? ((card.code || "") + "  " + (card.episodeTitle || "")).trim() : (card.title || "")
    readonly property string line2: landscape ? (card.type === "version" ? Theme.versionFacts(card) : Theme.episodeFacts(card))
                                              : card.type === "episode" ? (card.code || "") : (card.subtitle || "")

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
        }
        // Made only for a cover with no picture of its own: with one, this is two offscreen layers a card for nothing.
        Loader {
            id: soft
            anchors.fill: parent
            active: !root.chosenNone && (root.art === "" || img.status === Image.Error)
            readonly property bool ready: !!item && item.ready // qmllint disable missing-property
            sourceComponent: SoftArt {
                sources: root.softArt
                visible: img.status !== Image.Ready
                radius: Theme.coverRadius
            }
        }
        Item {
            anchors.fill: parent
            visible: img.status !== Image.Ready && !root.shimmering
            Rectangle {   // keeps the title readable over a picture
                anchors.fill: parent
                radius: Theme.coverRadius
                visible: soft.ready
                color: Theme.highContrast ? "#a6000000" : "#59000000"
            }
            Label {
                anchors.fill: parent
                anchors.margins: Theme.pad(12)
                text: (root.landscape ? root.card.episodeTitle : "") || root.card.title || ""
                textFormat: Text.PlainText
                color: Theme.text
                role: root.landscape ? "title" : "body"
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }
        }

        RoundedImage {
            failedLook: false   // the title's colour, its other picture blurred, and its name
            id: img
            anchors.fill: parent
            source: root.art
            sourceWidth: root.artSourceWidth
            asynchronous: root.loadAsync
            cache: true
        }
        Loader {
            anchors.fill: parent
            active: root.waitForFrame
            sourceComponent: Shimmer {
                phase: root.shimmerPhase
                opacity: root.shimmering ? 1 : 0
                visible: opacity > 0
                Fade on opacity { duration: Theme.anim }
                Connections {
                    target: library
                    enabled: root.awaitingFrame
                    function onFrameTaken(itemId, url) {
                        if (itemId !== root.card.frameItem) return
                        root.newFrame = url
                        root.frameCame = true
                    }
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: Theme.coverRadius   // the same corners as the art under it
            objectName: "dim"
            color: Theme.bg
            opacity: root.watchedDim ? 0.65 * (1 - root.lift) : 0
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
        EdgeProgress {
            visible: frame.progressShown
            value: root.card.progress || 0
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
            Behavior on anchors.rightMargin { NumberAnimation { duration: Theme.move(Theme.dur.enterQuick); easing.type: Easing.OutCubic } }
        }

        FocusRing {
            opacity: root.focused ? 1 : root.hoverShown ? 0.5 : 0
            Fade on opacity { duration: Theme.anim; easing: Easing.OutCubic }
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
            Fade on opacity { duration: Theme.anim; easing: Easing.OutCubic }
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
                    PauseAnimation { duration: Theme.dur.fade + root.shineDelay }
                    NumberAnimation {
                        target: shineBand; property: "x"
                        from: -shineBand.width * 1.5; to: shineBand.parent.width + shineBand.width * 0.5
                        duration: Theme.dur.spin; easing.type: Easing.InOutSine
                    }
                }
            }
        }

        // Hold progress around the cover (see HoldRing).
        Loader {
            anchors.fill: parent
            active: root.everHeld
            sourceComponent: HoldRing { active: root.held; delay: root.holding ? Theme.ringDelay : Theme.mouseRingDelay; holdTime: root.holdTime; radius: Theme.coverRadius }   // same width and line as the white focus ring, so it covers it exactly
        }
    }

    Column {
        opacity: root.watchedDim ? 0.45 + 0.55 * root.lift : 1
        visible: root.showLabel
        anchors { top: frame.bottom; topMargin: Theme.pad(12); left: parent.left; right: parent.right }
        spacing: Theme.px(1)
        Label {
            role: "caption"
            width: parent.width
            text: root.line1
            color: root.focused ? Theme.text : Theme.textDim
            // Always bold; focus only changes the colour (no width jump).
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Label {
            role: "caption"
            width: parent.width
            text: root.line2
            color: Theme.textFaint
            elide: Text.ElideRight
        }
    }
}
