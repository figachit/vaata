import QtQuick

Item {
    id: root
    property var card: ({})
    property bool focused: false
    property bool hovered: false
    // Only while the cursor shows and is really here (see app.hoverAt).
    readonly property bool hoverShown: hovered && app.hoverAt(root)
    property bool landscape: false
    property bool showLabel: true
    property bool showFavorite: true
    property bool showCount: true
    property bool holding: false
    property bool pressed: false
    readonly property bool held: holding || pressed
    property int holdTime: Theme.holdTime
    property bool everHeld: false
    onHeldChanged: if (held) everHeld = true

    property bool showNew: false
    property bool newWord: true
    property bool shineActive: false
    property int shineDelay: 0
    property bool seenHere: false      // the card's data catches up on the next load
    readonly property bool isNew: showNew && card.isNew === true && !seenHere
    onFocusedChanged: {
        if (focused && isNew) {
            seenHere = true
            newSeen()
            library.markSeen(card.type === "show" ? "show" : "movie", card.id)
        }
    }
    onCardChanged: { seenHere = false; frameCame = false; newFrame = "" }
    signal newSeen()
    signal shineNow()
    function shine() { if (isNew && !Theme.reduceMotion) shineNow() }
    onShineActiveChanged: if (shineActive) shine()
    Component.onCompleted: {
        if (shineActive) shine()
        askFrame()
    }
    // Frames are taken only for what is shown.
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
    property bool waitForFrame: false
    property real shimmerPhase: 0
    property bool frameCame: false
    property string newFrame: ""
    readonly property bool awaitingFrame: waitForFrame && wantsFrame && !frameCame
    readonly property bool shimmering: awaitingFrame || (waitForFrame && img.status === Image.Loading)
    property bool showProgress: true
    property bool fadeWhenWatched: true
    readonly property bool dimmed: watchedDim && !focused && !hoverShown
    // A dark layer, as transparency would show the backdrop. Only focus and hover fade it: a tab switch reuses covers.
    readonly property bool watchedDim: fadeWhenWatched && card.watched === true && !(card.progress > 0)
    property real lift: focused || hoverShown ? 1 : 0
    Behavior on lift { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }

    property real artWidth: landscape ? Theme.px(240) : Theme.px(150)
    // In device pixels, or a scaled screen shows it soft. A cover that settles over the first frames turns
    // loadAsync off, or it reloads at each size.
    property real artSourceWidth: Theme.coverDecodeWidth(artWidth, Screen.devicePixelRatio)
    property bool loadAsync: true
    property bool artHeld: false
    property real artHeight: landscape ? Theme.px(135) : Theme.px(225)
    // Set to None by the user (1 cover, 2 backdrop, 4 still): no stand-in.
    readonly property bool chosenNone: ((card.none || 0) & (!landscape ? 1 : card.type === "episode" ? 4 : 2)) !== 0
    readonly property string art: chosenNone ? "" : landscape ? (card.still || newFrame || (awaitingFrame ? "" : card.fanart) || "") : (card.poster || "")
    readonly property var softArt: !chosenNone && !awaitingFrame && (art === "" || img.status === Image.Error) ? [landscape ? card.poster : card.fanart, card.frame] : []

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
        // Made only without a picture: two offscreen layers a card.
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
            Rectangle {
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
            failedLook: false
            id: img
            anchors.fill: parent
            source: root.artHeld ? "" : root.art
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
            radius: Theme.coverRadius
            objectName: "dim"
            color: Theme.bg
            opacity: root.watchedDim ? 0.65 * (1 - root.lift) : 0
        }

        // So dark covers do not melt into a dark background.
        Rectangle {
            anchors.fill: parent
            radius: Theme.coverRadius
            color: "transparent"
            border.width: 1
            border.color: Theme.hairline
        }

        readonly property bool progressShown: root.showProgress && (root.card.progress || 0) > 0
        EdgeProgress {
            visible: frame.progressShown
            value: root.card.progress || 0
        }

        Badge {
            id: favBadge
            kind: "favorite"
            // The episode's own favorite, not the show's.
            shown: root.showFavorite && (root.card.type === "episode" ? root.card.episodeFavorite === true : root.card.favorite === true)
            anchors { top: parent.top; right: parent.right; margins: Theme.pad(6) }
        }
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

        Loader {
            anchors.fill: parent
            active: root.everHeld
            sourceComponent: HoldRing { active: root.held; delay: root.holding ? Theme.ringDelay : Theme.mouseRingDelay; holdTime: root.holdTime; radius: Theme.coverRadius }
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
            // Always bold: a weight change on focus would change the width.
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
