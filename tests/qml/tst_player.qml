import QtQuick
import QtTest
import Vaata

TestCase {
    id: tc
    name: "Player"
    width: 1280
    height: 800
    visible: true
    when: windowShown

    Component { id: comp; Player { width: 1280; height: 800 } }
    readonly property var twoSubs: [{ type: "audio", id: 1, lang: "eng", title: "" }, { type: "audio", id: 2, lang: "ukr", title: "" },
                                    { type: "sub", id: 1, lang: "eng", title: "" }, { type: "sub", id: 2, lang: "ukr", title: "" }]

    function answer(id, extra) {
        const a = library.answers
        a["play item " + id] = Object.assign({ id: id, path: "/m/" + id + ".mkv", kind: "episode", title: "Dark", episodeTitle: "Two",
                                               code: "S1 E" + id, season: 1, episode: id, nextId: id < 4 ? id + 1 : -1, prevId: id - 1 || -1 }, extra)
        library.answers = a
    }
    function init() {
        tryCompare(app, "playbackOwner", null)
        settings.reset()
        library.answers = ({})
        for (let id = 1; id <= 4; ++id) answer(id)
        library.calls = []
        opensubs.calls = []
        seekFrames.close()
        seekFrames.wants = []
        app.backs = 0
        app.volume = 100
        app.muted = false
    }
    function open(id, start) {
        const p = createTemporaryObject(comp, tc, { itemId: id, startPosition: start || 0 })
        p.forceActiveFocus()
        return p
    }
    function play(p, position) {
        p.video.duration = 1000
        p.video.fileLoaded()
        p.video.position = position
        return p
    }
    function calls(name) { return library.calls.filter(function(c) { return c.startsWith(name + " ") }) }
    // Opening a video first ends an empty session, which the library ignores.
    function sessions() { return calls("recordSession").slice(1) }

    function test_startsALittleEarlier() {
        const p = open(1, 100)
        compare(p.video.loads, ["/m/1.mkv 97"])
        verify(library.playing)
        verify(inhibitor.active)
        compare(open(1, 2).video.loads, ["/m/1.mkv 0"])
    }
    function test_savedChoicesComeBack() {
        answer(1, { sid: "2", aid: "2", subDelay: -0.5, fill: true })
        const p = open(1)
        compare(p.video.subDelay, -0.5)
        compare(p.video.props.panscan, 1)
        p.video.tracks = twoSubs
        compare([p.video.sid, p.video.aid], ["2", "2"])
        p.video.setProp("sid", "no")
        p.video.tracks = twoSubs.slice()
        compare(p.video.sid, "no")
    }
    function test_savedSubtitleFile() {
        answer(1, { subFile: "/m/1.en.srt" })
        const p = open(1)
        p.video.tracks = twoSubs.concat([{ type: "sub", id: 3, "external-filename": "/m/1.en.srt" }])
        compare(p.video.sid, "3")
        const q = open(1)
        q.video.tracks = twoSubs
        compare(q.video.commands, ["sub-add /m/1.en.srt select"])
    }

    function test_mediaControlsShowWhatPlays() {
        answer(1, { cover: "file:///c.jpg" })
        const p = play(open(1), 400)
        compare(mediaControls.now, { id: 1, title: "S1 E1 · Two", from: "Dark", cover: "file:///c.jpg", next: true, previous: true,
                                     duration: 1000, paused: false, speed: 1, volume: 1 })
        compare(mediaControls.position, 400)
        p.video.paused = true
        app.muted = true
        compare([mediaControls.now.paused, mediaControls.now.volume], [true, 0])
        p.playNext()
        compare(mediaControls.now.id, 2)
        ignoreWarning(/Playback failed/)
        p.video.endFile("error: x")
        compare(mediaControls.now, {})
    }
    function test_mediaControlsPlay() {
        const p = play(open(1), 400)
        p.hideOsd()
        mediaControls.asked("playPause", 0)
        verify(p.video.paused)
        mediaControls.asked("play", 0)
        mediaControls.asked("play", 0)
        verify(!p.video.paused)
        mediaControls.asked("pause", 0)
        verify(p.video.paused)
        mediaControls.asked("seek", -30)
        compare(p.video.position, 370)
        mediaControls.asked("position", 100)
        mediaControls.asked("seek", 5)
        compare(p.video.position, 105)
        mediaControls.asked("volume", 0.62)
        compare(app.volume, 62)
        mediaControls.asked("previous", 0)
        compare(p.video.position, 0)
        mediaControls.asked("seek", 5)
        compare(p.video.position, 5)
        mediaControls.asked("next", 0)
        compare(p.itemId, 2)
        mediaControls.asked("stop", 0)
        compare(app.backs, 1)
        compare(mediaControls.now, {})
    }
    // Paused by leaving the window, it plays on when that comes back, unless a button outside the app said otherwise.
    function test_mediaControlsPauseStays() {
        const p = play(open(1), 400)
        p.pausedAway = true
        mediaControls.asked("seek", 10)
        verify(p.pausedAway)
        mediaControls.asked("pause", 0)
        verify(!p.pausedAway)
    }
    function test_mediaControlsCountAsSomebodyThere() {
        const p = play(open(1), 400)
        p.unattended = 2
        mediaControls.asked("volume", 0.5)
        compare(p.unattended, 0)
    }

    function test_leavingSavesOnce() {
        const p = play(open(1), 400)
        p.video.setProp("sid", 2)
        p.hideOsd()
        keyClick(Qt.Key_Escape)
        p.exit()
        compare(app.backs, 1)
        compare(calls("saveProgress"), ["saveProgress 1 400 1000"])
        compare(calls("saveTrackPrefs"), ["saveTrackPrefs 1 2 no 0 "])
        compare(sessions(), ["recordSession 1 false"])
        p.destroy()
        tryCompare(app, "playbackOwner", null)
        compare(calls("saveProgress").length, 1)
        verify(!library.playing)
        verify(!inhibitor.active)
    }
    function test_closedWithoutLeavingSaves() {
        const p = play(open(1), 400)
        p.destroy()
        tryCompare(app, "playbackOwner", null)
        compare(calls("saveProgress"), ["saveProgress 1 400 1000"])
    }
    function test_savesWhilePlaying() {
        const p = play(open(1), 400)
        tryVerify(function() { return calls("saveProgress").length === 1 }, 12000)
        p.video.paused = true
        compare(calls("saveProgress").length, 2)
    }
    function test_nothingIsSavedBeforeItLoads() {
        const p = open(1)
        p.exit()
        compare(calls("saveProgress"), [])
    }
    function test_nearTheEndCountsAsWatched_data() {
        return [{ tag: "middle", at: 500, done: "false" }, { tag: "90%", at: 900, done: "true" }]
    }
    function test_nearTheEndCountsAsWatched(row) {
        play(open(1), row.at).exit()
        compare(sessions(), ["recordSession 1 " + row.done])
    }

    function test_nextFinishesThisOne() {
        const p = play(open(1), 950)
        p.playNext()
        compare(p.itemId, 2)
        compare(p.video.loads, ["/m/1.mkv 0", "/m/2.mkv 0"])
        compare(calls("saveProgress"), ["saveProgress 1 950 1000", "saveProgress 1 1000 1000"])
        compare(sessions(), ["recordSession 1 true"])
        play(p, 5)
        p.playPrev()
        compare(p.itemId, 1)
        compare(calls("saveProgress").pop(), "saveProgress 2 5 1000")
    }
    function test_theEnd_data() {
        return [{ tag: "next plays", id: 1, auto: true, item: 2, leaves: false },
                { tag: "autoplay off", id: 1, auto: false, item: 1, leaves: true },
                { tag: "film", id: 1, auto: true, item: 1, leaves: true, film: { kind: "movie", nextId: -1 } }]
    }
    function test_theEnd(row) {
        settings.autoplayNext = row.auto
        if (row.film) answer(1, row.film)
        const p = play(open(row.id), 1000)
        p.video.eof = true
        compare(p.itemId, row.item)
        if (row.leaves) tryCompare(app, "backs", 1, 2000)
        else compare(app.backs, 0)
    }
    function test_lastEpisodeSaysSo() {
        settings.autoplayNext = true
        const p = play(open(4), 1000)
        p.video.eof = true
        verify(p.finished)
        compare(app.backs, 0)
        keyClick(Qt.Key_Return)
        compare(app.backs, 1)
    }
    function test_asksOnTheThirdInARow() {
        settings.autoplayNext = true
        const p = play(open(1), 1000)
        p.video.eof = true
        play(p, 1000).video.eof = true
        compare(p.itemId, 3)
        play(p, 1000).video.eof = true
        compare(p.itemId, 3)
        verify(p.askAtEnd)
        keyInjector.keyPressed(Qt.Key_A)
        verify(!p.nobodyThere)
    }

    function test_quickTapsAddUp() {
        const p = play(open(1), 100)
        keyClick(Qt.Key_Right)
        compare(p.video.position, 110)
        p.video.position = 101   // mpv is still on its way
        keyClick(Qt.Key_Right)
        compare(p.video.position, 120)
        wait(750)
        keyClick(Qt.Key_Left)
        compare(p.video.position, 110)
    }
    function test_seekStaysInTheVideo() {
        const p = play(open(1), 5)
        keyClick(Qt.Key_Left)
        compare(p.video.position, 0)
        p.jump(5000)
        compare(p.video.position, 999)
    }
    function test_holdScrubs_data() { return [{ tag: "let go", cancel: false }, { tag: "back", cancel: true }] }
    function test_holdScrubs(row) {
        const p = play(open(1), 100)
        keySender.send(Qt.Key_Right, true, false)
        keySender.send(Qt.Key_Right, true, true)
        verify(!p.scrubbing, "one early repeat")
        wait(Theme.scrubDelay + 30)
        keySender.send(Qt.Key_Right, true, true)
        verify(p.scrubbing)
        wait(60)
        keySender.send(Qt.Key_Right, true, true)
        verify(p.scrubPos > 100)
        compare(p.video.seeks, 0)
        const at = p.scrubPos
        if (row.cancel) keyClick(Qt.Key_Escape)
        keySender.send(Qt.Key_Right, false, false)
        verify(!p.scrubbing)
        compare(p.video.position, row.cancel ? 100 : at)
        compare(app.backs, 0)
    }

    // Far from the start, with a picture.
    function seekFar() {
        const p = play(open(1), 100)
        p.video.duration = 36000
        keySender.send(Qt.Key_Right, true, false)
        wait(Theme.scrubDelay + 30)
        keySender.send(Qt.Key_Right, true, true)
        p.scrubPos = 5000
        p.scrubStart -= 10000
        keySender.send(Qt.Key_Right, true, true)
        tryVerify(() => seekFrames.wants.length > 0)
        seekFrames.source = "image://seek/1"
        return p
    }
    function test_turningWhileHolding() {
        const p = seekFar(), at = p.scrubPos
        keySender.send(Qt.Key_Left, true, false)
        verify(p.scrubbing)
        compare(p.scrubPos, at)
        keySender.send(Qt.Key_Right, false, false)
        verify(p.scrubbing, "the old key came up")
        compare(p.video.seeks, 0)
        wait(60)
        keySender.send(Qt.Key_Right, true, true)
        compare(p.scrubPos, at)
        keySender.send(Qt.Key_Left, true, true)
        verify(p.scrubPos < at && p.scrubPos > at - 100, p.scrubPos - at)
        const end = p.scrubPos
        keySender.send(Qt.Key_Left, false, false)
        verify(!p.scrubbing)
        compare(p.video.seeks, 1)
        compare(p.video.position, end)
    }
    function test_turningAfterLettingGo_data() { return [{ tag: "back", key: Qt.Key_Left, dir: -1 }, { tag: "on", key: Qt.Key_Right, dir: 1 }] }
    function test_turningAfterLettingGo(row) {
        const p = seekFar()
        keySender.send(Qt.Key_Right, false, false)
        const at = p.scrubPos, wants = seekFrames.wants.length
        p.video.position = 100   // mpv still tells the old one
        wait(100)
        keySender.send(row.key, true, false)
        wait(Theme.scrubDelay + 30)
        compare(seekFrames.source, "image://seek/1")
        keySender.send(row.key, true, true)
        wait(60)
        keySender.send(row.key, true, true)
        verify(row.dir * (p.scrubPos - at) > 0 && Math.abs(p.scrubPos - at) < 100, p.scrubPos - at)
        verify(seekFrames.wants.length > wants, "asks for the next one at once")
        keySender.send(row.key, false, false)
    }
    function controls(p) { return p.children.find(c => c.seekPreview !== undefined) }
    function test_jumpElsewhereRightAfterASeek_data() {
        return [{ tag: "place on the bar", go: p => controls(p).seekTo(20000), at: 20000 },
                { tag: "found intro", go: p => p.jumpTo(20000), at: 20000 },
                { tag: "next chapter", go: p => { p.nextChapter(); p.video.position = 3000 }, at: 3000 },
                { tag: "start", go: () => keyClick(Qt.Key_MediaPrevious), at: 0 },
                { tag: "from outside, slow disk", go: p => { mediaControls.asked("position", 20000); p.video.position = 100 }, at: 20000 }]
    }
    function test_jumpElsewhereRightAfterASeek(row) {
        const p = seekFar()
        p.video.chapters = [{ time: 0 }, { time: 3000 }]
        p.video.chapter = 0
        keySender.send(Qt.Key_Right, false, false)
        wait(200)
        row.go(p)
        wait(200)
        keyClick(Qt.Key_Right)
        compare(p.video.position, row.at + 10)
    }
    function test_seekEndsWhenTheFocusLeavesTheHeldButton() {
        const p = play(open(1), 100)
        p.showOsd("controls")
        keyClick(Qt.Key_Right)
        keySender.send(Qt.Key_Return, true, false)
        wait(Theme.scrubDelay + 30)
        keySender.send(Qt.Key_Return, true, true)
        verify(p.scrubbing)
        keyClick(Qt.Key_Left)
        keySender.send(Qt.Key_Return, false, false)
        verify(!p.scrubbing)
        compare(p.video.seeks, 1)
    }
    function test_pictureStaysInPlaceOnASlowDisk() {
        const p = seekFar(), picture = findChild(p, "seekPicture")
        keySender.send(Qt.Key_Right, false, false)
        p.video.position = 100   // mpv still tells the old one
        const x = picture.x
        verify(x > 0)
        wait(600)
        keySender.send(Qt.Key_Right, true, false)
        wait(500)
        verify(picture.shown)
        compare(picture.x, x)
        keySender.send(Qt.Key_Right, false, false)
    }
    function test_aSlowSecondPress() {
        const p = seekFar()
        keySender.send(Qt.Key_Right, false, false)
        const at = p.scrubPos
        p.video.position = 100   // mpv still tells the old one
        wait(400)
        keySender.send(Qt.Key_Left, true, false)
        wait(Theme.scrubDelay + 30)
        keySender.send(Qt.Key_Left, true, true)
        fuzzyCompare(p.scrubPos, at, 100)
        keySender.send(Qt.Key_Left, false, false)
    }
    function test_aTapRightAfterASeek() {
        const p = seekFar()
        keySender.send(Qt.Key_Right, false, false)
        const at = p.scrubPos
        p.video.position = 100   // mpv still tells the old one
        keySender.send(Qt.Key_Left, true, false)
        keySender.send(Qt.Key_Left, false, false)
        compare(p.video.position, at - 10)
        verify(!findChild(p, "seekPicture").shown, "it shows another time")
    }
    function test_slowerWithAPicture_data() { return [{ tag: "picture", picture: true }, { tag: "none", picture: false }] }
    function test_slowerWithAPicture(row) {
        const p = play(open(1), 100)
        p.video.duration = 36000
        keySender.send(Qt.Key_Right, true, false)
        wait(Theme.scrubDelay + 30)
        keySender.send(Qt.Key_Right, true, true)
        p.scrubPos = 5000
        p.scrubStart -= 10000
        keySender.send(Qt.Key_Right, true, true)
        tryVerify(() => seekFrames.wants.length > 0)
        if (row.picture) seekFrames.source = "image://seek/1"
        keySender.send(Qt.Key_Right, true, true)
        const at = p.scrubPos, from = Date.now()
        wait(60)
        keySender.send(Qt.Key_Right, true, true)
        const speed = (p.scrubPos - at) / (Date.now() - from) * 1000
        verify(row.picture ? speed > 200 && speed < 500 : speed > 3000, speed)
        keySender.send(Qt.Key_Right, false, false)
        compare(p.video.position, p.scrubPos)
    }
    function test_closingDropsThePicture_data() { return [{ tag: "closed", next: false }, { tag: "next episode", next: true }] }
    function test_closingDropsThePicture(row) {
        const p = play(open(1), 5)
        seekFrames.source = "image://seek/1"
        if (row.next) p.load(2, 0)
        else p.destroy()
        tryCompare(seekFrames, "source", "")
    }

    function test_creditsStart_data() {
        const chapters = [{ title: "Credits", time: 10 }, { title: "Ending", time: 900 }]
        return [{ tag: "chapter", chapters: chapters, start: 900 },
                { tag: "found", found: { creditsStart: 800, creditsVotes: 2 }, start: 800 },
                { tag: "found once", found: { creditsStart: 800, creditsVotes: 1 }, start: 960 },
                { tag: "found too early", found: { creditsStart: 300, creditsVotes: 3 }, start: 960 },
                { tag: "guess", start: 960 }]
    }
    function test_creditsStart(row) {
        const p = play(open(1), 5)
        compare(calls("requestSegments"), ["requestSegments 1"])
        p.video.chapters = row.chapters || []
        if (row.found) library.segmentsFound(1, row.found)
        library.segmentsFound(2, { creditsStart: 700, creditsVotes: 9 })
        compare(p.creditsStart, row.start)
    }

    function test_failure_data() {
        return [{ tag: "damaged", state: { state: "ok" }, failure: "decode" },
                { tag: "drive", state: { state: "drive", drive: "SanDisk" }, failure: "drive" },
                { tag: "missing", state: { state: "missing" }, failure: "missing" }]
    }
    function test_failure(row) {
        library.answers = Object.assign(library.answers, { "file item 1": row.state })
        const p = open(1)
        ignoreWarning(/Playback failed/)
        p.video.endFile("error: no")
        compare(p.failure, row.failure)
        compare(p.failedDrive, row.state.drive || "")
        verify(!p.awake)
        keyClick(Qt.Key_Escape)
        compare(app.backs, 1)
    }
    function test_tryAgain() {
        const p = open(1)
        ignoreWarning(/Playback failed/)
        p.video.endFile("error: no")
        tryVerify(function() { return !p.activeFocus || tc.Window.activeFocusItem !== p })
        keyClick(Qt.Key_Return)
        compare(p.failure, "")
        compare(p.video.loads.length, 2)
    }

    readonly property var film: ({ url: "edl://a", plainUrl: "edl://plain", position: 500, tracks: [],
                                   files: [{ id: 1, start: 0, path: "/m/1.mkv" }, { id: 2, start: 1000, path: "/m/2.mkv" }] })
    function openJoined(start, extra) {
        answer(1, { kind: "movie", joined: true, nextId: -1 })
        const p = open(1, start)
        compare(calls("requestJoined"), ["requestJoined 1"])
        compare(p.video.loads, [])
        library.joinedReady(2, film)
        compare(p.video.loads, [])
        library.joinedReady(1, Object.assign({}, film, extra))
        return p
    }
    function test_joinedFilmResumes() {
        compare(openJoined(200).video.loads, ["edl://a 497"])
    }
    function test_joinedFilmFromTheStart() {
        compare(openJoined(0).video.loads, ["edl://a 0"])
    }
    function test_unreadableJoinedFilmOpensTheFirstFile() {
        compare(openJoined(0, { url: "" }).video.loads, ["/m/1.mkv 0"])
    }
    function test_joinedFilmWithoutItsSubtitles() {
        const p = openJoined(0)
        ignoreWarning(/trying without/)
        p.video.endFile("error: subtitles")
        compare(p.video.loads, ["edl://a 0", "edl://plain 0"])
        compare(p.failure, "")
        ignoreWarning(/Playback failed/)
        p.video.endFile("error: again")
        compare(p.failure, "decode")
    }
    function test_joinedFilmKeepsTheLanguage() {
        const audio = function(lang) { return { type: "audio", lang: lang, title: "" } }
        const p = openJoined(0, { tracks: [[audio("eng"), audio("ukr")], [audio("ukr"), audio("eng")]] })
        p.video.duration = 2000
        p.video.setProp("aid", "1")
        p.video.fileLoaded()
        tryCompare(p, "settled", true, 2000)
        p.video.setProp("aid", "2")
        p.video.position = 1500
        compare(p.fileId, 2)
        compare(p.video.aid, "1")
        p.exit()
        compare(calls("saveTrackPrefs"), ["saveTrackPrefs 1 no 2 0 "])
    }
    function test_missingSubtitlesComeBackInTheNextFile() {
        const sub = { type: "sub", lang: "eng", title: "" }
        const p = openJoined(0, { tracks: [[sub], [], [sub]], files: film.files.concat([{ id: 3, start: 1500, path: "/m/3.mkv" }]) })
        p.video.duration = 2000
        p.video.setProp("sid", "1")
        p.video.fileLoaded()
        tryCompare(p, "settled", true, 2000)
        p.video.position = 1200
        compare(p.video.sid, "no")
        p.video.position = 1600
        compare(p.video.sid, "1")
    }
    function test_nextPartKeepsTheTracks() {
        answer(1, { kind: "movie", part: 1, nextId: 2 })
        answer(2, { kind: "movie", part: 2, nextId: -1 })
        const p = play(open(1), 900)
        p.video.tracks = twoSubs
        p.video.setProp("aid", 2)
        p.video.setProp("sid", "no")
        p.video.setProp("sub-delay", 0.3)
        p.playNext()
        compare(p.video.subDelay, 0.3)
        p.video.setProp("sid", 1)
        p.video.tracks = [{ type: "audio", id: 1, lang: "ukr", title: "" }, { type: "audio", id: 2, lang: "eng", title: "" }]
        compare([p.video.aid, p.video.sid], ["1", "no"])
    }

    function test_fillCropsItsOwnFileOnly() {
        const p = play(open(1), 5)
        keyClick(Qt.Key_Z)
        compare(calls("setFill"), ["setFill 1 true"])
        compare(calls("requestCrop"), ["requestCrop 1"])
        compare(p.video.props.panscan, 1)
        library.cropFound(2, "100x100")
        compare(p.video.props["video-crop"], "")
        library.cropFound(1, "1920x800")
        compare(p.video.props["video-crop"], "1920x800")
        keyClick(Qt.Key_Z)
        library.cropFound(1, "1920x800")
        compare([p.video.props.panscan, p.video.props["video-crop"]], [0, ""])
    }
    function test_tvOffPauses() {
        const p = play(open(1), 5)
        settings.pauseWhenAway = false
        cec.tvTurnedOff()
        verify(!p.video.paused)
        settings.pauseWhenAway = true
        cec.tvTurnedOff()
        verify(p.video.paused)
        verify(!inhibitor.active)
    }
    function test_backHidesTheControlsFirst() {
        const p = play(open(1), 5)
        keyClick(Qt.Key_Down)
        verify(p.controls.activeFocus)
        keyClick(Qt.Key_Escape)
        verify(!p.controls.shown)
        compare(app.backs, 0)
        p.showOsd()
        verify(!p.controls.activeFocus)
        keyClick(Qt.Key_Escape)
        verify(!p.controls.shown)
        compare(app.backs, 0)
        keyClick(Qt.Key_Escape)
        compare(app.backs, 1)
    }
    function test_volumeAndMute() {
        const p = play(open(1), 5)
        keyClick(Qt.Key_M)
        compare([app.muted, p.video.props.mute], [true, true])
        keyClick(Qt.Key_VolumeDown)
        compare([app.volume, app.muted, p.video.props.volume], [95, false, 95])
        app.volume = Theme.maxVolume
        keyClick(Qt.Key_VolumeUp)
        compare(app.volume, Theme.maxVolume)
    }
    function test_aHeldKeyRunsOnce() {
        play(open(1), 5)
        keySender.send(Qt.Key_M, true, false)
        keySender.send(Qt.Key_M, true, true)
        verify(app.muted)
        keySender.send(Qt.Key_M, false, false)
    }

    function test_controlButtons() {
        const p = play(open(1), 100)
        p.showOsd("controls")
        compare(p.controls.zone, "controls")
        keyClick(Qt.Key_Return)
        verify(p.video.paused)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Return)
        compare(p.video.position, 130)
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Return)
        compare(p.itemId, 2)
    }
    function test_controlZones() {
        const p = play(open(1), 100)
        p.video.chapters = [{ title: "One", time: 0 }, { title: "Two", time: 300 }]
        p.video.chapter = 0
        p.showOsd("controls")
        for (const zone of ["bar", "times", "top"]) {
            keyClick(Qt.Key_Up)
            compare(p.controls.zone, zone)
        }
        for (const zone of ["times", "bar", "controls", "chapters"]) {
            keyClick(Qt.Key_Down)
            compare(p.controls.zone, zone)
        }
        keyClick(Qt.Key_Right)
        keyClick(Qt.Key_Return)
        compare(p.video.position, 300)
    }

    function test_goToTime_data() {
        return [{ tag: "typed", keys: "1234", key: Qt.Key_Return, at: 754 }, { tag: "past the end", keys: "5959", key: Qt.Key_Return, at: 999 },
                { tag: "cancelled", keys: "1234", key: Qt.Key_Escape, at: 100 }]
    }
    function test_goToTime(row) {
        const p = play(open(1), 100)
        keyClick(Qt.Key_G)
        compare(p.panel, "goto")
        for (const k of row.keys) keyClick(k)
        keyClick(row.key)
        compare(p.panel, "")
        compare(p.video.position, row.at)
        verify(p.activeFocus)
    }

    function test_subtitleTrack() {
        const p = play(open(1), 100)
        p.video.tracks = twoSubs
        keyClick(Qt.Key_S)
        compare(p.panel, "subs")
        keyClick(Qt.Key_Right)
        compare(p.video.sid, "1")
        keyClick(Qt.Key_Return)
        tryVerify(function() { return p.subPanel.page === "tracks" })
        wait(0)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        compare(p.video.sid, "2")
        compare(p.video.position, 100, "the arrows stay in the panel")
        keyClick(Qt.Key_Escape)
        keyClick(Qt.Key_Escape)
        compare(p.panel, "")
        compare(app.backs, 0)
    }
    function findOnline(p) {
        keyClick(Qt.Key_S)
        p.subPanel.openOnline()
        tryCompare(p.subPanel, "page", "online")
        compare(opensubs.calls, ["search /m/1.mkv Dark 1 1"])
    }
    readonly property var oneResult: [{ fileId: 7, language: "en", name: "Dark", downloads: 5, hashMatch: true }]
    function test_subtitlesFromTheService() {
        const p = play(open(1), 100)
        findOnline(p)
        opensubs.results(oneResult)
        wait(0)
        keyClick(Qt.Key_Return)
        compare(opensubs.calls[1], "download 7 /m/1.mkv en")
        opensubs.busy = true
        compare([p.subPanel.searching, p.subPanel.onlineStatus, p.subPanel.onlineRows[0].busy()], [false, "", true])
        opensubs.error("Couldn't sign in")
        compare([p.subPanel.onlineStatus, p.subPanel.onlineRows[0].busy()], ["", true])
        opensubs.busy = false
        opensubs.downloaded("/m/1.en.srt")
        verify(!p.subPanel.onlineRows[0].busy())
        compare(p.video.commands, ["sub-add /m/1.en.srt select"])
        p.exit()
        compare(calls("saveTrackPrefs"), ["saveTrackPrefs 1 no no 0 /m/1.en.srt"])
    }
    function test_lateSubtitlesAreForTheLastVideo() {
        const p = play(open(1), 100)
        findOnline(p)
        opensubs.results(oneResult)
        wait(0)
        keyClick(Qt.Key_Return)
        p.load(2, 0)
        opensubs.downloaded("/m/1.en.srt")
        compare(p.video.commands, [])
        compare(p.subFile, "")
    }
    function test_subtitleSearchErrors() {
        const p = play(open(1), 100)
        findOnline(p)
        opensubs.busy = true
        verify(p.subPanel.searching)
        opensubs.busy = false
        opensubs.error("Offline")
        compare([p.subPanel.onlineKind, p.subPanel.onlineStatus], ["error", "Offline"])
        p.subPanel.searchOnline()
        opensubs.results([])
        compare(p.subPanel.onlineKind, "none")
        opensubs.configured = false
        p.subPanel.searchOnline()
        compare(p.subPanel.onlineKind, "nokey")
        opensubs.configured = true
    }

    function test_audioPanel() {
        const p = play(open(1), 100)
        p.video.tracks = twoSubs
        p.video.setProp("aid", 1)
        keyClick(Qt.Key_A)
        compare(p.panel, "audio")
        keyClick(Qt.Key_Right)
        compare(p.video.aid, "2")
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        verify(settings.nightMode)
        verify(p.video.props.af.length > 0)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Right)
        compare(p.video.speed, 1.1)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Left)
        compare(p.video.props["audio-delay"], -0.05)
        keyClick(Qt.Key_F2)
        compare(p.panel, "")
    }
}
