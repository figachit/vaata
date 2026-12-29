import QtQuick
import Vaata

PlaybackOverlay {
    id: player
    video: mpv
    controls: osd
    osdAllowed: panel === ""
    awake: !mpv.paused && failure === "" && !finished
    keepOsd: nextCard.hasFocus
    media: exiting || failure !== "" || finished ? null
         : { id: itemId, title: osd.title, from: info.kind === "episode" ? info.title || "" : "", cover: info.cover || "", next: hasNext, previous: true }
    onMediaAsked: (action, value) => {
        unattended = 0
        switch (action) {
        case "play": case "pause": case "playPause": pausedAway = false; break
        case "seek": jump(value); break
        case "position": jumpTo(value); break
        case "next": playNext(); break
        case "previous": jumpTo(0); break
        case "stop": exit(); break
        }
    }
    onScrubCancelled: cancelScrub()
    onVideoClicked: {
        if (player.panel === "subs") subPanel.close()
        else if (player.panel === "audio") audioPanel.close()
        else if (player.panel === "goto") timeDialog.close()
        else { mpv.togglePause(); player.showOsd() }
    }
    onVideoDoubleClicked: {
        if (player.panel !== "") return
        // Undoes the pause toggle from the first click.
        mpv.togglePause()
        app.toggleFullScreen()
    }
    property int itemId: 0
    property real startPosition: 0
    property var info: ({})
    property string panel: ""
    property string panelFrom: ""
    property bool nextDismissed: false
    property string subFile: ""
    property bool restored: false
    // Used once by the next load: the track choice goes on into the next part.
    property var carry: null
    property var film: null
    property bool resumeFilm: false
    readonly property int fileIndex: {
        let at = 0
        if (film) for (let i = 1; i < film.files.length; ++i) if (mpv.position >= film.files[i].start) at = i
        return at
    }
    readonly property int fileId: film ? film.files[fileIndex].id : itemId
    onFileIdChanged: {
        if (film && fill) applyFraming()
        followTracks()
    }
    // The choice changes only when the viewer changes it, so a file without that language doesn't lose it.
    property var picked: ({})
    property var following: ({})         // just asked of mpv, so not taken for the viewer's
    function trackChanged(prop) {
        if (!film || film.tracks.length === 0) return
        const id = mpv[prop]
        if (following[prop] === id) return
        picked[prop] = { file: settled ? fileIndex : 0, id: id }
        if (!settled) followTracks()
    }
    property bool settled: false
    Timer { running: player.started && !mpv.seeking; interval: 1000; onTriggered: player.settled = true }
    function followTracks() {
        if (!film || film.tracks.length === 0) return
        for (const prop of ["aid", "sid"]) {
            const p = picked[prop]
            if (!p) continue
            // Some sound is better than none, but not subtitles nobody asked for.
            const id = library.sameTrack(film.tracks, prop === "aid" ? "audio" : "sub", p.file, fileIndex, p.id)
                       || (prop === "aid" ? "1" : "no")
            following[prop] = id
            if (id !== mpv[prop]) {
                console.log("player: file", fileIndex + 1, prop, mpv[prop], "to", id)
                mpv.setProp(prop, id)
            }
        }
    }
    function trackToSave(prop) {
        const p = picked[prop]
        if (!film || film.tracks.length === 0 || !p) return mpv[prop]
        return library.sameTrack(film.tracks, prop === "aid" ? "audio" : "sub", p.file, 0, p.id) || "auto"
    }
    property bool fill: false
    property bool started: false
    property bool finished: false
    property string failure: ""
    property bool pausedAway: false
    property string failedDrive: ""

    readonly property bool hasNext: (info.nextId || -1) > 0
    readonly property bool hasPrev: (info.prevId || -1) > 0
    // Each read of mpv.chapters builds a new array.
    readonly property var chapters: mpv.chapters
    property var found: ({})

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
        seekFrames.close()
        jumpAt = 0
        itemId = id
        info = library.playInfo(id)
        nextDismissed = false
        askAtEnd = false
        found = ({})
        if (settings.findIntros && info.kind === "episode") library.requestSegments(id)
        restored = false
        started = false
        finished = false
        failure = ""
        subFile = carry ? "" : info.subFile || ""   // a sidecar file belongs to its own part
        mpv.setProp("sub-delay", carry ? carry.subDelay : info.subDelay || 0)
        film = null
        picked = ({})
        following = ({})
        settled = false
        fill = info.fill === true
        applyFraming()
        if (info.joined) {
            resumeFilm = start > 0
            library.requestJoined(id)
        } else {
            mpv.loadFile(info.path, start)
        }
        showOsd()
    }

    function save() {
        if (itemId <= 0 || !(mpv.duration > 0)) return
        if (mpv.position >= player.creditsStart || mpv.position / mpv.duration >= 0.9) sessionCompleted = true
        library.saveProgress(itemId, mpv.position, mpv.duration)
        library.saveTrackPrefs(itemId, trackToSave("sid"), trackToSave("aid"), mpv.subDelay, subFile)
    }

    // mpv keeps this between files, so every file sets it again.
    function applyFraming() {
        console.log("player: framing", fill ? "Fill" : "Fit")
        mpv.setProp("video-crop", "")
        mpv.setProp("panscan", fill ? 1 : 0)
        if (fill) library.requestCrop(fileId)
    }
    function toggleFill() {
        fill = !fill
        library.setFill(itemId, fill)
        applyFraming()
        app.toast(fill ? qsTr("Picture: Fill") : qsTr("Picture: Fit"))
    }

    SubtitleStyle { id: subStyle; mpv: mpv }
    function applyAudio() {
        mpv.setProp("af", settings.nightMode ? "lavfi=[dynaudnorm=f=250:g=15:p=0.9]" : "")
    }

    // Asked twice, a second app.back() would close the page under the player too.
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
    function describeTracks() {
        const pick = function(type, current) {
            if (current === "no") return { off: true }
            for (const t of mpv.tracks)
                if (t.type === type && String(t.id) === current) return { id: t.id, lang: t.lang || "", title: t.title || "" }
            return null
        }
        return { sub: pick("sub", mpv.sid), audio: pick("audio", mpv.aid), subDelay: mpv.subDelay }
    }
    function findTrack(type, want) {
        if (!want) return -1
        let byId = -1
        for (const t of mpv.tracks) {
            if (t.type !== type) continue
            if ((t.lang || "") === want.lang && (t.title || "") === want.title) return t.id
            if (t.id === want.id) byId = t.id
        }
        return byId
    }
    function playPrev() {
        if (!hasPrev) return
        if (info.part > 0) carry = describeTracks()
        load(info.prevId, 0)
    }
    // Asleep: on the third in a row, autoplay would run all night and mark everything watched.
    property int unattended: 0
    readonly property bool nobodyThere: settings.stillWatching && settings.autoplayNext && info.kind === "episode" && unattended >= 2
    property bool askAtEnd: false
    Connections {
        target: keyInjector
        function onKeyPressed() { player.unattended = 0 }
        function onPointerMoved() { player.unattended = 0 }
        function onPointerPressed() { player.unattended = 0 }
    }
    function autoNext() { ++unattended; playNext() }
    function playNext() {
        if (!hasNext) return
        nextCard.countdown = 15   // the old file's time is still shown until the next one loads
        const tracksBefore = describeTracks()
        save()
        library.saveProgress(itemId, mpv.duration, mpv.duration)
        endSession(true)
        itemId = 0                // saved: load() must not save the credits position over it
        if (info.part > 0) carry = tracksBefore
        load(info.nextId, 0)
    }

    readonly property real creditsStart: {
        const d = mpv.duration
        if (!(d > 0)) return 1e12
        const ch = mpv.chapters
        for (let i = ch.length - 1; i >= 0; --i)
            if (ch[i].time > d * 0.6 && /credit|ending|outro|^ed\b|end titles|титры/i.test(ch[i].title || ""))
                return ch[i].time
        // One compared episode could be chance.
        if (settings.findIntros && (player.found.creditsVotes ?? 0) >= 2 && player.found.creditsStart > d * 0.5
            && player.found.creditsStart < d) return player.found.creditsStart
        return d > 300 ? d - Math.max(30, Math.min(120, d * 0.04)) : 1e12
    }
    readonly property var nextInfo: hasNext ? library.playInfo(info.nextId) : ({})

    // A relative seek snaps to a keyframe, seconds off. Quick taps add up from the last target, as mpv's position
    // lags.
    property real jumpTarget: 0
    property real jumpAt: 0
    function here() { return Date.now() - jumpAt < 800 ? jumpTarget : mpv.position }
    function jumpTo(t) {
        jumpTarget = t
        jumpAt = Date.now()
        mpv.seek(t, true)
    }
    function jump(sec) { jumpTo(Math.max(0, Math.min(mpv.duration > 0 ? mpv.duration - 1 : 1e12, here() + sec))) }
    function showBar() { showOsd(osd.activeFocus ? undefined : "bar") }
    function seekBy(sec) {
        jump(sec)
        showBar()
    }
    // A tap jumps on release, so a press that becomes a hold never jumps first. A gamepad repeats after 380 ms: one
    // early repeat must not start a scrub.
    property real scrubPos: 0
    property real holdStart: 0
    property real scrubStart: 0
    property real lastTick: 0
    property bool tapPending: false
    property int tapDir: 0
    property int tapStep: 10
    readonly property int pictureSpeed: 300   // slow enough to stop near what the picture shows
    function seekKey(dir, autoRepeat, step) {
        let now = Date.now()
        if (!autoRepeat) {
            if (scrubbing && dir !== tapDir) {
                tapDir = dir
                scrubStart = lastTick = now
                return
            }
            if (scrubbing) commitScrub()
            else flushTap()
            osd.keepPicture()
            if (now - jumpAt < 800) jumpAt = now
            holdStart = now
            tapDir = dir
            tapStep = step || 10
            tapPending = true
            return
        }
        if (dir !== tapDir) return
        if (!scrubbing) {
            if (!tapPending || now - holdStart < Theme.scrubDelay) return
            tapPending = false
            scrubbing = true
            scrubPos = here()
            scrubStart = now
            lastTick = now
        }
        const held = (now - scrubStart) / 1000
        const dt = Math.min(0.25, (now - lastTick) / 1000)
        lastTick = now
        const top = osd.pictureShown ? pictureSpeed : Infinity
        const speed = Math.min(30 * Math.pow(2, held), Math.max(60, mpv.duration / 6), top)
        scrubPos = Math.max(0, Math.min(mpv.duration - 1, scrubPos + dir * speed * dt))
        osd.seekPreview = scrubPos
        showBar()
    }
    function seekRelease(dir) {
        if (dir !== tapDir) return
        if (scrubbing) commitScrub()
        else flushTap()
    }
    // A release can get lost (focus moved away): older taps are dropped.
    function flushTap() {
        if (!tapPending) return
        tapPending = false
        if (Date.now() - holdStart < 1000) seekBy(tapDir * tapStep)
        osd.dropPicture()
    }
    function commitScrub() {
        scrubbing = false
        jumpTo(scrubPos)
        osd.endPreview(true)
        player.restartOsdTimer()
    }
    function cancelScrub() {
        scrubbing = false
        tapPending = false
        osd.endPreview(false)
    }
    function focusCard() {
        if (nextCard.visible) nextCard.focusIn()
        else if (skipIntro.visible) skipIntro.forceActiveFocus()
    }
    function nextChapter() {
        if (!(mpv.chapters.length > 1 && mpv.chapter + 1 < mpv.chapters.length)) return
        jumpAt = 0
        mpv.setProp("chapter", mpv.chapter + 1)
    }
    function previousChapter() {
        jumpAt = 0
        mpv.command(["add", "chapter", -1])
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
        applyAudio()
        load(itemId, Math.max(0, startPosition - 3))   // a little earlier, to pick up the scene
    }
    Component.onDestruction: {
        seekFrames.close()
        // exit() has saved already: after mpv.stop() the position reads 0.
        if (!exiting) {
            save()
            endSession(false)
        }
    }

    Connections {
        target: settings
        function onNightModeChanged() { player.applyAudio() }
    }
    Connections {
        target: library
        // May come after another episode has started.
        function onSegmentsFound(id, f) {
            console.log("player: segments found", id, JSON.stringify(f))
            if (id === player.itemId) player.found = f
        }
        function onJoinedReady(id, film) {
            if (id !== player.itemId || !player.info.joined || player.exiting) return
            // No file can be read: opening the first one says why.
            if (!film.url) { mpv.loadFile(player.info.path, 0); return }
            player.film = film
            mpv.loadFile(film.url, player.resumeFilm ? Math.max(0, film.position - 3) : 0)
        }
        // By now it may be Fit, or another file.
        function onCropFound(id, crop) {
            console.log("player: crop found", id, crop)
            if (id === player.fileId && player.fill && crop !== "") mpv.setProp("video-crop", crop)
        }
    }
    Connections {
        target: cec
        // Stays paused when the TV comes back: nobody may be watching yet.
        function onTvTurnedOff() { if (settings.pauseWhenAway && player.failure === "") mpv.paused = true }
    }
    Connections {
        target: Application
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
        fileTracks: player.film ? player.film.tracks : []
        fileIndex: player.fileIndex
        onAidChanged: player.trackChanged("aid")
        onSidChanged: player.trackChanged("sid")

        onFileLoaded: { player.restored = false; player.started = true }
        onTracksChanged: {
            if (player.restored || tracks.length === 0) return
            player.restored = true
            if (player.carry) {
                const c = player.carry
                player.carry = null
                const sub = c.sub ? (c.sub.off ? "no" : player.findTrack("sub", c.sub)) : -1
                const audio = c.audio && !c.audio.off ? player.findTrack("audio", c.audio) : -1
                console.log("player: part carries sub", sub, "audio", audio)
                if (sub !== -1) setProp("sid", sub)
                if (audio !== -1) setProp("aid", audio)
                return
            }
            if (player.subFile !== "") {
                let found = -1
                for (let i = 0; i < tracks.length; ++i)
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
            if (paused) player.showOsd()
            else player.restartOsdTimer()
        }
        onEofChanged: {
            if (!eof) { player.askAtEnd = false; return }
            player.save()
            if (player.hasNext && settings.autoplayNext && (nextCard.asking || player.nobodyThere)) {
                player.panel = ""
                player.askAtEnd = true
                // mpv pauses at the end, which brings up the controls.
                Qt.callLater(function() { player.hideOsd(); if (nextCard.visible) nextCard.focusIn() })
            } else if (player.hasNext && settings.autoplayNext) player.autoNext()
            else if (player.info.kind === "episode" && !player.hasNext) player.finish()
            else exitTimer.start()
        }
        onEndFile: (reason) => {
            if (reason.indexOf("error") === 0) {
                // One damaged subtitle file stops a joined film from opening.
                if (player.film && !player.started && player.film.url !== player.film.plainUrl) {
                    console.warn("Joined film failed with its subtitle files, trying without:", reason)
                    player.film = Object.assign({}, player.film, { url: player.film.plainUrl })
                    mpv.loadFile(player.film.url, player.resumeFilm ? Math.max(0, player.film.position - 3) : 0)
                    return
                }
                console.warn("Playback failed:", reason, player.info.path)
                mpv.stop()   // the sound may go on without the picture
                let f = library.fileState(player.fileId)
                player.failedDrive = f.drive || ""
                player.failure = f.state === "drive" || f.state === "missing" ? f.state : "decode"
                player.hideOsd()
                Qt.callLater(function() { failView.focusCard() })
            }
        }
    }


    Timer { interval: 10000; repeat: true; running: !mpv.paused; onTriggered: player.save() }
    Timer { id: exitTimer; interval: 1200; onTriggered: player.exit() }

    function finish() {
        finished = true
        hideOsd()
        finishTimer.start()
    }
    Timer { id: finishTimer; interval: 7000; onTriggered: player.exit() }

    LoadingLogo {
        id: loadingLogo
        active: player.failure === "" && (!player.started || mpv.buffering || mpv.seeking)
        overVideo: player.started
        title: player.info.title || ""
        logo: player.info.logo || ""
    }

    Rectangle {
        anchors.centerIn: parent
        visible: mpv.paused && !player.askAtEnd && player.panel === "" && !loadingLogo.visible && !player.finished
        width: Theme.px(88); height: width; radius: width / 2
        color: Theme.dimVideo
        Icon { anchors.centerIn: parent; name: "pause"; size: Theme.px(40); color: "white" }
    }

    Binding { target: sounds; property: "suppressed"; value: !mpv.paused }

    Osd {
        id: osd
        anchors.fill: parent
        mpv: mpv
        title: player.info.kind === "episode" ? (player.info.code || "") + " · " + (player.info.episodeTitle || "")
             : (player.info.title || "") + (player.info.part > 0 ? " · " + player.info.code : "")
        hasNext: player.hasNext
        hasPrev: player.hasPrev
        volume: app.volume
        muted: app.muted
        onActivity: player.restartOsdTimer()
        onHideRequested: player.hideOsd()
        cardAbove: nextCard.visible || skipIntro.visible
        onEdgeRight: player.focusCard()
        onEdgeUp: player.focusCard()
        marks: {
            const m = []
            if (skipIntro.usesFound) m.push(player.found.introStart, player.found.introEnd)
            if (settings.findIntros && player.creditsStart === player.found.creditsStart) m.push(player.found.creditsStart)
            return m
        }
        onSeekKey: (dir, autoRepeat, step) => player.seekKey(dir, autoRepeat, step)
        onSeekRelease: (dir) => player.seekRelease(dir)
        videoPath: player.info.path || ""
        files: player.film ? player.film.files : []
        isEpisode: player.info.kind === "episode" || player.info.part > 0
        autoplay: settings.autoplayNext
        fill: player.fill
        onSeekTo: (t) => { player.jumpTo(t); player.restartOsdTimer() }
        showRemaining: app.showRemaining
        onToggleRemaining: app.showRemaining = !app.showRemaining
        onVolumeStep: (dir) => player.setVolume(app.volume + dir * 5)
        onVolumeSet: (level) => player.setVolume(level)
        onAction: (key) => {
            switch (key) {
            case "pause": mpv.togglePause(); break
            case "back30": player.jump(-30); break
            case "fwd30": player.jump(30); break
            case "chapterPrev": player.previousChapter(); break
            case "chapterNext": player.nextChapter(); break
            case "next": player.playNext(); break
            case "prev": player.playPrev(); break
            case "autoplay":
                settings.autoplayNext = !settings.autoplayNext
                app.toast(settings.autoplayNext ? qsTr("Next episode plays on its own") : qsTr("Playback stops after this episode"))
                break
            case "goto": player.openGoto(); return
            case "picture": player.toggleFill(); break
            case "volume": player.toggleMute(); break
            case "subs": player.openPanel("subs"); return
            case "audio": player.openPanel("audio"); return
            case "exit": player.exit(); return
            }
            player.restartOsdTimer()
        }
    }

    VolumeToast {
        visible: player.volumeShown && !osd.volumeFocused
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: Math.max(Theme.space(36), Theme.safeY) }
    }

    SkipIntroButton {
        id: skipIntro
        playback: player
        video: mpv
        controls: osd
        found: player.found
    }

