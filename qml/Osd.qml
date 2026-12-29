import QtQuick

FocusScope {
    id: osd
    property MpvItem mpv
    property string title
    property bool shown: false
    property bool hasNext: false
    property bool hasPrev: false
    property real volume: 100
    property bool muted: false
    property real seekPreview: -1
    readonly property alias pictureShown: barZone.pictureShown
    function keepPicture() {
        if (holdTimer.running) holdTimer.restart()
        barZone.picture.keep()
    }
    function dropPicture() { barZone.picture.drop() }
    // mpv reports the old position while it seeks: keep the target until it is near, or for a second. The
    // picture stays with it, so this is the longer one.
    property real seekHeld: -1
    function endPreview(committed) {
        seekHeld = committed ? seekPreview : -1
        seekPreview = -1
        if (seekHeld >= 0) holdTimer.restart()
    }
    Timer { id: holdTimer; interval: 1000; onTriggered: osd.seekHeld = -1 }
    Connections {
        target: osd.mpv
        function onPositionChanged() {
            if (osd.seekHeld >= 0 && Math.abs(osd.mpv.position - osd.seekHeld) < 1.5) osd.seekHeld = -1
        }
    }
    property bool showRemaining: true
    property string videoPath
    property var files: []
    function fileAt(seconds) {
        let f = { path: videoPath, start: 0 }
        for (const x of files) if (seconds >= x.start) f = x
        return f
    }
    property string subtitle
    property bool isEpisode: false
    property bool autoplay: true
    property bool showTrackButtons: true
    property bool showSubsButton: false
    property string qualityText: ""
    property bool canGoto: true
    readonly property Item firstTime: canGoto ? posItem : durItem
    property bool chaptersPeek: false
    property bool chaptersLoaded: false
    readonly property int chapterFocus: chapterList.activeFocus ? chapterList.currentIndex : -1
    readonly property bool chaptersOpen: hasChapters && (chapterList.activeFocus || chaptersPeek)
    onChaptersOpenChanged: if (chaptersOpen) chaptersLoaded = true
    onShownChanged: if (!shown) chaptersPeek = false
    readonly property string zone: topZone.activeFocus ? "top" : timesZone.activeFocus ? "times"
                                 : barZone.activeFocus ? "bar" : controlsZone.activeFocus ? "controls"
                                 : chapterList.activeFocus ? "chapters" : ""
    readonly property bool volumeFocused: volumeBtn.activeFocus
    readonly property bool volumePopupShown: volumePop.shown
    property bool fill: false
    signal action(string key)
    signal seekTo(real time)
    signal seekKey(int dir, bool autoRepeat, int step)
    signal seekRelease(int dir)
    signal toggleRemaining()
    signal volumeStep(int dir)
    signal volumeSet(real level)
    signal hideRequested()
    signal edgeRight()
    property bool cardAbove: false
    property var marks: []
    signal edgeUp()
    signal activity()

    opacity: shown ? 1 : 0
    visible: opacity > 0
    Fade on opacity { duration: Theme.dur.enter }

    readonly property bool hasChapters: mpv && mpv.chapters.length > 1
    readonly property var buttons: {
        const b = []
        if (showTrackButtons) b.push(pictureBtn)
        if (isEpisode) b.push(autoplayBtn)
        if (app.volumeButton) b.push(volumeBtn)   // not visible: that is false while the overlay fades in
        if (hasPrev) b.push(prevBtn)
        if (hasChapters) b.push(chapterPrevBtn)
        b.push(back30Btn, playBtn, fwd30Btn)
        if (hasChapters) b.push(chapterNextBtn)
        if (hasNext) b.push(nextBtn)
        if (qualityText !== "") b.push(qualityBtn)
        if (showTrackButtons || showSubsButton) b.push(subsBtn)
        if (showTrackButtons) b.push(audioBtn)
        return b
    }

    function focusZone(z) {
        if (z === "top") exitBtn.forceActiveFocus()
        else if (z === "bar") barZone.forceActiveFocus()
        else if (z === "controls") playBtn.forceActiveFocus()
        else {
            const named = { pause: playBtn, picture: pictureBtn, subs: subsBtn, quality: qualityBtn, audio: audioBtn, volume: app.volumeButton ? volumeBtn : null,
                          next: nextBtn, goto: posItem }
            ;(named[z] || playBtn).forceActiveFocus()
        }
    }
    property Item lastButton: playBtn
    function focusChapters() {
        for (let k = 0; k < buttons.length; ++k) if (buttons[k].activeFocus) lastButton = buttons[k]
        chaptersLoaded = true   // the model first: setting it later resets the index
        const cur = osd.mpv ? osd.mpv.chapter : 0
        chapterList.currentIndex = Math.max(0, cur)
        chapterList.positionViewAtIndex(chapterList.currentIndex, ListView.Center)
        chapterList.forceActiveFocus()
    }
    function focusLastButton() { buttons[buttons.length - 1].forceActiveFocus() }
    function moveButton(dir) {
        const list = buttons
        let i = -1
        for (let k = 0; k < list.length; ++k) if (list[k].activeFocus) i = k
        if (dir > 0 && i === list.length - 1) { osd.edgeRight(); return }
        const j = Math.max(0, Math.min(list.length - 1, i + dir))
        list[j].forceActiveFocus()
    }

    Keys.onPressed: (e) => {
        osd.activity()
        switch (e.key) {
        case Qt.Key_Escape: case Qt.Key_Back: case Qt.Key_Backspace:
            if (!e.isAutoRepeat) osd.hideRequested()
            break
        case Qt.Key_Left: case Qt.Key_Right:
            const dir = e.key === Qt.Key_Left ? -1 : 1
            if (zone === "bar") osd.seekKey(dir, e.isAutoRepeat, 10)
            else if (zone === "controls") moveButton(dir)
            else if (zone === "times") (dir < 0 ? firstTime : durItem).forceActiveFocus()
            break
        case Qt.Key_Up:
            if (volumeFocused) osd.volumeStep(1)
            else if (zone === "chapters") lastButton.forceActiveFocus()
            else if (zone === "controls") focusZone("bar")
            else if (zone === "bar") { if (cardAbove) osd.edgeUp(); else firstTime.forceActiveFocus() }
            else if (zone === "times") focusZone("top")
            break
        case Qt.Key_Down:
            if (volumeFocused) osd.volumeStep(-1)
            else if (zone === "top") firstTime.forceActiveFocus()
            else if (zone === "times") focusZone("bar")
            else if (zone === "bar") focusZone("controls")
            else if (zone === "controls" && hasChapters) focusChapters()
            break
        case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space:
            if (e.isAutoRepeat) break
            if (zone === "bar") osd.action("pause")
            else if (posItem.activeFocus && canGoto) osd.action("goto")
            else if (durItem.activeFocus) osd.toggleRemaining()
            else if (zone === "chapters" && osd.mpv.chapters[chapterList.currentIndex])
                osd.seekTo(osd.mpv.chapters[chapterList.currentIndex].time)
            break
        default:
            return
        }
        e.accepted = true
    }
    Keys.onReleased: (e) => {
        if ((e.key === Qt.Key_Left || e.key === Qt.Key_Right) && !e.isAutoRepeat) {
            osd.seekRelease(e.key === Qt.Key_Left ? -1 : 1)
            e.accepted = true
        }
    }

    Scrim {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: Theme.px(200)
        tone: "black"
        from: 0.85
        start: 0.3
    }
    FocusScope {
        id: topZone
        anchors { left: parent.left; leftMargin: Theme.gutter - Theme.pad(8); top: parent.top; topMargin: Math.max(Theme.gap(22), Theme.safeY) }
        width: topRow.width
        height: topRow.height
        Row {
            id: topRow
            spacing: Theme.pad(14)
            Button {
                id: exitBtn
                icon.name: "back"
            accessibleName: qsTr("Back")
                quiet: true
                focus: true
                anchors.verticalCenter: parent.verticalCenter
                onActivated: osd.action("exit")
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Label {
                    role: "title"
                    width: Math.min(implicitWidth, Math.round(osd.width * 0.55))
                    text: osd.title
                    elide: Text.ElideRight
                }
                Label {
                    role: "body"
                    visible: text !== ""
                    width: Math.min(implicitWidth, Math.round(osd.width * 0.55))
                    text: osd.subtitle || osd.fileAt(osd.mpv && osd.visible ? osd.mpv.position : 0).path.split("/").pop()
                    color: Theme.textDim
                    elide: Text.ElideMiddle
                }
            }
        }
    }
    Column {
        anchors { right: parent.right; rightMargin: Theme.gutter; top: parent.top; topMargin: Math.max(Theme.gap(26), Theme.safeY + Theme.pad(4)) }
        Label {
            role: "title"
            font.weight: Font.Normal
            anchors.right: parent.right
            text: Qt.formatTime(clock.now, "hh:mm")
            Timer { id: clock; property date now: new Date(); interval: 10000; running: osd.visible; repeat: true; triggeredOnStart: true; onTriggered: now = new Date() }
        }
        Label {
            role: "body"
            anchors.right: parent.right
            visible: osd.mpv && osd.mpv.duration > 0
            text: osd.mpv && osd.visible ? qsTr("Ends at %1").arg(Qt.formatTime(new Date(clock.now.getTime() + (osd.mpv.duration - osd.mpv.position) * 1000 / Math.max(0.1, osd.mpv.speed)), "hh:mm")) : ""
            color: Theme.textDim
        }
    }

    Scrim {
        y: bottomBar.y - Theme.px(110)
        width: parent.width
        height: parent.height - y
        tone: "black"
        from: 0
        to: 0.9
        end: Math.min(1, Theme.px(200) / Math.max(1, height))
    }

    Item {
        id: bottomBar
        width: parent.width
        readonly property real baseH: Theme.px(26 + 8 + 30 + 18 + 48) + Math.max(Theme.px(36), Theme.safeY + Theme.px(22))
        readonly property real stripH: osd.hasChapters ? Theme.px(210) : 0
        height: baseH + stripH
        y: osd.height - baseH - (osd.chaptersOpen ? stripH : 0)
        Behavior on y { NumberAnimation { duration: Theme.move(Theme.dur.travel); easing.type: Easing.OutCubic } }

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
        // Only while shown: it would update four times a second.
        readonly property real pos: osd.seekPreview >= 0 ? osd.seekPreview
                                  : osd.seekHeld >= 0 ? osd.seekHeld
                                  : (osd.mpv && osd.visible ? osd.mpv.position : 0)

        FocusScope {
            id: timesZone
            x: Theme.gutter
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
                    color: chip.activeFocus ? Theme.text : (chipMouse.hovering) ? Theme.fillSelected : "transparent"
                }
                Label {
                    id: chipText
                    role: "body"
                    anchors.centerIn: parent
                    text: chip.text
                    color: chip.activeFocus ? Theme.bg : chip.dim ? Theme.textDim : Theme.text
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
                TapArea {
                    id: chipMouse
                    enabled: chip.interactive
                    anchors.fill: parent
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
            x: Theme.gutter - Theme.pad(4)
            y: barZone.y + barZone.height + Theme.px(18)
            width: parent.width - (Theme.gutter - Theme.pad(4)) * 2
            height: Theme.controlH + Theme.pad(4)

            readonly property bool paused: osd.mpv && osd.mpv.paused

            // At the left, so the transport stays symmetric.
            Row {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                spacing: Theme.pad(8)
                Button {
                    id: pictureBtn
                    visible: osd.showTrackButtons
                    icon.name: osd.fill ? "fill" : "fit"
                    tip: osd.fill ? qsTr("Picture: Fill") : qsTr("Picture: Fit")
                    tipDelay: 0
                    tipLeft: true
                    onActivated: osd.action("picture")
                }
                Button {
                    id: autoplayBtn
                    visible: osd.isEpisode
                    icon.name: osd.autoplay ? "autoplay" : "stopAfter"
                    tip: osd.autoplay ? qsTr("Next episode plays on its own") : qsTr("Playback stops after this episode")
                    tipDelay: 0
                    tipLeft: true
                    onActivated: osd.action("autoplay")
                }
                Button {
                    id: volumeBtn
                    visible: app.volumeButton
                    accessibleName: qsTr("Volume")
                    icon.name: osd.muted || osd.volume <= 0 ? "mute" : osd.volume < 50 ? "volumeLow" : "volume"
                    onActivated: osd.action("volume")

                    VolumePopup {
                        id: volumePop
                        overlay: osd
                        button: volumeBtn
                    }
                }
            }

            // A button that does not apply keeps its slot, so Play never moves.
            Row {
                anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
                spacing: Theme.pad(8)
                component Slot: Item { width: Theme.controlH; height: Theme.controlH + Theme.pad(12) }
                Slot { Button { id: prevBtn; anchors.centerIn: parent; visible: osd.hasPrev; icon.name: "prevEpisode"; tip: qsTr("Previous episode"); onActivated: osd.action("prev") } }
                Slot { visible: osd.hasChapters; Button { id: chapterPrevBtn; anchors.centerIn: parent; visible: osd.hasChapters; icon.name: "chapterPrev"; tip: qsTr("Previous chapter"); onActivated: osd.action("chapterPrev") } }
                Slot {
                    Button {
                        id: back30Btn
                        anchors.centerIn: parent
                        icon.name: "back30"; tip: qsTr("Back 30 s"); holdKeys: true
                        onActivated: osd.action("back30")
                        onKeyHeld: (rep) => { osd.activity(); osd.seekKey(-1, rep, 30) }
                        onKeyReleased: osd.seekRelease(-1)
                    }
                }
                Slot {
                    width: Theme.controlH + Theme.pad(12)
                    Button { id: playBtn; anchors.centerIn: parent; focus: true; implicitHeight: Theme.controlH + Theme.pad(12); iconSize: Theme.px(30); tipGap: Theme.pad(4); icon.name: controlsZone.paused ? "play" : "pause"; tip: controlsZone.paused ? qsTr("Play") : qsTr("Pause"); onActivated: osd.action("pause") }
                }
                Slot {
                    Button {
                        id: fwd30Btn
                        anchors.centerIn: parent
                        icon.name: "fwd30"; tip: qsTr("Forward 30 s"); holdKeys: true
                        onActivated: osd.action("fwd30")
                        onKeyHeld: (rep) => { osd.activity(); osd.seekKey(1, rep, 30) }
                        onKeyReleased: osd.seekRelease(1)
                    }
                }
                Slot { visible: osd.hasChapters; Button { id: chapterNextBtn; anchors.centerIn: parent; visible: osd.hasChapters; icon.name: "chapterNext"; tip: qsTr("Next chapter"); onActivated: osd.action("chapterNext") } }
                Slot { Button { id: nextBtn; anchors.centerIn: parent; visible: osd.hasNext; icon.name: "nextEpisode"; tip: qsTr("Next episode"); onActivated: osd.action("next") } }
            }

            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Theme.pad(8)
                Button { id: qualityBtn; visible: osd.qualityText !== ""; icon.name: "tv"; text: osd.qualityText; onActivated: osd.action("quality") }
                Button { id: subsBtn; visible: osd.showTrackButtons || osd.showSubsButton; icon.name: "subtitles"; text: qsTr("Subtitles"); onActivated: osd.action("subs") }
                Button { id: audioBtn; visible: osd.showTrackButtons; icon.name: "audio"; text: qsTr("Audio"); onActivated: osd.action("audio") }
            }
        }

        ChapterStrip {
            id: chapterList
            overlay: osd
            bar: bottomBar
            buttonsRow: controlsZone
        }
    }
}
