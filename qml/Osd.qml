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
    signal action(string key)          // pause, back10, fwd10, chapterPrev, chapterNext, next, goto, autoplay, volume, subs, audio, exit
    signal chapterSeek(real time)
    signal seekKey(int dir, bool autoRepeat)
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
        var b = [playBtn, back10Btn, fwd10Btn]
        if (hasChapters) b.push(chapterPrevBtn, chapterNextBtn)
        if (hasNext) b.push(nextBtn)
        if (isEpisode) b.push(autoplayBtn)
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
            osd.hideRequested(); break
        case Qt.Key_Left: case Qt.Key_Right:
            var dir = e.key === Qt.Key_Left ? -1 : 1
            if (zone === "bar") osd.seekKey(dir, e.isAutoRepeat)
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

        FocusScope {
            id: barZone
            x: Theme.gutter
            y: timesZone.height + Theme.px(8)
            width: parent.width - Theme.gutter * 2
            height: Theme.px(30)
            activeFocusOnTab: true

            Rectangle {
                id: track
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                height: barZone.activeFocus || (seekMouse.containsMouse && app.hoverAt(seekMouse)) ? Theme.px(7) : Theme.px(5)
                radius: height / 2
                color: Theme.track
                readonly property real frac: bottomBar.dur > 0 ? Math.min(1, bottomBar.pos / bottomBar.dur) : 0
                // White at rest; the accent while the bar is focused (or
                // hovered), when it is the thing being used.
                Rectangle {
                    width: parent.width * track.frac
                    height: parent.height
                    radius: height / 2
                    color: barZone.activeFocus || (seekMouse.containsMouse && app.hoverAt(seekMouse)) ? Theme.accent : Theme.text
                    Behavior on color { ColorAnimation { duration: Theme.anim } }
                }
                Repeater {
                    model: osd.mpv ? osd.mpv.chapters : []
                    Rectangle {
                        visible: bottomBar.dur > 0 && modelData.time > 1
                        x: parent.width * modelData.time / Math.max(1, bottomBar.dur) - width / 2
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
                // While scrubbing: the target time, with how far it jumps beside
                // it in a quieter tone. With a mouse over the bar (not pressed):
                // the time under the pointer. A small single-line pill.
                Rectangle {
                    id: bubble
                    readonly property bool scrubbing: osd.seekPreview >= 0
                    readonly property bool hovering: !scrubbing && seekMouse.containsMouse && app.hoverAt(seekMouse) && bottomBar.dur > 0
                    readonly property real at: scrubbing ? osd.seekPreview : bottomBar.dur * Math.max(0, Math.min(1, seekMouse.mouseX / track.width))
                    visible: scrubbing || hovering
                    readonly property real cx: scrubbing ? parent.width * track.frac : seekMouse.mouseX
                    x: Math.max(0, Math.min(parent.width - width, cx - width / 2))
                    // Centred 30 px above the bar's middle, level with the times
                    // at its ends (whatever the bar's own height, focused or not).
                    y: track.height / 2 - Theme.px(30) - height / 2
                    width: bubbleRow.implicitWidth + Theme.px(20)
                    height: Theme.px(30)
                    radius: height / 2
                    color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.9)
                    border.width: 1
                    border.color: Theme.hairline
                    Row {
                        id: bubbleRow
                        anchors.centerIn: parent
                        spacing: Theme.px(8)
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Theme.formatTime(bubble.at)
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: Theme.fontBody
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: bubble.scrubbing
                            readonly property real d: osd.mpv ? osd.seekPreview - osd.mpv.position : 0
                            text: (d >= 0 ? "+" : "−") + Theme.formatTime(Math.abs(d))
                            color: Theme.textDim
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
                    onPressed: (m) => { barZone.forceActiveFocus(); osd.seekPreview = bottomBar.dur * frac(m); osd.activity() }
                    onPositionChanged: (m) => { if (pressed) { osd.seekPreview = bottomBar.dur * frac(m); osd.activity() } }
                    onReleased: (m) => { osd.seekPreview = bottomBar.dur * frac(m); osd.mpv.seek(osd.seekPreview, true); osd.endPreview(true) }
                    onCanceled: osd.endPreview(false)
                }
            }
        }

        FocusScope {
            id: controlsZone
            x: Theme.gutter - Theme.px(4)
            y: barZone.y + barZone.height + Theme.px(18)
            width: parent.width - (Theme.gutter - Theme.px(4)) * 2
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
                // What happens when the episode ends: play the next one or stop.
                Button {
                    id: autoplayBtn
                    visible: osd.isEpisode
                    flat: true
                    icon: osd.autoplay ? "autoplay" : "stopAfter"
                    tip: osd.autoplay ? qsTr("After this episode: play the next") : qsTr("After this episode: stop")
                    tipDelay: 0   // a live value: shown as soon as you move here
                    onActivated: osd.action("autoplay")
                }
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

                    Rectangle {
                        id: volumePop
                        readonly property bool shown: volumeBtn.activeFocus || (volumeBtn.hovered && volMouse.containsMouse) || volMouse.containsMouse
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.top; bottomMargin: Theme.px(10) }
                        width: Theme.px(44)
                        height: Theme.px(168)
                        radius: width / 2
                        color: "#F0161A21"
                        border.width: 1
                        border.color: Theme.hairline
                        visible: opacity > 0
                        opacity: shown ? 1 : 0
                        scale: shown || Theme.reduceMotion ? 1 : 0.94
                        transformOrigin: Item.Bottom
                        Behavior on opacity { NumberAnimation { duration: volumePop.shown ? 150 : 100 } }
                        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        Text {
                            id: volText
                            anchors { top: parent.top; topMargin: Theme.px(10); horizontalCenter: parent.horizontalCenter }
                            text: osd.muted ? "—" : Math.round(osd.volume)
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSmall
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                        // The level: muted shows the track empty, the set level kept faint.
                        Rectangle {
                            id: volTrack
                            anchors { top: volText.bottom; topMargin: Theme.px(8); bottom: parent.bottom; bottomMargin: Theme.px(16)
                                      horizontalCenter: parent.horizontalCenter }
                            width: Theme.px(6)
                            radius: width / 2
                            color: Theme.track
                            Rectangle {
                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                height: parent.height * Math.min(1, osd.volume / Theme.maxVolume)
                                radius: width / 2
                                color: osd.muted ? Theme.textFaint : Theme.text
                                Behavior on height { NumberAnimation { duration: 100 } }
                            }
                        }
                        // Mouse: click or drag along the bar to set it.
                        MouseArea {
                            id: volMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            function setAt(y) {
                                var p = volTrack.mapFromItem(volMouse, 0, y).y
                                var v = Math.round(Math.max(0, Math.min(1, 1 - p / volTrack.height)) * Theme.maxVolume)
                                osd.volumeSet(v)
                            }
                            onPressed: (m) => setAt(m.y)
                            onPositionChanged: (m) => { if (pressed) setAt(m.y) }
                            onWheel: (w) => osd.volumeStep(w.angleDelta.y > 0 ? 1 : -1)
                        }
                    }
                }
                Button { id: subsBtn; visible: osd.showTrackButtons; flat: true; icon: "subtitles"; text: qsTr("Subtitles"); onActivated: osd.action("subs") }
                Button { id: audioBtn; visible: osd.showTrackButtons; flat: true; icon: "audio"; text: qsTr("Audio"); onActivated: osd.action("audio") }
            }
        }

        // Chapter tiles with a frame from the start of each chapter.
        ListView {
            id: chapterList
            y: controlsZone.y + controlsZone.height + Theme.px(28)
            width: parent.width
            height: bottomBar.stripH - Theme.px(36)
            orientation: ListView.Horizontal
            spacing: Theme.px(16)
            leftMargin: Theme.gutter
            rightMargin: Theme.gutter
            clip: false
            visible: osd.hasChapters
            model: osd.chaptersLoaded && osd.mpv ? osd.mpv.chapters : []
            // New chapters (first peek with the wheel, next episode): start at the playing one.
            onCountChanged: if (count > 0 && !activeFocus) {
                currentIndex = Math.max(0, Math.min(count - 1, osd.mpv ? osd.mpv.chapter : 0))
                positionViewAtIndex(currentIndex, ListView.Center)
            }
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: Theme.gutter
            preferredHighlightEnd: width - Theme.gutter - Theme.px(220)
            highlightMoveDuration: 200
            delegate: Item {
                id: chapterTile
                required property int index
                required property var modelData
                readonly property bool isCurrent: ListView.isCurrentItem && chapterList.activeFocus
                readonly property bool isPlaying: osd.mpv && osd.mpv.chapter === index
                property string thumb: ""
                width: Theme.px(220)
                height: chapterList.height
                Component.onCompleted: thumb = library.chapterThumb(osd.videoPath, modelData.time)
                Connections {
                    target: library
                    function onChapterThumbReady(path, seconds, url) {
                        if (path === osd.videoPath && Math.abs(seconds - chapterTile.modelData.time) < 0.5) chapterTile.thumb = url
                    }
                }
                Rectangle {
                    id: frame
                    width: parent.width
                    height: width * 9 / 16
                    radius: Theme.radius
                    color: Theme.surface
                    scale: chapterTile.isCurrent ? 1.06 : (tileMouse.containsMouse && app.hoverAt(tileMouse)) ? 1.03 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.move(Theme.anim) } }
                    Image {
                        anchors.fill: parent
                        source: chapterTile.thumb
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: width * Screen.devicePixelRatio // not the full video frame
                    }
                    Badge {
                        kind: "current"
                        text: qsTr("Now")
                        shown: chapterTile.isPlaying
                        anchors { top: parent.top; right: parent.right; margins: Theme.px(6) }
                    }
                    Rectangle {
                        anchors { fill: parent; margins: -Theme.px(3) }
                        radius: Theme.radius + Theme.px(3)
                        color: "transparent"
                        border.width: Theme.px(3)
                        border.color: Theme.text
                        visible: chapterTile.isCurrent
                    }
                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { chapterList.currentIndex = chapterTile.index; osd.chapterSeek(chapterTile.modelData.time) }
                    }
                }
                Column {
                    anchors { top: frame.bottom; topMargin: Theme.px(10); left: parent.left; right: parent.right }
                    Text {
                        width: parent.width
                        text: chapterTile.modelData.title || qsTr("Chapter %1").arg(chapterTile.index + 1)
                        color: chapterTile.isCurrent ? Theme.text : Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSmall
                        font.weight: chapterTile.isCurrent ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }
                    Text {
                        text: Theme.formatTime(chapterTile.modelData.time)
                        color: Theme.textFaint
                        font.family: Theme.font
                        font.pixelSize: Theme.fontCaption
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }
    }
}