UpNextCard {
        id: nextCard
        playback: player
        video: mpv
        controls: osd
    }

PlaybackFailed {
        id: failView
        playback: player
    }

ShowEndCard {
        id: endCard
        playback: player
    }

    // Kept once made: a subtitle search goes on after closing.
    property SubtitlePanel subPanel: null
    property AudioPanel audioPanel: null
    property TimeDialog timeDialog: null
    function made(current, comp) { return current || comp.createObject(player) }
    Component {
        id: subPanelComp
        SubtitlePanel {
            z: 10   // above the overlay, so its outside-click catcher is too
            mpv: player.video   // not `mpv`: inside a Component that names the panel's own property
            info: player.info
            onClosed: player.closePanel()
            onSubtitleAdded: (path) => {
                player.subFile = path
                mpv.command(["sub-add", path, "select"])
                app.toast(qsTr("Subtitles added"))
            }
        }
    }
    Component {
        id: audioPanelComp
        AudioPanel {
            z: 10   // above the overlay, so its outside-click catcher is too
            mpv: player.video
            onClosed: player.closePanel()
        }
    }
    Component {
        id: timeDialogComp
        TimeDialog {
            onAccepted: (t) => { player.jumpTo(t); player.closePanel() }
            onFinished: player.closePanel()
        }
    }

    readonly property var keyActions: {
        const t = {}
        function on(keys, f) { keys.forEach(function(k) { t[k] = f }) }
        function playPause(paused) {
            if (paused === undefined) mpv.togglePause()
            else mpv.paused = paused
            player.showOsd(osd.activeFocus ? undefined : "bar")
        }
        on([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space, Qt.Key_MediaTogglePlayPause], function() { playPause() })
        on([Qt.Key_MediaPlay], function() { playPause(false) })
        on([Qt.Key_MediaPause], function() { playPause(true) })
        on([Qt.Key_Left], function(e) { player.seekKey(-1, e.isAutoRepeat) })
        on([Qt.Key_Right], function(e) { player.seekKey(1, e.isAutoRepeat) })
        on([Qt.Key_AudioRewind], function() { player.seekBy(-30) })
        on([Qt.Key_AudioForward], function() { player.seekBy(30) })
        on([Qt.Key_PageUp], function() {
            if (mpv.chapters.length > 1) player.previousChapter(); else player.jump(-60)
            player.showOsd("bar")
        })
        on([Qt.Key_PageDown], function() {
            if (mpv.chapters.length > 1) player.nextChapter(); else player.jump(60)
            player.showOsd("bar")
        })
        on([Qt.Key_Up, Qt.Key_Down, Qt.Key_Menu, Qt.Key_Info, Qt.Key_F10], function() { player.showOsd("controls") })
        on([Qt.Key_VolumeUp, Qt.Key_Plus, Qt.Key_Equal, Qt.Key_0], function() { player.setVolume(app.volume + 5) })
        on([Qt.Key_VolumeDown, Qt.Key_Minus, Qt.Key_9], function() { player.setVolume(app.volume - 5) })
        on([Qt.Key_VolumeMute, Qt.Key_M], function() { player.toggleMute() })
        on([Qt.Key_G, Qt.Key_T], function() { player.openGoto() })
        on([Qt.Key_Z], function() { player.toggleFill() })
        on([Qt.Key_F1, Qt.Key_S], function() { player.openPanel("subs") })
        on([Qt.Key_F2, Qt.Key_A], function() { player.openPanel("audio") })
        on([Qt.Key_MediaNext], function() { player.playNext() })
        on([Qt.Key_MediaPrevious], function() { player.jumpTo(0); player.showOsd("bar") })
        on([Qt.Key_MediaStop], function() { player.exit() })
        on([Qt.Key_Escape, Qt.Key_Back, Qt.Key_Backspace], function() {
            if (osd.shown) player.hideOsd()
            else player.exit()
        })
        return t
    }

    Keys.onPressed: (e) => {
        if (player.ignoreRepeat(e)) return
        if (player.failure !== "") {
            if ([Qt.Key_Escape, Qt.Key_Back, Qt.Key_Backspace, Qt.Key_MediaStop].indexOf(e.key) >= 0)
                player.exit()
            e.accepted = true
            return
        }
        if (player.finished) {
            if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Escape, Qt.Key_Back, Qt.Key_Backspace, Qt.Key_MediaStop].indexOf(e.key) >= 0)
                player.exit()
            e.accepted = true
            return
        }
        if (nextCard.visible) {
            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { player.playNext(); e.accepted = true; return }
            if (e.key === Qt.Key_Escape || e.key === Qt.Key_Back || e.key === Qt.Key_Backspace) { nextCard.decline(); e.accepted = true; return }
        }
        const act = player.keyActions[e.key]
        if (!act) return
        act(e)
        e.accepted = true
    }
    Keys.onReleased: (e) => {
        if ((e.key === Qt.Key_Left || e.key === Qt.Key_Right) && !e.isAutoRepeat) {
            player.seekRelease(e.key === Qt.Key_Left ? -1 : 1)
            e.accepted = true
        }
    }
}
