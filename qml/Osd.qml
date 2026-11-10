import QtQuick

// Player overlay. Focus zones, top to bottom:
//   top:      Back (exit) button, title, clock
//   times:    current time (A: go to time) and total/remaining (A: switch)
//   bar:      seek bar - ◀▶ seek, A play/pause
//   controls: playback buttons on the left; after-episode, Volume, Subtitles,
//             Audio on the right - ◀▶ move between them, A presses
//   chapters: (files with chapters) ▼ from the buttons slides the bottom up
//             to a row of chapter tiles - ◀▶ choose, A jumps there
// ▲▼ move between zones (on the volume button ▲▼ change the volume).
// B hides the overlay. Keys the overlay doesn't use (Y, X, LB/RB, triggers,
// Space) fall through to the player.
FocusScope {
    id: osd
    property var mpv
    property string title
    property bool shown: false
    property bool hasNext: false
    property bool hasPrev: false
    property real volume: 100
    property bool muted: false
    property real seekPreview: -1      // target while scrubbing (held ◀▶ or mouse drag); -1 = none
    // A seek just committed: mpv reports the old position for a moment
    // while it seeks, so the bar keeps showing the target until mpv is
    // near it (or 800 ms pass), instead of jumping back and forth.
    property real seekHeld: -1
    function endPreview(committed) {
        seekHeld = committed ? seekPreview : -1
        seekPreview = -1
        if (seekHeld >= 0) holdTimer.restart()
    }
    Timer { id: holdTimer; interval: 800; onTriggered: osd.seekHeld = -1 }
    Connections {
        target: osd.mpv
        function onPositionChanged() {
            if (osd.seekHeld >= 0 && Math.abs(osd.mpv.position - osd.seekHeld) < 1.5) osd.seekHeld = -1
        }
    }
    property bool showRemaining: true  // right-hand time: remaining or total
    property string videoPath          // for chapter thumbnails; its file name shows under the title
    property string subtitle           // in place of the file name (the trailer player: "Trailer")
    property bool isEpisode: false
    property bool autoplay: true       // after the episode: play the next one
    property bool showTrackButtons: true  // Subtitles / Audio (off for trailers)
    property bool canGoto: true        // current time opens "Go to time" (off for trailers)
    readonly property Item firstTime: canGoto ? posItem : durItem
    property bool chaptersPeek: false  // opened with the mouse wheel
    property bool chaptersLoaded: false
    readonly property bool chaptersOpen: hasChapters && (chapterList.activeFocus || chaptersPeek)
    onChaptersOpenChanged: if (chaptersOpen) chaptersLoaded = true
    onShownChanged: if (!shown) chaptersPeek = false
    readonly property string zone: topZone.activeFocus ? "top" : timesZone.activeFocus ? "times"
                                 : barZone.activeFocus ? "bar" : controlsZone.activeFocus ? "controls"
                                 : chapterList.activeFocus ? "chapters" : ""
    readonly property bool volumeFocused: volumeBtn.activeFocus
    readonly property bool volumePopupShown: volumePop.shown   // the level bar over the volume button
    signal action(string key)          // pause, back30, fwd30, chapterPrev, chapterNext, prev, next, goto, autoplay, volume, subs, audio, exit
    signal chapterSeek(real time)
    signal seekKey(int dir, bool autoRepeat, int step)   // step: 10 on the bar, 30 on the 30 s buttons
    signal seekRelease()
    signal toggleRemaining()
    signal volumeStep(int dir)
    signal volumeSet(real level)       // 0 to Theme.maxVolume, from the volume pop-up's bar
    signal hideRequested()
    signal edgeRight()                 // ▶ past the last button (the Up next card is there)
    signal activity()

    opacity: shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 180 } }

    readonly property bool hasChapters: mpv && mpv.chapters.length > 1
    // Visible buttons in on-screen order, for ◀▶ navigation.
    readonly property var buttons: {
        var b = []
        if (isEpisode) b.push(autoplayBtn)
        if (hasPrev) b.push(prevBtn)
        if (hasChapters) b.push(chapterPrevBtn)
        b.push(back30Btn, playBtn, fwd30Btn)
        if (hasChapters) b.push(chapterNextBtn)
        if (hasNext) b.push(nextBtn)
        if (volumeBtn.visible) b.push(volumeBtn)
        if (showTrackButtons) b.push(subsBtn, audioBtn)
        return b
    }

    // "top", "bar", "controls", or a button key ("subs", "audio", …).
    function focusZone(z) {
        if (z === "top") exitBtn.forceActiveFocus()
        else if (z === "bar") barZone.forceActiveFocus()
        else if (z === "controls") playBtn.forceActiveFocus()
        else {
            var named = { pause: playBtn, subs: subsBtn, audio: audioBtn, volume: volumeBtn.visible ? volumeBtn : null,
                          next: nextBtn, goto: posItem }
            ;(named[z] || playBtn).forceActiveFocus()
        }
    }
    property Item lastButton: playBtn
    function focusChapters() {
        for (var k = 0; k < buttons.length; ++k) if (buttons[k].activeFocus) lastButton = buttons[k]
        chaptersLoaded = true   // the model first: setting it later resets the index to 0
        var cur = osd.mpv ? osd.mpv.chapter : 0
        chapterList.currentIndex = Math.max(0, cur)
        chapterList.positionViewAtIndex(chapterList.currentIndex, ListView.Center)
        chapterList.forceActiveFocus()
    }
    function focusLastButton() { buttons[buttons.length - 1].forceActiveFocus() }
    function moveButton(dir) {
        var list = buttons
        var i = -1
        for (var k = 0; k < list.length; ++k) if (list[k].activeFocus) i = k
        if (dir > 0 && i === list.length - 1) { osd.edgeRight(); return }
        var j = Math.max(0, Math.min(list.length - 1, i + dir))
        list[j].forceActiveFocus()
    }

    Keys.onPressed: (e) => {
        osd.activity()
        switch (e.key) {
        case Qt.Key_Escape: case Qt.Key_Back: case Qt.Key_Backspace:
            if (!e.isAutoRepeat) osd.hideRequested()
            break
        case Qt.Key_Left: case Qt.Key_Right:
            var dir = e.key === Qt.Key_Left ? -1 : 1
            if (zone === "bar") osd.seekKey(dir, e.isAutoRepeat, 10)
            else if (zone === "controls") moveButton(dir)
            else if (zone === "times") (dir < 0 ? firstTime : durItem).forceActiveFocus()
            break   // in "chapters" the list moves itself
        case Qt.Key_Up:
            if (volumeFocused) osd.volumeStep(1)
            else if (zone === "chapters") lastButton.forceActiveFocus()
            else if (zone === "controls") focusZone("bar")
            else if (zone === "bar") firstTime.forceActiveFocus()
            else if (zone === "times") focusZone("top")
            break
        case Qt.Key_Down:
            if (volumeFocused) osd.volumeStep(-1)
            else if (zone === "top") firstTime.forceActiveFocus()
            else if (zone === "times") focusZone("bar")
            else if (zone === "bar") focusZone("controls")
            else if (zone === "controls" && hasChapters) focusChapters()
            break
        case Qt.Key_Return: case Qt.Key_Enter:
            if (e.isAutoRepeat) break
            if (zone === "bar") osd.action("pause")
            else if (posItem.activeFocus && canGoto) osd.action("goto")
            else if (durItem.activeFocus) osd.toggleRemaining()
            else if (zone === "chapters" && osd.mpv.chapters[chapterList.currentIndex])
                osd.chapterSeek(osd.mpv.chapters[chapterList.currentIndex].time)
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
    // Dark enough behind both lines (title and file name) on bright video:
    // nearly solid down to their baseline, then a long fade.
    Scrim {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: Theme.px(200)
        tone: "black"
        from: 0.85
        start: 0.3
    }
    FocusScope {
        id: topZone
        anchors { left: parent.left; leftMargin: Theme.gutter - Theme.px(8); top: parent.top; topMargin: Math.max(Theme.px(22), Theme.safeY) }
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
                    font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
                    font.weight: Font.Bold
                }
                // The file itself, for telling versions apart (as "Ends at").
                Text {
                    visible: text !== ""
                    width: Math.min(implicitWidth, osd.width * 0.55)
                    text: osd.subtitle || osd.videoPath.split("/").pop()
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                    elide: Text.ElideMiddle
                }
            }
        }
    }
    Column {
        anchors { right: parent.right; rightMargin: Theme.gutter; top: parent.top; topMargin: Math.max(Theme.px(26), Theme.safeY + Theme.px(4)) }
        Text {
            anchors.right: parent.right
            text: Qt.formatTime(clock.now, "hh:mm")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontTitle
            font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
            Timer { id: clock; property date now: new Date(); interval: 10000; running: osd.visible; repeat: true; triggeredOnStart: true; onTriggered: now = new Date() }
        }
        Text {
            anchors.right: parent.right
            visible: osd.mpv && osd.mpv.duration > 0
            // Rests while the overlay is hidden, like the times below.
            text: osd.mpv && osd.visible ? qsTr("Ends at %1").arg(Qt.formatTime(new Date(clock.now.getTime() + (osd.mpv.duration - osd.mpv.position) * 1000 / Math.max(0.1, osd.mpv.speed)), "hh:mm")) : ""
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
        }
    }

    // --- Bottom: times, seek bar, buttons, chapters -------------------------
    // One block that slides up to reveal the chapter row.
    Scrim {
        y: bottomBar.y - Theme.px(110)
        width: parent.width
        height: parent.height - y
        tone: "black"
        from: 0
        to: 0.9
        // Dark well before the controls, then even to the bottom edge.
        end: Math.min(1, Theme.px(200) / Math.max(1, height))
    }

    Item {
        id: bottomBar
        width: parent.width
        // The last 24 px is the bottom edge; a TV's safe area may want more.
        readonly property real baseH: Theme.px(26 + 8 + 30 + 18 + 48) + Math.max(Theme.px(24), Theme.safeY)
        readonly property real stripH: osd.hasChapters ? Theme.px(210) : 0
        height: baseH + stripH
        y: osd.height - baseH - (osd.chaptersOpen ? stripH : 0)
        Behavior on y { NumberAnimation { duration: Theme.move(280); easing.type: Easing.OutCubic } }

        // Wheel down over the controls opens the chapters, up closes them.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: (w) => {
                if (!osd.hasChapters) { w.accepted = false; return }
                osd.chaptersPeek = w.angleDelta.y < 0
                osd.activity()
            }
        }

        readonly property real dur: osd.mpv ? osd.mpv.duration : 0
        // Follows playback only while the overlay shows: the times and the
        // bar under it needn't update four times a second when hidden.
        readonly property real pos: osd.seekPreview >= 0 ? osd.seekPreview
                                  : osd.seekHeld >= 0 ? osd.seekHeld
                                  : (osd.mpv && osd.visible ? osd.mpv.position : 0)

        // Times above the bar. A / click on the current time: go to a time;
        // on the right-hand time: switch between total and remaining.
        FocusScope {
            id: timesZone
            x: Theme.gutter
            // Lowered so the times share a line with the seek pop-up's time
            // (both centred 30 px above the bar's middle).
            y: Theme.px(6)
            width: parent.width - Theme.gutter * 2
            height: Theme.px(26)

            component TimeChip: FocusScope {
                id: chip
                property string text
                property bool dim: false
                property bool interactive: true
                signal clicked()
                width: chipText.implicitWidth + Theme.px(16)
                height: parent.height
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: chip.activeFocus ? Theme.text : (chipMouse.containsMouse && app.hoverAt(chipMouse)) ? Theme.fillSelected : "transparent"
                }
                Text {
                    id: chipText
                    anchors.centerIn: parent
                    text: chip.text
                    color: chip.activeFocus ? Theme.bg : chip.dim ? Theme.textDim : Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                    font.weight: chip.activeFocus ? Font.DemiBold : Font.Normal
                    font.features: { "tnum": 1 }
                }
                MouseArea {
                    id: chipMouse
                    enabled: chip.interactive
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { chip.forceActiveFocus(); chip.clicked() }
                }
            }
            TimeChip {
                id: posItem
                x: -Theme.px(8)
                focus: osd.canGoto
                interactive: osd.canGoto
                text: Theme.formatTime(bottomBar.pos)
                onClicked: osd.action("goto")
            }
            TimeChip {
                id: durItem
                focus: !osd.canGoto
                anchors.right: parent.right
                anchors.rightMargin: -Theme.px(8)
                dim: true
                text: osd.showRemaining ? "-" + Theme.formatTime(bottomBar.dur - bottomBar.pos) : Theme.formatTime(bottomBar.dur)
                onClicked: osd.toggleRemaining()
            }
        }

        SeekBar {
            id: barZone
            overlay: osd
            bar: bottomBar
            timesRow: timesZone
        }

        FocusScope {
            id: controlsZone
            x: Theme.gutter - Theme.px(4)
            y: barZone.y + barZone.height + Theme.px(18)
            width: parent.width - (Theme.gutter - Theme.px(4)) * 2
            height: Theme.px(48)

            readonly property bool paused: osd.mpv && osd.mpv.paused

            // After this episode: play the next one or stop (at the left edge,
            // out of the transport cluster so that stays symmetric).
            Button {
                id: autoplayBtn
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                visible: osd.isEpisode
                flat: true
                icon: osd.autoplay ? "autoplay" : "stopAfter"
                tip: osd.autoplay ? qsTr("After this episode: play the next") : qsTr("After this episode: stop")
                tipDelay: 0   // a live value: shown as soon as you move here
                onActivated: osd.action("autoplay")
            }

            // Transport, centered on Play: the small jumps (30 s) beside it,
            // chapters outside them, episodes outermost. Both chapter slots
            // go together (no chapters: no gap beside the 30 s buttons); an
            // episode button that doesn't apply (first or last episode) keeps
            // its slot, which is at the outer edge, so Play never moves.
            Row {
                anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
                spacing: Theme.px(8)
                component Slot: Item { width: Theme.px(44); height: Theme.px(44) }
                Slot { Button { id: prevBtn; anchors.centerIn: parent; visible: osd.hasPrev; icon: "prevEpisode"; tip: qsTr("Previous episode"); flat: true; onActivated: osd.action("prev") } }
                Slot { visible: osd.hasChapters; Button { id: chapterPrevBtn; anchors.centerIn: parent; visible: osd.hasChapters; icon: "chapterPrev"; tip: qsTr("Previous chapter"); flat: true; onActivated: osd.action("chapterPrev") } }
                // Hold the 30 s buttons to scrub like ◀▶ on the bar.
                Slot {
                    Button {
                        id: back30Btn
                        anchors.centerIn: parent
                        icon: "back30"; tip: qsTr("Back 30 s"); flat: true; holdKeys: true
                        onActivated: osd.action("back30")
                        onKeyHeld: (rep) => { osd.activity(); osd.seekKey(-1, rep, 30) }
                        onKeyReleased: osd.seekRelease()
                    }
                }
                Slot { Button { id: playBtn; anchors.centerIn: parent; focus: true; icon: controlsZone.paused ? "play" : "pause"; tip: controlsZone.paused ? qsTr("Play") : qsTr("Pause"); flat: true; onActivated: osd.action("pause") } }
                Slot {
                    Button {
                        id: fwd30Btn
                        anchors.centerIn: parent
                        icon: "fwd30"; tip: qsTr("Forward 30 s"); flat: true; holdKeys: true
                        onActivated: osd.action("fwd30")
                        onKeyHeld: (rep) => { osd.activity(); osd.seekKey(1, rep, 30) }
                        onKeyReleased: osd.seekRelease()
                    }
                }
                Slot { visible: osd.hasChapters; Button { id: chapterNextBtn; anchors.centerIn: parent; visible: osd.hasChapters; icon: "chapterNext"; tip: qsTr("Next chapter"); flat: true; onActivated: osd.action("chapterNext") } }
                Slot { Button { id: nextBtn; anchors.centerIn: parent; visible: osd.hasNext; icon: "nextEpisode"; tip: qsTr("Next episode"); flat: true; onActivated: osd.action("next") } }
            }

            // Picture & sound
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Theme.px(8)
                // Volume: focused, a level bar pops up above the button
                // (▲▼ change it, A mutes) instead of a text tip.
                Button {
                    id: volumeBtn
                    visible: app.volumeButton
                    flat: true
                    icon: osd.muted || osd.volume <= 0 ? "mute" : osd.volume < 50 ? "volumeLow" : "volume"
                    onActivated: osd.action("volume")

                    VolumePopup {
                        id: volumePop
                        overlay: osd
                        button: volumeBtn
                    }
                }
                Button { id: subsBtn; visible: osd.showTrackButtons; flat: true; icon: "subtitles"; text: qsTr("Subtitles"); onActivated: osd.action("subs") }
                Button { id: audioBtn; visible: osd.showTrackButtons; flat: true; icon: "audio"; text: qsTr("Audio"); onActivated: osd.action("audio") }
            }
        }

        // Chapter tiles with a frame from the start of each chapter.
        ChapterStrip {
            id: chapterList
            overlay: osd
            bar: bottomBar
            buttonsRow: controlsZone
        }
    }
}
