import QtQuick
import QtQuick.Effects

// Up next, over the end of an episode when credits start. A plays the next episode now (this one counts as watched), B keeps watching the credits. With autoplay on, the next one starts after a countdown.
// With nobody there for a few episodes, it asks "Are you still watching?" instead and waits: A goes on, B leaves the player.
// It takes the focus when it comes up, but not from the controls: A meant for Pause must not start the next episode. From the
// seek bar ▲ leads here and ▼ back; ◀▶ go between it and the last button.
Rectangle {
    id: nextCard
    property var playback      // the Player
    property MpvItem video         // its MpvItem
    property var controls      // its Osd
    function focusIn() { cardNext.forceActiveFocus() }
    function takeFocus() {
        if (visible && nextCard.playback.activeFocus && !nextCard.controls.activeFocus && !hasFocus) focusIn()
    }
    // The controls went, or a panel over the video closed: the focus is the card's again.
    Connections {
        target: nextCard.controls
        function onShownChanged() { if (!nextCard.controls.shown) Qt.callLater(nextCard.takeFocus) }
    }
    visible: nextCard.playback.started && nextCard.playback.hasNext && !nextCard.playback.nextDismissed && nextCard.playback.panel === "" && !nextCard.controls.chaptersOpen
             && (nextCard.video.position >= nextCard.playback.creditsStart || nextCard.playback.askAtEnd)
    anchors { right: parent.right; rightMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: (nextCard.controls.shown ? Theme.space(200) + (nextCard.controls.volumePopupShown ? Theme.space(96) : 0) : Theme.space(48)) + Theme.safeY }
    Behavior on anchors.bottomMargin { NumberAnimation { duration: Theme.move(Theme.dur.change) } }
    width: Theme.px(440)
    // At least the still's 16:9; taller when a long title wraps.
    height: Math.max(width * 9 / 16, cardCol.implicitHeight + Theme.px(40) + Theme.px(48)) + (asking ? strip.height : 0)
    radius: Theme.shape.md
    color: "#EE161A21"

    property int countdown: 15
    // Kept while the card is up: moving between its buttons is input, but the question still needs its answer.
    property bool asking: false
    readonly property bool counting: visible && settings.autoplayNext && !asking
    function decline() {
        if (asking) nextCard.playback.exit()
        else nextCard.playback.nextDismissed = true   // the card goes; the focus goes back to the player (onVisibleChanged)
    }
    readonly property bool hasFocus: cardNext.activeFocus || cardCredits.activeFocus
    onVisibleChanged: {
        countdown = 15
        asking = visible && nextCard.playback.nobodyThere
        if (visible) { Qt.callLater(takeFocus); return }
        // Do not leave focus on a hidden card: back to the controls when they are up, else to the player's own keys.
        const had = hasFocus
        cardNext.focus = cardCredits.focus = false
        if (!had) return
        if (nextCard.controls.shown) nextCard.playback.showOsd("controls")
        else nextCard.playback.forceActiveFocus()
    }
    // Back to the player's buttons (the card is above their right end).
    function leave() { nextCard.playback.showOsd("controls"); nextCard.controls.focusLastButton() }
    Timer {
        running: nextCard.counting && !nextCard.video.paused
        interval: 1000
        repeat: true
        // Once, not on every later tick.
        onTriggered: if (--nextCard.countdown === 0) nextCard.playback.autoNext()
    }
    // Clicks on the card do not pause the video.
    MouseArea { anchors.fill: parent }

    // The next episode's still fills the card, darkening towards the
    // bottom where the text and buttons sit (no still: the plain card).
    RoundedImage {
        failedLook: false   // no still: the plain card
        anchors.fill: parent
        radius: nextCard.radius
        source: nextCard.playback.nextInfo.still || ""
        sourceWidth: width * 1.2
        asynchronous: true
    }
    // Dark enough behind the text (about 80% from where it starts) for
    // a bright still too.
    Scrim {
        anchors.fill: parent
        radius: nextCard.radius
        tone: "black"
        from: 0.15
        to: 0.9
        end: 0.55
    }

    // The question in a strip of its own, in the accent: in the title's place it read as the name of an episode.
    Item {
        id: strip
        visible: nextCard.asking
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: question.height + 2 * Theme.pad(12)
        clip: true   // cuts off the lower corners, so only the top ones are round
        Rectangle { width: parent.width; height: parent.height + radius; radius: nextCard.radius; color: Theme.accent }
        Label {
            id: question
            role: "title"
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Theme.gap(20) }
            text: qsTr("Are you still watching?")
            color: Theme.accentText
            wrapMode: Text.Wrap
        }
    }

    readonly property bool newSeason: nextCard.playback.info.season > 0 && nextCard.playback.nextInfo.season > nextCard.playback.info.season

    Column {
        id: cardCol
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.gap(20) }
        spacing: Theme.pad(4)
        // "UP NEXT   S1 · E51": the label in amber, the episode dim; the
        // first episode of a new season says so, in amber too.
        Label {
            role: "caps"
            width: parent.width
            textFormat: Text.StyledText
            text: {
                const n = nextCard.playback.nextInfo
                // A film in parts: "UP NEXT   PART 2".
                const ep = n.part > 0 ? Theme.escapeHtml(qsTr("Part %1").arg(n.part))
                       : n.season > 0 ? (nextCard.newSeason ? "<font color=\"" + Theme.accent + "\">"
                                                               + Theme.escapeHtml(qsTr("Season %1").arg(n.season)) + "</font>"
                                                             : Theme.escapeHtml(qsTr("S%1").arg(n.season)))
                                         + "&nbsp;·&nbsp;" + Theme.escapeHtml(qsTr("E%1").arg(n.episode))
                       : n.episode > 0 ? Theme.escapeHtml(qsTr("Special %1").arg(n.episode)) : ""
                return "<font color=\"" + Theme.accent + "\">" + Theme.escapeHtml(qsTr("Up next")) + "</font>"
                       + (ep ? "&nbsp;&nbsp;&nbsp;" + ep : "")
            }
            upper: true
            font.features: { "tnum": 1 }
            elide: Text.ElideRight
        }
        Label {
            role: "title"
            width: parent.width
            visible: text !== ""
            // An episode's title; for a film's next part, the film's.
            text: nextCard.playback.nextInfo.episodeTitle || (nextCard.playback.nextInfo.part > 0 ? nextCard.playback.nextInfo.title || "" : "")
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            style: Text.Raised; styleColor: Theme.textShadow
        }
        Item { width: 1; height: Theme.px(14) }
        Row {
            spacing: Theme.pad(10)
            Button {
                id: cardNext
                // Lit only while focused: with the seek bar focused, A is the seek bar's.
                Keys.onRightPressed: cardCredits.forceActiveFocus()
                Keys.onLeftPressed: nextCard.leave()
                Keys.onDownPressed: nextCard.playback.showOsd("bar")
                Keys.onUpPressed: nextCard.playback.showOsd("top")
                icon.name: "play"
                hint: "A"
                hintOnDemand: true
                text: nextCard.asking ? qsTr("Keep watching") : qsTr("Next episode")
                onActivated: nextCard.playback.playNext()
            }
            Button {
                id: cardCredits
                Keys.onLeftPressed: cardNext.forceActiveFocus()
                Keys.onRightPressed: {}
                Keys.onDownPressed: nextCard.playback.showOsd("bar")
                Keys.onUpPressed: nextCard.playback.showOsd("top")
                hint: "B"
                hintOnDemand: true
                text: nextCard.asking ? qsTr("Stop") : qsTr("Watch credits")
                onActivated: nextCard.decline()
            }
        }
    }
    // Autoplay: a thin accent line along the card's bottom edge drains over the countdown (stopping while paused), masked to the rounded corners. Not a number in the button's label.
    Item {
        id: drain
        anchors.fill: parent
        visible: nextCard.counting
        property real remaining: 1   // of the countdown, 1 → 0
        NumberAnimation on remaining {
            running: nextCard.counting
            paused: running && nextCard.video.paused
            from: 1; to: 0; duration: 15000
        }
        layer.enabled: visible
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: drainMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
        Rectangle {
            anchors { left: parent.left; bottom: parent.bottom }
            width: parent.width * drain.remaining
            height: Theme.px(3)
            color: Theme.accent
        }
    }
    Item {
        id: drainMask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Rectangle { anchors.fill: parent; radius: nextCard.radius; antialiasing: true }
    }
    // The edge on top of the picture, so the card stays crisp on bright video.
    Rectangle { anchors.fill: parent; radius: nextCard.radius; color: "transparent"; border.width: 1; border.color: Theme.hairline }
}
