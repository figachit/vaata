import QtQuick
import QtQuick.Effects

// Up next, over the end of an episode when credits start. A plays the next episode now (this one counts as watched), B keeps watching the credits. With autoplay on, the next one starts after a countdown.
Rectangle {
    id: nextCard
    property var playback      // the Player
    property MpvItem video         // its MpvItem
    property var controls      // its Osd
    function focusIn() { cardNext.forceActiveFocus() }
    visible: nextCard.playback.started && nextCard.playback.hasNext && !nextCard.playback.nextDismissed && nextCard.playback.panel === "" && !nextCard.controls.chaptersOpen
             && nextCard.video.position >= nextCard.playback.creditsStart
    anchors { right: parent.right; rightMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: (nextCard.controls.shown ? Theme.space(200) + (nextCard.controls.volumePopupShown ? Theme.space(96) : 0) : Theme.space(48)) + Theme.safeY }
    Behavior on anchors.bottomMargin { NumberAnimation { duration: Theme.move(200) } }
    width: Theme.px(440)
    // At least the still's 16:9; taller when a long title wraps.
    height: Math.max(width * 9 / 16, cardCol.implicitHeight + Theme.px(40) + Theme.px(48))
    radius: Theme.radius * 1.5
    color: "#EE161A21"

    property int countdown: 15
    readonly property bool hasFocus: cardNext.activeFocus || cardCredits.activeFocus
    onVisibleChanged: {
        countdown = 15
        // Do not leave focus on a hidden card.
        if (!visible && hasFocus) nextCard.playback.showOsd("controls")
    }
    // Back to the player's buttons (the card is above their right end).
    function leave() { nextCard.playback.showOsd("controls"); nextCard.controls.focusLastButton() }
    Timer {
        running: nextCard.visible && settings.autoplayNext && !nextCard.video.paused
        interval: 1000
        repeat: true
        // Once, not on every later tick.
        onTriggered: if (--nextCard.countdown === 0) nextCard.playback.playNext()
    }
    // Clicks on the card do not pause the video.
    MouseArea { anchors.fill: parent }

    // The next episode's still fills the card, darkening towards the
    // bottom where the text and buttons sit (no still: the plain card).
    RoundedImage {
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

    readonly property bool newSeason: nextCard.playback.info.season > 0 && nextCard.playback.nextInfo.season > nextCard.playback.info.season

    Column {
        id: cardCol
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.gap(20) }
        spacing: Theme.pad(4)
        // "UP NEXT   S1 · E51": the label in amber, the episode dim; the
        // first episode of a new season says so, in amber too.
        Text {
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
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontCaption
            font.weight: Font.DemiBold
            font.capitalization: Font.AllUppercase
            font.letterSpacing: Theme.capsSpacing
            font.features: { "tnum": 1 }
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            visible: text !== ""
            // An episode's title; for a film's next part, the film's.
            text: nextCard.playback.nextInfo.episodeTitle || (nextCard.playback.nextInfo.part > 0 ? nextCard.playback.nextInfo.title || "" : "")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontTitle
            font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
            font.weight: Font.DemiBold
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
                spaceActivates: false   // Space plays and pauses, as everywhere in the player
                onSpacePassed: nextCard.playback.video.togglePause()
                // A plays it: the chosen-button look (the light pill), not amber, which would shout over the video. With focus in the card, only the focused button is lit.
                selected: !nextCard.hasFocus
                Keys.onRightPressed: cardCredits.forceActiveFocus()
                Keys.onLeftPressed: nextCard.leave()
                Keys.onDownPressed: nextCard.leave()
                Keys.onUpPressed: {}
                icon.name: "play"
                hint: "A"
                hintOnDemand: true
                text: qsTr("Next episode")
                onActivated: nextCard.playback.playNext()
            }
            Button {
                id: cardCredits
                spaceActivates: false   // Space plays and pauses, as everywhere in the player
                onSpacePassed: nextCard.playback.video.togglePause()
                Keys.onLeftPressed: cardNext.forceActiveFocus()
                Keys.onRightPressed: {}
                Keys.onDownPressed: nextCard.leave()
                Keys.onUpPressed: {}
                hint: "B"
                hintOnDemand: true
                text: qsTr("Watch credits")
                // The card goes; if it had focus, the player's buttons take it (onVisibleChanged).
                onActivated: nextCard.playback.nextDismissed = true
            }
        }
    }
    // Autoplay: a thin accent line along the card's bottom edge drains over the countdown (stopping while paused), masked to the rounded corners. Not a number in the button's label.
    Item {
        id: drain
        anchors.fill: parent
        visible: settings.autoplayNext
        property real remaining: 1   // of the countdown, 1 → 0
        NumberAnimation on remaining {
            running: nextCard.visible && settings.autoplayNext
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
