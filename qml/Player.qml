import QtQuick
import QtQuick.Effects
import Kinazala

FocusScope {
    id: player
    property int itemId: 0
    property real startPosition: 0
    property var info: ({})
    property string panel: ""            // "", "subs", "audio"
    property string panelFrom: ""        // OSD button that opened the panel, focused again on close
    property bool nextDismissed: false
    property string subFile: ""          // external subtitle chosen by the user
    property bool restored: false
    // A frame of this file is on screen (false while it opens).
    property bool started: false
    // The last episode of a show just ended: the end card is up.
    property bool finished: false
    // The file couldn't be played: "drive" (its drive isn't connected),
    // "missing" (moved or renamed) or "decode" (damaged or unsupported).
    property string failure: ""
    property bool pausedAway: false      // paused by leaving the app (see onStateChanged)
    property string failedDrive: ""

    readonly property bool hasNext: (info.nextId || -1) > 0
    // Read once: each read of mpv.chapters builds a new JavaScript array.
    readonly property var chapters: mpv.chapters
    readonly property var chapterNow: mpv.chapter >= 0 && mpv.chapter < chapters.length ? chapters[mpv.chapter] : null
    readonly property bool inIntro: chapterNow !== null && /^(intro|opening|op|recap|previously)/i.test(chapterNow.title || "")
                                    && mpv.chapter + 1 < chapters.length

    // Watching stats: the seconds actually played in this viewing (not the
    // position: seeks and pauses don't count), and whether it got to the
    // end. Reported when the viewing ends (another file, Back, closing).
    property real sessionSeconds: 0
    property bool sessionCompleted: false
    Timer {
        interval: 1000
        repeat: true
        running: player.started && !mpv.paused && player.failure === "" && !player.finished
        onTriggered: player.sessionSeconds += 1
    }
    function endSession(done) {
        if (itemId > 0) library.recordSession(itemId, sessionSeconds, done || sessionCompleted)
        sessionSeconds = 0
        sessionCompleted = false
    }

    function load(id, start) {
        save()
        endSession(false)
        itemId = id
        info = library.playInfo(id)
        nextDismissed = false
        restored = false
        started = false
        finished = false
        failure = ""
        subFile = info.subFile || ""
        mpv.setProp("sub-delay", info.subDelay || 0)
        mpv.loadFile(info.path, start)
        showOsd()
    }

    function save() {
        if (itemId <= 0 || !(mpv.duration > 0)) return
        // Into the credits (or the last tenth): this viewing finished it.
        if (mpv.position >= player.creditsStart || mpv.position / mpv.duration >= 0.9) sessionCompleted = true
        library.saveProgress(itemId, mpv.position, mpv.duration)
        library.saveTrackPrefs(itemId, mpv.sid, mpv.aid, mpv.subDelay, subFile)
    }

    // Plain-text subtitles (SRT and the like): the chosen font (all cover
    // Latin, Cyrillic and Greek), a thin soft outline with a light shadow
    // instead of a heavy border, and the chosen line height. Styled (ASS)
    // subtitles keep their own look.
    //
    // libass sizes a font by its whole line box (usWinAscent + usWinDescent),
    // which differs per font, so the box is worked out from the letter size
    // wanted: every font then shows at the same size, and the line height
    // means the same (a multiple of the letter size) whatever the font.
    readonly property var subFonts: ({
        noto: { family: "Noto Sans Medium", box: 1.519 },
        inter: { family: "Inter Medium", box: 1.210 },
        dejavu: { family: "DejaVu Sans", box: 1.164 },
        serif: { family: "Liberation Serif", box: 1.107 },
    })
    readonly property real subEm: 29   // letter size at 720 lines, scaled to the picture
    function applySubStyle() {
        var f = subFonts[settings.subFont] || subFonts.noto
        mpv.setProp("sub-font", f.family)
        mpv.setProp("sub-font-size", subEm * f.box)
        // libass adds this between line boxes, in the same 720-line units,
        // and doesn't scale it with sub-scale, so it's scaled here.
        mpv.setProp("sub-line-spacing", (settings.subLeading - f.box) * subEm * settings.subScale)
        mpv.setProp("sub-blur", 0.25)             // just softens the outline's edge
        mpv.setProp("sub-border-color", "#E6000000")
        mpv.setProp("sub-shadow-color", "#80000000")
        mpv.setProp("sub-margin-y", 48)        // clear of the bottom edge (TVs crop it)
        mpv.setProp("sub-scale", settings.subScale)
        mpv.setProp("sub-pos", settings.subPos)
        mpv.setProp("sub-color", settings.subColor)
        if (settings.subBackground === 1) {
            mpv.setProp("sub-border-style", "background-box")
            mpv.setProp("sub-back-color", "#B0000000")
            mpv.setProp("sub-shadow-offset", 0)
        } else if (settings.subBackground === 2) {
            mpv.setProp("sub-border-style", "outline-and-shadow")
            mpv.setProp("sub-border-size", 0)
            mpv.setProp("sub-shadow-offset", 1.5)
        } else {
            mpv.setProp("sub-border-style", "outline-and-shadow")
            mpv.setProp("sub-border-size", 2.2)
            mpv.setProp("sub-shadow-offset", 1)
        }
    }
    function applyAudio() {
        mpv.setProp("af", settings.nightMode ? "lavfi=[dynaudnorm=f=250:g=15:p=0.9]" : "")
    }

    // Once only: the end-of-film timers and a key press can both ask, and a
    // second app.back() would close the page under the player too.
    property bool exiting: false
    function exit() {
        if (exiting) return
        exiting = true
        exitTimer.stop()
        finishTimer.stop()
        save()
        endSession(false)
        mpv.stop()
        app.back()
    }
    function playNext() {
        if (!hasNext) return
        nextCard.countdown = 15   // the old file's time is still shown until the next one loads
        save()                    // track choices for this episode
        library.saveProgress(itemId, mpv.duration, mpv.duration)   // counts as watched, from the start
        endSession(true)
        itemId = 0                // saved: load() must not save the credits position over it
        load(info.nextId, 0)
    }

    // Where the end credits start: a chapter called "Credits"/"Ending"/…,
    // else the last few percent of the running time (30 s to 2 min).
    readonly property real creditsStart: {
        var d = mpv.duration
        if (!(d > 0)) return 1e12
        var ch = mpv.chapters
        for (var i = ch.length - 1; i >= 0; --i)
            if (ch[i].time > d * 0.6 && /credit|ending|outro|^ed\b|end titles|титры/i.test(ch[i].title || ""))
                return ch[i].time
        // Without a credits chapter, guess only for real episodes (> 5 min).
        return d > 300 ? d - Math.max(30, Math.min(120, d * 0.04)) : 1e12
    }
    readonly property var nextInfo: hasNext ? library.playInfo(info.nextId) : ({})

    // Shows the overlay. `zone` ("bar", "controls", "top" or a button key)
    // also moves focus into it; without it focus stays where it is (mouse).
    function showOsd(zone) {
        if (panel !== "") return
        osd.shown = true
        osdTimer.restart()
        if (zone) osd.focusZone(zone)
    }
    function hideOsd() {
        if (scrubbing) { cancelScrub(); return }
        osd.shown = false
        // Clear the overlay's focus first, otherwise the player FocusScope
        // hands active focus straight back to it.
        osd.focus = false
        player.forceActiveFocus()
    }
    function seekBy(sec) {
        mpv.seek(sec, false)
        showOsd("bar")
    }
    // ◀▶ seeking, as on TV apps:
    //  • a tap jumps exactly 10 s;
    //  • holding scrubs a preview marker (the video keeps playing) that
    //    speeds up the longer the button is held, capped relative to the
    //    film's length; releasing jumps there, B cancels.
    property bool scrubbing: false
    property real scrubPos: 0
    property real holdStart: 0
    property real lastTick: 0
    function seekKey(dir, autoRepeat) {
        var now = Date.now()
        if (!autoRepeat) {
            if (scrubbing) commitScrub()
            holdStart = now
            lastTick = now
            seekBy(dir * 10)
            return
        }
        if (!scrubbing) {
            scrubbing = true
            scrubPos = mpv.position
        }
        var held = (now - holdStart) / 1000
        var dt = Math.min(0.25, (now - lastTick) / 1000)
        lastTick = now
        var speed = Math.min(30 * Math.pow(2, held), Math.max(60, mpv.duration / 6))   // video seconds per second held
        scrubPos = Math.max(0, Math.min(mpv.duration - 1, scrubPos + dir * speed * dt))
        osd.seekPreview = scrubPos
        showOsd("bar")
    }
    function seekRelease() {
        if (scrubbing) commitScrub()
    }
    function commitScrub() {
        scrubbing = false
        mpv.seek(scrubPos, true)
        osd.endPreview(true)
        osdTimer.restart()
    }
    function cancelScrub() {
        scrubbing = false
        osd.endPreview(false)
    }
    function setVolume(v) {
        app.volume = Math.max(0, Math.min(Theme.maxVolume, Math.round(v / 5) * 5))
        app.muted = false
        mpv.setProp("volume", app.volume)
        mpv.setProp("mute", false)
        volumeFlash.restart()
    }
    function toggleMute() {
        app.muted = !app.muted
        mpv.setProp("mute", app.muted)
        volumeFlash.restart()
    }
    function nextChapter() {
        if (mpv.chapters.length > 1 && mpv.chapter + 1 < mpv.chapters.length)
            mpv.setProp("chapter", mpv.chapter + 1)
    }
    function openPanel(name) {
        panelFrom = osd.shown && osd.activeFocus ? name : ""
        osd.shown = false
        osd.focus = false
        panel = name
        if (name === "subs") (subPanel = made(subPanel, subPanelComp)).show()
        else (audioPanel = made(audioPanel, audioPanelComp)).show()
    }
    function openGoto() {
        if (!(mpv.duration > 0)) return
        panelFrom = osd.shown && osd.activeFocus ? "goto" : ""
        osd.shown = false
        osd.focus = false
        panel = "goto"
        timeDialog = made(timeDialog, timeDialogComp)
        timeDialog.duration = mpv.duration
        timeDialog.show(mpv.position)
    }
    function closePanel() {
        panel = ""
        if (panelFrom !== "") showOsd(panelFrom)
        else player.forceActiveFocus()
    }

    Component.onCompleted: {
        mpv.setProp("slang", settings.subtitleLanguages)
        mpv.setProp("alang", settings.audioLanguages)
        applySubStyle()
        applyAudio()
        mpv.setProp("volume", app.volume)
        mpv.setProp("mute", app.muted)
        load(itemId, startPosition)
        inhibitor.active = true
        library.playing = true   // pauses background work (episode stills)
    }
    Component.onDestruction: {
        sounds.suppressed = false   // (a Binding going away doesn't put the old value back)
        if (!exiting) {   // exit() saved already; after mpv.stop() the position reads 0
            save()
            endSession(false)
        }
        inhibitor.active = false
        library.playing = false
    }

    Connections {
        target: settings
        function onSubScaleChanged() { player.applySubStyle() }
        function onSubFontChanged() { player.applySubStyle() }
        function onSubLeadingChanged() { player.applySubStyle() }
        function onSubPosChanged() { player.applySubStyle() }
        function onSubColorChanged() { player.applySubStyle() }
        function onSubBackgroundChanged() { player.applySubStyle() }
        function onNightModeChanged() { player.applyAudio() }
    }
    Connections {
        target: Application
        // Away (the Steam menu, another app): save the place and, with the
        // setting on, pause; back, play on if it was this that paused it.
        function onStateChanged() {
            if (Application.state !== Qt.ApplicationActive) {
                player.save()
                if (settings.pauseWhenAway && !mpv.paused && player.started) { player.pausedAway = true; mpv.paused = true }
            } else if (player.pausedAway) {
                player.pausedAway = false
                mpv.paused = false
            }
        }
    }

    MpvItem {
        id: mpv
        anchors.fill: parent

        onFileLoaded: { player.restored = false; player.started = true }
        onTracksChanged: {
            // Restore the user's previous track choice once tracks are known.
            if (player.restored || tracks.length === 0) return
            player.restored = true
            if (player.subFile !== "") {
                var found = -1
                for (var i = 0; i < tracks.length; ++i)
                    if (tracks[i].type === "sub" && tracks[i]["external-filename"] === player.subFile) found = tracks[i].id
                if (found >= 0) setProp("sid", found)
                else command(["sub-add", player.subFile, "select"])
            } else if (player.info.sid && player.info.sid !== "auto") {
                setProp("sid", player.info.sid)
            }
            if (player.info.aid && player.info.aid !== "auto" && player.info.aid !== "no")
                setProp("aid", player.info.aid)
        }
        onPausedChanged: {
            player.save()
            inhibitor.active = !paused
            if (paused) player.showOsd()
            else osdTimer.restart()
        }
        onEofChanged: {
            if (!eof) return
            player.save()
            // "Watch credits" only postpones: with autoplay on, the next
            // episode still starts when this one ends.
            if (player.hasNext && settings.autoplayNext) player.playNext()
            else if (player.info.kind === "episode" && !player.hasNext) player.finish()
            else exitTimer.start()
        }
        onEndFile: (reason) => {
            if (reason.indexOf("error") === 0) {
                console.warn("Playback failed:", reason, player.info.path)
                // Why, so the card can say what to do: the drive went, the
                // file moved, or the file itself won't play.
                var f = library.fileState(player.itemId)
                player.failedDrive = f.drive || ""
                player.failure = f.state === "drive" || f.state === "missing" ? f.state : "decode"
                player.hideOsd()
                Qt.callLater(function() { failCard.forceActiveFocus() })
            }
        }
        onChapterChanged: if (player.inIntro && settings.skipIntro) player.nextChapter()
    }

    // Mouse: move to show the controls, click to pause (or close an open
    // panel), double-click for fullscreen, wheel for volume.
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPositionChanged: player.showOsd()
        onClicked: {
            if (player.panel === "subs") subPanel.close()
            else if (player.panel === "audio") audioPanel.close()
            else if (player.panel === "goto") timeDialog.close()
            else { mpv.togglePause(); player.showOsd() }
        }
        onDoubleClicked: {
            if (player.panel !== "") return
            mpv.togglePause()   // undo the first click's pause toggle
            app.toggleFullScreen()
        }
        onWheel: (w) => {
            if (player.panel === "" && w.angleDelta.y !== 0)
                player.setVolume(app.volume + (w.angleDelta.y > 0 ? 5 : -5))
        }
    }

    Timer { interval: 10000; repeat: true; running: !mpv.paused; onTriggered: player.save() }
    Timer { id: exitTimer; interval: 1200; onTriggered: player.exit() }

    // The last episode of a show has ended: a quiet end card over the final
    // frame (the show's logo, "That's the last episode."), then back to the
    // show by itself. A or B leaves at once.
    function finish() {
        finished = true
        hideOsd()
        finishTimer.start()
    }
    Timer { id: finishTimer; interval: 7000; onTriggered: player.exit() }
    Timer {
        id: osdTimer
        interval: 4000
        onTriggered: if (!mpv.paused && !seekMouseActive() && !player.scrubbing && !nextCard.hasFocus) player.hideOsd()
        function seekMouseActive() { return osd.seekPreview >= 0 }
    }
    Timer { id: volumeFlash; interval: 1500 }

    // Opening / buffering: the title logo breathes (as for trailers).
    LoadingLogo {
        id: loadingLogo
        // Opening, waiting for the cache, or a jump that hasn't landed yet.
        // It shows only past LoadingLogo's delay (1 s over video), so the
        // usual quick seek never flashes it.
        active: player.failure === "" && (!player.started || mpv.buffering || mpv.seeking)
        overVideo: player.started
        title: player.info.title || ""
        logo: player.info.logo || ""
    }

    // Paused indicator
    Rectangle {
        anchors.centerIn: parent
        visible: mpv.paused && player.panel === "" && !loadingLogo.visible && !player.finished
        width: Theme.px(88); height: width; radius: width / 2
        color: Theme.dimVideo
        Text {
            anchors.centerIn: parent
            text: "❚❚"
            color: "white"
            font.pixelSize: Theme.fs(30)
        }
    }

    // Interface sounds only while paused: nothing plays over the film.
    Binding { target: sounds; property: "suppressed"; value: !mpv.paused }

    Osd {
        id: osd
        anchors.fill: parent
        mpv: mpv
        // An episode goes by its own code and name, not the show's.
        title: player.info.kind === "episode" ? (player.info.code || "") + " · " + (player.info.episodeTitle || "")
             : (player.info.title || "") + (player.info.part > 0 ? " · " + player.info.code : "")
        hasNext: player.hasNext
        volume: app.volume
        muted: app.muted
        onActivity: osdTimer.restart()
        onHideRequested: player.hideOsd()
        // The Up next card sits to the right, above the buttons: ▶ goes on into it.
        onEdgeRight: if (nextCard.visible) cardNext.forceActiveFocus()
        onSeekKey: (dir, autoRepeat) => player.seekKey(dir, autoRepeat)
        onSeekRelease: player.seekRelease()
        videoPath: player.info.path || ""
        // A film's parts follow each other like episodes (and the after-this
        // button applies to them too).
        isEpisode: player.info.kind === "episode" || player.info.part > 0
        autoplay: settings.autoplayNext
        onChapterSeek: (t) => { mpv.seek(t, true); osdTimer.restart() }
        showRemaining: app.showRemaining
        onToggleRemaining: app.showRemaining = !app.showRemaining
        onVolumeStep: (dir) => player.setVolume(app.volume + dir * 5)
        onVolumeSet: (level) => player.setVolume(level)
        onAction: (key) => {
            switch (key) {
            case "pause": mpv.togglePause(); break
            case "back10": mpv.seek(-10, false); break
            case "fwd10": mpv.seek(10, false); break
            case "chapterPrev": mpv.command(["add", "chapter", -1]); break
            case "chapterNext": player.nextChapter(); break
            case "next": player.playNext(); break
            case "autoplay":
                settings.autoplayNext = !settings.autoplayNext
                app.toast(settings.autoplayNext ? qsTr("After this episode: play the next") : qsTr("After this episode: stop"))
                break
            case "goto": player.openGoto(); return
            case "volume": player.toggleMute(); break
            case "subs": player.openPanel("subs"); return
            case "audio": player.openPanel("audio"); return
            case "exit": player.exit(); return
            }
            osdTimer.restart()
        }
    }

    // Volume level, shown briefly after a change.
    Rectangle {
        visible: volumeFlash.running && !osd.volumeFocused
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: Theme.px(36) }
        width: volRow.width + Theme.px(32)
        height: Theme.px(48)
        radius: height / 2
        color: "#CC161A21"
        Row {
            id: volRow
            anchors.centerIn: parent
            spacing: Theme.px(12)
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: app.muted || app.volume <= 0 ? "mute" : app.volume < 50 ? "volumeLow" : "volume"
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.px(160); height: Theme.px(6); radius: height / 2
                color: Theme.track
                Rectangle {
                    width: parent.width * (app.muted ? 0 : Math.min(1, app.volume / Theme.maxVolume))
                    height: parent.height; radius: height / 2
                    color: Theme.accent
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: app.muted ? qsTr("Muted") : Math.round(app.volume) + "%"
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
                font.features: { "tnum": 1 }
            }
        }
    }

    // Skip intro (Netflix style: the button takes A while visible).
    Button {
        id: skipIntro
        visible: player.inIntro && !settings.skipIntro && player.panel === "" && !osd.chaptersOpen
        // Above the controls while they show, near the bottom otherwise.
        anchors { right: parent.right; rightMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: (osd.shown ? Theme.px(200) : Theme.px(48)) + Theme.safeY }
        Behavior on anchors.bottomMargin { NumberAnimation { duration: Theme.move(200) } }
        text: qsTr("Skip intro")
        primary: true
        onActivated: player.nextChapter()
    }

    // Up next: appears when the credits start. A plays the next episode now
    // (this one counts as watched), B keeps watching the credits. With
    // autoplay on, the next episode starts by itself after a countdown.
    Rectangle {
        id: nextCard
        visible: player.started && player.hasNext && !player.nextDismissed && player.panel === "" && !osd.chaptersOpen
                 && mpv.position >= player.creditsStart
        anchors { right: parent.right; rightMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: (osd.shown ? Theme.px(200) : Theme.px(48)) + Theme.safeY }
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
            if (!visible && hasFocus) player.showOsd("controls")   // don't leave focus on a hidden card
        }
        // Back to the player's buttons (the card is above their right end).
        function leave() { player.showOsd("controls"); osd.focusLastButton() }
        Timer {
            running: nextCard.visible && settings.autoplayNext && !mpv.paused
            interval: 1000
            repeat: true
            onTriggered: if (--nextCard.countdown == 0) player.playNext()   // once, not on every later tick
        }
        MouseArea { anchors.fill: parent }   // clicks on the card don't pause the video

        // The next episode's still fills the card, darkening towards the
        // bottom where the text and buttons sit (no still: the plain card).
        RoundedImage {
            anchors.fill: parent
            radius: nextCard.radius
            source: player.nextInfo.still || ""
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

        readonly property bool newSeason: player.info.season > 0 && player.nextInfo.season > player.info.season

        Column {
            id: cardCol
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.px(20) }
            spacing: Theme.px(4)
            // "UP NEXT   S1 · E51": the label in amber, the episode dim; the
            // first episode of a new season says so, in amber too.
            Text {
                width: parent.width
                textFormat: Text.StyledText
                text: {
                    var n = player.nextInfo
                    // A film in parts: "UP NEXT   PART 2".
                    var ep = n.part > 0 ? Theme.escapeHtml(qsTr("Part %1").arg(n.part))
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
                font.pixelSize: Theme.fontSmall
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
                text: player.nextInfo.episodeTitle || (player.nextInfo.part > 0 ? player.nextInfo.title || "" : "")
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
                spacing: Theme.px(10)
                Button {
                    id: cardNext
                    // A plays it: drawn as the chosen button (the light pill
                    // focus uses), not amber, which would shout over the video.
                    // With focus in the card, only the focused button is lit.
                    selected: !nextCard.hasFocus
                    Keys.onRightPressed: cardCredits.forceActiveFocus()
                    Keys.onLeftPressed: nextCard.leave()
                    Keys.onDownPressed: nextCard.leave()
                    Keys.onUpPressed: {}
                    icon: "play"
                    hint: "A"
                    hintOnDemand: true
                    text: qsTr("Next episode")
                    onActivated: player.playNext()
                }
                Button {
                    id: cardCredits
                    Keys.onLeftPressed: cardNext.forceActiveFocus()
                    Keys.onRightPressed: {}
                    Keys.onDownPressed: nextCard.leave()
                    Keys.onUpPressed: {}
                    hint: "B"
                    hintOnDemand: true
                    text: qsTr("Watch credits")
                    // The card goes; if it had focus, the player's buttons take it (onVisibleChanged).
                    onActivated: player.nextDismissed = true
                }
            }
        }
        // Autoplay: a thin accent line right along the card's bottom edge
        // drains over the countdown (and stops while paused), instead of a
        // number ticking in the button's label. Masked to the card's shape,
        // so it follows the rounded corners.
        Item {
            id: drain
            anchors.fill: parent
            visible: settings.autoplayNext
            property real remaining: 1   // of the countdown, 1 → 0
            NumberAnimation on remaining {
                running: nextCard.visible && settings.autoplayNext
                paused: running && mpv.paused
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

    // Playback failed: a card that says why, with Try again and Back. It
    // stays until you choose (no timer closing the player under you).
    Item {
        id: failView
        anchors.fill: parent
        z: 6
        visible: player.failure !== ""
        Rectangle { anchors.fill: parent; color: "#CC000000" }
        MouseArea { anchors.fill: parent }
        EmptyState {
            id: failCard
            anchors.centerIn: parent
            error: true
            art: player.failure === "drive" ? "drive" : player.failure === "missing" ? "file" : "film"
            title: player.failure === "drive" ? qsTr("%1 isn't connected").arg(player.failedDrive || qsTr("The drive"))
                 : player.failure === "missing" ? qsTr("This file was moved or renamed")
                 : qsTr("Couldn't play this file")
            message: player.failure === "drive" ? qsTr("Plug the drive back in, then try again. Your place is saved.")
                   : player.failure === "missing" ? qsTr("Rescan the library to find it again.") + "\n" + (player.info.path || "")
                   : qsTr("It may be damaged, or in a format that can't be played.")
            actionText: player.failure === "missing" ? qsTr("Rescan library") : qsTr("Try again")
            secondaryText: qsTr("Back")
            onAction: {
                if (player.failure === "missing") { library.rescan(); app.toast(qsTr("Rescanning the library…")); player.exit() }
                else player.load(player.itemId, library.playInfo(player.itemId).position || 0)
            }
            onSecondary: player.exit()
        }
    }

    // End of the show (see finish()).
    Item {
        id: endCard
        anchors.fill: parent
        z: 5
        visible: opacity > 0
        opacity: player.finished ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 400 } }
        Rectangle { anchors.fill: parent; color: "#B3000000" }   // dims the final frame
        MouseArea { anchors.fill: parent; enabled: player.finished; onClicked: player.exit() }
        Column {
            anchors.centerIn: parent
            width: Math.min(parent.width * 0.6, Theme.px(640))
            spacing: Theme.px(20)
            // The logo settles in, a little slower than routine motion: this
            // happens once per show.
            transform: Translate {
                y: player.finished ? 0 : Theme.px(16)
                Behavior on y { NumberAnimation { duration: Theme.move(700); easing.type: Theme.enterEasing } }
            }
            TitleLogo {
                width: parent.width
                maxLogoWidth: width
                maxLogoHeight: Theme.px(180)
                centered: true
                title: player.info.title || ""
                logo: player.info.logo || ""
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("That's the last episode.")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontTitle
                font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: (player.info.code || "") + (player.info.episodeTitle ? " · " + player.info.episodeTitle : "")
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
                elide: Text.ElideRight
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                primary: true
                hint: "A"
                hintOnDemand: true
                text: qsTr("Back to the show")
                selected: player.finished      // drawn focused; the player handles the keys
                onActivated: player.exit()
            }
        }
    }

    // The panels are made the first time they open, not with every video,
    // and then kept (an online subtitle search goes on after closing).
    property SubtitlePanel subPanel: null
    property AudioPanel audioPanel: null
    property TimeDialog timeDialog: null
    function made(current, comp) { return current || comp.createObject(player) }
    Component {
        id: subPanelComp
        SubtitlePanel {
            z: 10   // above the video and overlay, so its outside-click catcher is too
            mpv: mpv
            info: player.info
            onClosed: player.closePanel()
            onSubtitleAdded: (path) => {
                player.subFile = path
                mpv.command(["sub-add", path, "select"])
                app.toast(qsTr("Subtitle added"))
            }
        }
    }
    Component {
        id: audioPanelComp
        AudioPanel {
            z: 10   // above the video and overlay, so its outside-click catcher is too
            mpv: mpv
            onClosed: player.closePanel()
        }
    }
    Component {
        id: timeDialogComp
        TimeDialog {
            onAccepted: (t) => { mpv.seek(t, true); player.closePanel() }
            onClosed: player.closePanel()
        }
    }

    // Keys reach the player when the overlay is hidden, or fall through from it.
    Keys.onPressed: (e) => {
        if (player.failure !== "") {
            // B leaves; A is the focused button's.
            if ([Qt.Key_Escape, Qt.Key_Back, Qt.Key_Backspace, Qt.Key_MediaStop].indexOf(e.key) >= 0)
                player.exit()
            e.accepted = true
            return
        }
        if (player.finished) {
            // A or B (or any key a remote sends for them) leaves; nothing else.
            if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Escape, Qt.Key_Back, Qt.Key_Backspace, Qt.Key_MediaStop].indexOf(e.key) >= 0)
                player.exit()
            e.accepted = true
            return
        }
        if (nextCard.visible) {
            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { player.playNext(); e.accepted = true; return }
            if (e.key === Qt.Key_Escape || e.key === Qt.Key_Back) { player.nextDismissed = true; e.accepted = true; return }
        }
        if (skipIntro.visible && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) {
            player.nextChapter(); e.accepted = true; return
        }
        switch (e.key) {
        case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space:
        case Qt.Key_MediaTogglePlayPause: case Qt.Key_MediaPlay: case Qt.Key_MediaPause:
            if (e.key === Qt.Key_MediaPlay) mpv.paused = false
            else if (e.key === Qt.Key_MediaPause) mpv.paused = true
            else mpv.togglePause()
            player.showOsd(osd.activeFocus ? undefined : "bar")
            break
        case Qt.Key_Left: player.seekKey(-1, e.isAutoRepeat); break
        case Qt.Key_Right: player.seekKey(1, e.isAutoRepeat); break
        case Qt.Key_AudioRewind: player.seekBy(-30); break
        case Qt.Key_AudioForward: player.seekBy(30); break
        case Qt.Key_PageUp:
            if (mpv.chapters.length > 1) mpv.command(["add", "chapter", -1]); else mpv.seek(-60, false)
            player.showOsd("bar"); break
        case Qt.Key_PageDown:
            if (mpv.chapters.length > 1) player.nextChapter(); else mpv.seek(60, false)
            player.showOsd("bar"); break
        case Qt.Key_Up: case Qt.Key_Down: case Qt.Key_Menu: case Qt.Key_Info: case Qt.Key_F10:
            player.showOsd("controls")
            break
        case Qt.Key_VolumeUp: case Qt.Key_Plus: case Qt.Key_Equal: case Qt.Key_0:
            player.setVolume(app.volume + 5); break
        case Qt.Key_VolumeDown: case Qt.Key_Minus: case Qt.Key_9:
            player.setVolume(app.volume - 5); break
        case Qt.Key_VolumeMute: case Qt.Key_M:
            player.toggleMute(); break
        case Qt.Key_G: case Qt.Key_T: player.openGoto(); break
        case Qt.Key_F1: case Qt.Key_S: player.openPanel("subs"); break
        case Qt.Key_F2: case Qt.Key_A: player.openPanel("audio"); break
        case Qt.Key_MediaNext: player.playNext(); break
        case Qt.Key_MediaPrevious: mpv.seek(0, true); player.showOsd("bar"); break
        case Qt.Key_MediaStop: player.exit(); break
        case Qt.Key_Escape: case Qt.Key_Back: case Qt.Key_Backspace:
            // First press hides the controls, the next one leaves. The position
            // is saved, so leaving is safe; the details page offers Resume.
            if (osd.shown) player.hideOsd()
            else player.exit()
            break
        default:
            return
        }
        e.accepted = true
    }
    Keys.onReleased: (e) => {
        if ((e.key === Qt.Key_Left || e.key === Qt.Key_Right) && !e.isAutoRepeat) {
            player.seekRelease()
            e.accepted = true
        }
    }
}
