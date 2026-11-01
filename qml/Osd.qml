import QtQuick

// Player overlay. Three focus zones, top to bottom:
//   top:      Back (exit) button, title, clock
//   bar:      seek bar - ◀▶ seek, A play/pause
//   controls: playback buttons on the left, Volume / Subtitles / Audio on
//             the right - ◀▶ move between them, A presses
// ▲▼ move between zones (on the volume button ▲▼ change the volume).
// B hides the overlay. Keys the overlay doesn't use (Y, X, LB/RB, triggers,
// Space) fall through to the player.
FocusScope {
    id: osd
    property var mpv
    property string title
    property string subtitle
    property string info               // codec / decoder line
    property bool shown: false
    property bool hasNext: false
    property real volume: 100
    property bool muted: false
    property real seekPreview: -1      // target while scrubbing (held ◀▶ or mouse drag); -1 = none
    property bool showRemaining: true  // right-hand time: remaining or total
    readonly property string zone: topZone.activeFocus ? "top" : barZone.activeFocus ? "bar"
                                 : controlsZone.activeFocus ? "controls" : ""
    readonly property bool volumeFocused: volumeBtn.activeFocus
    signal action(string key)          // pause, back10, fwd10, chapterPrev, chapterNext, next, goto, volume, subs, audio, exit
    signal seekKey(int dir, bool autoRepeat)
    signal seekRelease()
    signal toggleRemaining()
    signal volumeStep(int dir)
    signal hideRequested()
    signal activity()

    opacity: shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 180 } }

    readonly property bool hasChapters: mpv && mpv.chapters.length > 1
    // Visible buttons in on-screen order, for ◀▶ navigation.
    readonly property var buttons: {
        var b = [playBtn, back10Btn, fwd10Btn]
        if (hasChapters) b.push(chapterPrevBtn, chapterNextBtn)
        if (hasNext) b.push(nextBtn)
        b.push(gotoBtn, volumeBtn, subsBtn, audioBtn)
        return b
    }

    // "top", "bar", "controls", or a button key ("subs", "audio", …).
    function focusZone(z) {
        if (z === "top") exitBtn.forceActiveFocus()
        else if (z === "bar") barZone.forceActiveFocus()
        else if (z === "controls") playBtn.forceActiveFocus()
        else {
            var named = { pause: playBtn, subs: subsBtn, audio: audioBtn, volume: volumeBtn, next: nextBtn, goto: gotoBtn }
            ;(named[z] || playBtn).forceActiveFocus()
        }
    }
    function moveButton(dir) {
        var list = buttons
        var i = -1
        for (var k = 0; k < list.length; ++k) if (list[k].activeFocus) i = k
        var j = Math.max(0, Math.min(list.length - 1, i + dir))
        list[j].forceActiveFocus()
    }

    Keys.onPressed: (e) => {
        osd.activity()
        switch (e.key) {
        case Qt.Key_Escape: case Qt.Key_Back: case Qt.Key_Backspace:
            osd.hideRequested(); break
        case Qt.Key_Left: case Qt.Key_Right:
            var dir = e.key === Qt.Key_Left ? -1 : 1
            if (zone === "bar") osd.seekKey(dir, e.isAutoRepeat)
            else if (zone === "controls") moveButton(dir)
            break
        case Qt.Key_Up:
            if (volumeFocused) osd.volumeStep(1)
            else if (zone === "controls") focusZone("bar")
            else if (zone === "bar") focusZone("top")
            break
        case Qt.Key_Down:
            if (volumeFocused) osd.volumeStep(-1)
            else if (zone === "top") focusZone("bar")
            else if (zone === "bar") focusZone("controls")
            break
        case Qt.Key_Return: case Qt.Key_Enter:
            if (zone === "bar") osd.action("pause")
            break
        default:
            return   // let the player handle it
        }
        e.accepted = true
    }
    // Releasing a held ◀▶ ends scrubbing and jumps to the previewed time.
    Keys.onReleased: (e) => {
        if ((e.key === Qt.Key_Left || e.key === Qt.Key_Right) && !e.isAutoRepeat) {
            osd.seekRelease()
            e.accepted = true
        }
    }

    // --- Top -----------------------------------------------------------------
    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: Theme.px(130)
        gradient: Gradient {
            GradientStop { position: 0; color: "#B3000000" }
            GradientStop { position: 1; color: "transparent" }
        }
    }
    FocusScope {
        id: topZone
        anchors { left: parent.left; leftMargin: Theme.gutter - Theme.px(8); top: parent.top; topMargin: Theme.px(22) }
        width: topRow.width
        height: topRow.height
        Row {
            id: topRow
            spacing: Theme.px(14)
            Button {
                id: exitBtn
                icon: "back"
                flat: true
                focus: true
                anchors.verticalCenter: parent.verticalCenter
                onActivated: osd.action("exit")
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    text: osd.title
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontTitle
                    font.weight: Font.Bold
                }
                Text {
                    visible: text !== ""
                    text: osd.subtitle
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                }
            }
        }
    }
    Column {
        anchors { right: parent.right; rightMargin: Theme.gutter; top: parent.top; topMargin: Theme.px(26) }
        Text {
            anchors.right: parent.right
            text: Qt.formatTime(clock.now, "hh:mm")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontTitle
            Timer { id: clock; property date now: new Date(); interval: 10000; running: osd.visible; repeat: true; triggeredOnStart: true; onTriggered: now = new Date() }
        }
        Text {
            anchors.right: parent.right
            visible: osd.mpv && osd.mpv.duration > 0
            text: osd.mpv ? qsTr("Ends at %1").arg(Qt.formatTime(new Date(clock.now.getTime() + (osd.mpv.duration - osd.mpv.position) * 1000 / Math.max(0.1, osd.mpv.speed)), "hh:mm")) : ""
            color: Theme.textFaint
            font.family: Theme.font
            font.pixelSize: Theme.fontSmall
        }
        Text {
            anchors.right: parent.right
            text: osd.info
            color: Theme.textFaint
            font.family: Theme.font
            font.pixelSize: Theme.px(11)
        }
    }

    // --- Bottom --------------------------------------------------------------
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Theme.px(220)
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: "#D9000000" }
        }
    }

    FocusScope {
        id: barZone
        anchors { left: parent.left; right: parent.right; bottom: controlsZone.top; leftMargin: Theme.gutter; rightMargin: Theme.gutter; bottomMargin: Theme.px(28) }
        height: Theme.px(30)
        activeFocusOnTab: true
        readonly property real dur: osd.mpv ? osd.mpv.duration : 0
        readonly property real pos: osd.seekPreview >= 0 ? osd.seekPreview : (osd.mpv ? osd.mpv.position : 0)

        // Click the current time to type a time to jump to.
        Text {
            id: posText
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            text: Theme.formatTime(barZone.pos)
            color: posMouse.containsMouse ? Theme.accent : Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            font.features: { "tnum": 1 }
            MouseArea { id: posMouse; anchors { fill: parent; margins: -Theme.px(8) } hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor; onClicked: osd.action("goto") }
        }
        // Click to switch between remaining and total time.
        Text {
            id: durText
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            text: osd.showRemaining ? "-" + Theme.formatTime(barZone.dur - barZone.pos) : Theme.formatTime(barZone.dur)
            color: durMouse.containsMouse ? Theme.accent : Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            font.features: { "tnum": 1 }
            MouseArea { id: durMouse; anchors { fill: parent; margins: -Theme.px(8) } hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor; onClicked: osd.toggleRemaining() }
        }
        Rectangle {
            id: track
            anchors { left: posText.right; right: durText.left; leftMargin: Theme.px(16); rightMargin: Theme.px(16); verticalCenter: parent.verticalCenter }
            height: barZone.activeFocus || seekMouse.containsMouse ? Theme.px(7) : Theme.px(5)
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.25)
            readonly property real frac: barZone.dur > 0 ? Math.min(1, barZone.pos / barZone.dur) : 0
            Rectangle {
                width: parent.width * track.frac
                height: parent.height
                radius: height / 2
                color: Theme.accent
            }
            Repeater {
                model: osd.mpv ? osd.mpv.chapters : []
                Rectangle {
                    visible: barZone.dur > 0 && modelData.time > 1
                    x: parent.width * modelData.time / Math.max(1, barZone.dur) - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.px(3); height: Theme.px(11)
                    color: "#CCFFFFFF"
                }
            }
            Rectangle {
                readonly property real d: barZone.activeFocus ? Theme.px(22) : Theme.px(16)
                x: parent.width * track.frac - d / 2
                anchors.verticalCenter: parent.verticalCenter
                width: d; height: d; radius: d / 2
                color: Theme.text
                border.width: barZone.activeFocus ? Theme.px(3) : 0
                border.color: Theme.accent
            }
            // Target time while scrubbing, with the jump distance.
            Rectangle {
                visible: osd.seekPreview >= 0
                readonly property real cx: parent.width * track.frac
                x: Math.max(-posText.width, Math.min(parent.width - width + durText.width, cx - width / 2))
                y: -height - Theme.px(16)
                width: bubbleCol.implicitWidth + Theme.px(24)
                height: bubbleCol.implicitHeight + Theme.px(12)
                radius: Theme.px(8)
                color: "#F0161A21"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.15)
                Column {
                    id: bubbleCol
                    anchors.centerIn: parent
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Theme.formatTime(osd.seekPreview)
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontTitle
                        font.weight: Font.Bold
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        readonly property real d: osd.mpv ? osd.seekPreview - osd.mpv.position : 0
                        text: (d >= 0 ? "+" : "−") + Theme.formatTime(Math.abs(d))
                        color: Theme.accent
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSmall
                        font.features: { "tnum": 1 }
                    }
                }
            }
            // Click or drag to seek; the video jumps on release.
            MouseArea {
                id: seekMouse
                anchors { fill: parent; topMargin: -Theme.px(12); bottomMargin: -Theme.px(12) }
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                function frac(m) { return Math.max(0, Math.min(1, m.x / track.width)) }
                onPressed: (m) => { barZone.forceActiveFocus(); osd.seekPreview = barZone.dur * frac(m); osd.activity() }
                onPositionChanged: (m) => { if (pressed) { osd.seekPreview = barZone.dur * frac(m); osd.activity() } }
                onReleased: (m) => { osd.mpv.seek(barZone.dur * frac(m), true); osd.seekPreview = -1 }
                onCanceled: osd.seekPreview = -1
            }
        }
    }

    FocusScope {
        id: controlsZone
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: Theme.gutter - Theme.px(4); rightMargin: Theme.gutter - Theme.px(4); bottomMargin: Theme.px(24) }
        height: Theme.px(48)

        readonly property bool paused: osd.mpv && osd.mpv.paused

        // Playback
        Row {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            spacing: Theme.px(8)
            Button { id: playBtn; focus: true; icon: controlsZone.paused ? "play" : "pause"; tip: controlsZone.paused ? qsTr("Play") : qsTr("Pause"); flat: true; onActivated: osd.action("pause") }
            Button { id: back10Btn; icon: "replay"; tip: qsTr("Back 10 s"); flat: true; onActivated: osd.action("back10") }
            Button { id: fwd10Btn; icon: "forward"; tip: qsTr("Forward 10 s"); flat: true; onActivated: osd.action("fwd10") }
            Button { id: chapterPrevBtn; visible: osd.hasChapters; icon: "chapterPrev"; tip: qsTr("Previous chapter"); flat: true; onActivated: osd.action("chapterPrev") }
            Button { id: chapterNextBtn; visible: osd.hasChapters; icon: "chapterNext"; tip: qsTr("Next chapter"); flat: true; onActivated: osd.action("chapterNext") }
            Button { id: nextBtn; visible: osd.hasNext; icon: "nextEpisode"; tip: qsTr("Next episode"); flat: true; onActivated: osd.action("next") }
        }

        // Picture & sound
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: Theme.px(8)
            Button {
                id: gotoBtn
                flat: true
                icon: "clock"
                tip: qsTr("Go to time")
                onActivated: osd.action("goto")
            }
            Button {
                id: volumeBtn
                flat: true
                icon: osd.muted || osd.volume <= 0 ? "mute" : osd.volume < 50 ? "volumeLow" : "volume"
                tip: osd.muted ? qsTr("Muted · A to unmute") : qsTr("▲▼ Volume %1%").arg(Math.round(osd.volume))
                onActivated: osd.action("volume")
            }
            Button { id: subsBtn; flat: true; icon: "subtitles"; text: qsTr("Subtitles"); onActivated: osd.action("subs") }
            Button { id: audioBtn; flat: true; icon: "audio"; text: qsTr("Audio"); onActivated: osd.action("audio") }
        }
    }
}
