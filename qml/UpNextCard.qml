import QtQuick
import QtQuick.Effects

// Never takes the focus from the controls: A meant for Pause must not start the next episode.
Rectangle {
    id: nextCard
    property var playback
    property MpvItem video
    property var controls
    function focusIn() { cardNext.forceActiveFocus() }
    function takeFocus() {
        if (visible && nextCard.playback.activeFocus && !nextCard.controls.activeFocus && !hasFocus) focusIn()
    }
    Connections {
        target: nextCard.controls
        function onShownChanged() { if (!nextCard.controls.shown) Qt.callLater(nextCard.takeFocus) }
    }
    visible: nextCard.playback.started && nextCard.playback.hasNext && !nextCard.playback.nextDismissed && nextCard.playback.panel === "" && !nextCard.controls.chaptersOpen
             && (nextCard.video.position >= nextCard.playback.creditsStart || nextCard.playback.askAtEnd)
    anchors { right: parent.right; rightMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: (nextCard.controls.shown ? Theme.space(200) + (nextCard.controls.volumePopupShown ? Theme.space(96) : 0) : Theme.space(48)) + Theme.safeY }
    Behavior on anchors.bottomMargin { NumberAnimation { duration: Theme.move(Theme.dur.change) } }
    width: Theme.px(440)
    height: Math.max(width * 9 / 16, cardCol.implicitHeight + Theme.px(40) + Theme.px(48)) + (asking ? strip.height : 0)
    radius: Theme.shape.md
    color: "#EE161A21"
    opacity: nextCard.controls.pictureShown ? 0 : 1
    Fade on opacity { duration: Theme.dur.fade }

    property int countdown: 15
    // Moving between its buttons is input, but the question still needs its answer.
    property bool asking: false
    readonly property bool counting: visible && settings.autoplayNext && !asking
    function decline() {
        if (asking) nextCard.playback.exit()
        else nextCard.playback.nextDismissed = true
    }
    readonly property bool hasFocus: cardNext.activeFocus || cardCredits.activeFocus
    onVisibleChanged: {
        countdown = 15
        asking = visible && nextCard.playback.nobodyThere
        if (visible) { Qt.callLater(takeFocus); return }
        // Focus must not stay on a hidden card.
        const had = hasFocus
        cardNext.focus = cardCredits.focus = false
        if (!had) return
        if (nextCard.controls.shown) nextCard.playback.showOsd("controls")
        else nextCard.playback.forceActiveFocus()
    }
    function leave() { nextCard.playback.showOsd("controls"); nextCard.controls.focusLastButton() }
    Timer {
        running: nextCard.counting && !nextCard.video.paused && !nextCard.controls.pictureShown
        interval: 1000
        repeat: true
        onTriggered: if (--nextCard.countdown === 0) nextCard.playback.autoNext()
    }
    MouseArea { anchors.fill: parent }

    RoundedImage {
        failedLook: false
        anchors.fill: parent
        radius: nextCard.radius
        source: nextCard.playback.nextInfo.still || ""
        sourceWidth: width * 1.2
        asynchronous: true
    }
    Scrim {
        anchors.fill: parent
        radius: nextCard.radius
        tone: "black"
        from: 0.15
        to: 0.9
        end: 0.55
    }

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
        Label {
            role: "caps"
            width: parent.width
            textFormat: Text.StyledText
            text: {
                const n = nextCard.playback.nextInfo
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
                // With the seek bar focused, A is the seek bar's.
                Keys.onRightPressed: cardCredits.forceActiveFocus()
                Keys.onLeftPressed: nextCard.leave()
                Keys.onDownPressed: nextCard.playback.showOsd("bar")
                Keys.onUpPressed: nextCard.playback.showOsd("top")
                icon.name: "play"
                hint: "A"
                hintOnDemand: true
                text: nextCard.asking ? qsTr("Keep watching") : qsTr("Next episode")
                onActivated: if (!nextCard.controls.pictureShown) nextCard.playback.playNext()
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
                onActivated: if (!nextCard.controls.pictureShown) nextCard.decline()
            }
        }
    }
    Item {
        id: drain
        anchors.fill: parent
        visible: nextCard.counting
        property real remaining: 1
        NumberAnimation on remaining {
            running: nextCard.counting
            paused: running && (nextCard.video.paused || nextCard.controls.pictureShown)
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
    Rectangle { anchors.fill: parent; radius: nextCard.radius; color: "transparent"; border.width: 1; border.color: Theme.hairline }
}
