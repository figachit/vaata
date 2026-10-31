import QtQuick
import Kinazal

FocusScope {
    id: player
    property int itemId: 0
    property real startPosition: 0
    property var info: ({})
    property string panel: ""            // "", "subs", "audio"
    property int repeatCount: 0
    property bool nextDismissed: false
    property string subFile: ""          // external subtitle chosen by the user
    property bool restored: false

    readonly property real remaining: mpv.duration - mpv.position
    readonly property bool hasNext: (info.nextId || -1) > 0
    readonly property var chapterNow: mpv.chapter >= 0 && mpv.chapter < mpv.chapters.length ? mpv.chapters[mpv.chapter] : null
    readonly property bool inIntro: chapterNow !== null && /^(intro|opening|op|recap|previously)/i.test(chapterNow.title || "")
                                    && mpv.chapter + 1 < mpv.chapters.length

    function load(id, start) {
        save()
        itemId = id
        info = library.playInfo(id)
        nextDismissed = false
        restored = false
        subFile = info.subFile || ""
        mpv.setProp("sub-delay", info.subDelay || 0)
        mpv.loadFile(info.path, start)
        showOsd()
    }

    function save() {
        if (itemId <= 0 || !(mpv.duration > 0)) return
        library.saveProgress(itemId, mpv.position, mpv.duration)
        library.saveTrackPrefs(itemId, mpv.sid, mpv.aid, mpv.subDelay, subFile)
    }

    function applySubStyle() {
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
            mpv.setProp("sub-border-size", 3)
            mpv.setProp("sub-shadow-offset", 1)
        }
    }
    function applyAudio() {
        mpv.setProp("af", settings.nightMode ? "lavfi=[dynaudnorm=f=250:g=15:p=0.9]" : "")
    }

    function exit() {
        save()
        mpv.stop()
        app.back()
    }
    function playNext() {
        if (!hasNext) return
        nextCard.visible = false
        library.saveProgress(itemId, mpv.duration, mpv.duration)   // finished
        load(info.nextId, 0)
    }

    function showOsd() {
        osd.shown = true
        osdTimer.restart()
    }
    function seekBy(sec) {
        mpv.seek(sec, false)
        showOsd()
    }
    function nextChapter() {
        if (mpv.chapters.length > 1 && mpv.chapter + 1 < mpv.chapters.length)
            mpv.setProp("chapter", mpv.chapter + 1)
    }
    function openPanel(name) {
        panel = name
        osd.shown = false
        osd.releaseControls()
        if (name === "subs") subPanel.show()
        else audioPanel.show()
    }
    function closePanel() {
        panel = ""
        player.forceActiveFocus()
    }

    Component.onCompleted: {
        mpv.setProp("slang", settings.subtitleLanguages)
        mpv.setProp("alang", settings.audioLanguages)
        applySubStyle()
        applyAudio()
        load(itemId, startPosition)
        inhibitor.active = true
    }
    Component.onDestruction: {
        save()
        inhibitor.active = false
    }

    Connections {
        target: settings
        function onSubScaleChanged() { player.applySubStyle() }
        function onSubPosChanged() { player.applySubStyle() }
        function onSubColorChanged() { player.applySubStyle() }
        function onSubBackgroundChanged() { player.applySubStyle() }
        function onNightModeChanged() { player.applyAudio() }
    }
    Connections {
        target: Qt.application
        function onStateChanged() { if (Qt.application.state !== Qt.ApplicationActive) player.save() }
    }

    MpvItem {
        id: mpv
        anchors.fill: parent

        onFileLoaded: player.restored = false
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
        }
        onEofChanged: {
            if (!eof) return
            player.save()
            if (player.hasNext && settings.autoplayNext && !player.nextDismissed) player.playNext()
            else exitTimer.start()
        }
        onEndFile: (reason) => {
            if (reason.indexOf("error") === 0) {
                app.toast(qsTr("Cannot play this file (%1)").arg(reason))
                exitTimer.start()
            }
        }
        onChapterChanged: if (player.inIntro && settings.skipIntro) player.nextChapter()
    }

    // Mouse: move to show the controls, click to pause (or close an open
    // panel), double-click for fullscreen, wheel to seek.
    MouseArea {
        id: videoMouse
        anchors.fill: parent
        hoverEnabled: true
        onPositionChanged: if (player.panel === "") player.showOsd()
        onClicked: {
            if (player.panel === "subs") subPanel.close(true)
            else if (player.panel === "audio") audioPanel.close()
            else { mpv.togglePause(); player.showOsd() }
        }
        onDoubleClicked: {
            mpv.togglePause()   // undo the first click's pause toggle
            app.toggleFullScreen()
        }
        onWheel: (w) => player.seekBy(w.angleDelta.y > 0 ? 10 : -10)
    }

    Timer { id: saveTimer; interval: 10000; repeat: true; running: !mpv.paused; onTriggered: player.save() }
    Timer { id: exitTimer; interval: 1200; onTriggered: player.exit() }
    Timer {
        id: osdTimer
        interval: 3500
        onTriggered: if (!mpv.paused && !osd.controlsFocused) osd.shown = false
    }

    // Buffering / paused indicators
    Rectangle {
        anchors.centerIn: parent
        visible: mpv.buffering || (mpv.paused && player.panel === "")
        width: Theme.px(88); height: width; radius: width / 2
        color: "#99000000"
        Text {
            anchors.centerIn: parent
            text: mpv.buffering ? "…" : "❚❚"
            color: "white"
            font.pixelSize: Theme.px(30)
        }
    }

    Osd {
        id: osd
        anchors.fill: parent
        mpv: mpv
        title: player.info.title || ""
        subtitle: player.info.subtitle || ""
        hasNext: player.hasNext
        onAction: (key) => {
            switch (key) {
            case "pause": mpv.togglePause(); break
            case "subs": player.openPanel("subs"); break
            case "audio": player.openPanel("audio"); break
            case "chapter": player.nextChapter(); break
            case "next": player.playNext(); break
            case "exit": player.exit(); break
            }
            osdTimer.restart()
        }
        Keys.onUpPressed: { osd.releaseControls(); player.forceActiveFocus(); player.showOsd() }
        Keys.onEscapePressed: { osd.releaseControls(); player.forceActiveFocus(); player.showOsd() }
    }

    // Skip intro (Netflix style: the button takes A while visible).
    Button {
        id: skipIntro
        visible: player.inIntro && !settings.skipIntro && player.panel === ""
        anchors { right: parent.right; rightMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(150) }
        text: qsTr("Skip intro")
        primary: true
        onActivated: player.nextChapter()
    }

    // Up next card
    Rectangle {
        id: nextCard
        visible: player.hasNext && settings.autoplayNext && !player.nextDismissed && mpv.duration > 300
                 && player.remaining > 0 && player.remaining < 30 && player.panel === ""
        anchors { right: parent.right; rightMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(150) }
        width: Theme.px(360); height: Theme.px(110)
        radius: Theme.radius * 1.5
        color: "#E6161A21"
        readonly property int countdown: Math.max(0, Math.ceil(player.remaining - 20))
        onCountdownChanged: if (visible && countdown === 0) player.playNext()
        Column {
            anchors { fill: parent; margins: Theme.px(16) }
            spacing: Theme.px(6)
            Text {
                text: qsTr("Next episode in %1 s").arg(nextCard.countdown)
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
                font.weight: Font.DemiBold
            }
            HintBar { hints: [{ btn: "A", text: qsTr("Play now") }, { btn: "B", text: qsTr("Cancel") }] }
        }
    }

    SubtitlePanel {
        id: subPanel
        mpv: mpv
        info: player.info
        onClosed: player.closePanel()
        onSubtitleAdded: (path) => {
            player.subFile = path
            mpv.command(["sub-add", path, "select"])
            app.toast(qsTr("Subtitle added"))
        }
    }
    AudioPanel {
        id: audioPanel
        mpv: mpv
        onClosed: player.closePanel()
    }

    // Hardware decoding indicator in the OSD corner (useful for diagnosing).
    Text {
        visible: osd.shown
        anchors { right: parent.right; rightMargin: Theme.gutter; top: parent.top; topMargin: Theme.px(90) }
        text: (mpv.videoCodec ? mpv.videoCodec.split(" ")[0] + " · " : "") + (mpv.hwdec && mpv.hwdec !== "no" ? "HW " + mpv.hwdec : "SW decode")
        color: Theme.textFaint
        font.family: Theme.font
        font.pixelSize: Theme.px(11)
    }

    Keys.onPressed: (e) => {
        var accel = function() {
            player.repeatCount = e.isAutoRepeat ? player.repeatCount + 1 : 0
            var c = player.repeatCount
            return c < 4 ? 10 : c < 10 ? 20 : c < 20 ? 30 : 60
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
            player.showOsd()
            break
        case Qt.Key_Left: player.seekBy(-accel()); break
        case Qt.Key_Right: player.seekBy(accel()); break
        case Qt.Key_AudioRewind: player.seekBy(-30); break
        case Qt.Key_AudioForward: player.seekBy(30); break
        case Qt.Key_PageUp:
            if (mpv.chapters.length > 1) mpv.command(["add", "chapter", -1]); else player.seekBy(-60)
            player.showOsd(); break
        case Qt.Key_PageDown:
            if (mpv.chapters.length > 1) player.nextChapter(); else player.seekBy(60)
            player.showOsd(); break
        case Qt.Key_Up: case Qt.Key_Down: case Qt.Key_Menu: case Qt.Key_Info: case Qt.Key_F10:
            player.showOsd()
            osd.focusControls()
            break
        case Qt.Key_F1: case Qt.Key_S: player.openPanel("subs"); break
        case Qt.Key_F2: case Qt.Key_A: player.openPanel("audio"); break
        case Qt.Key_MediaNext: player.playNext(); break
        case Qt.Key_MediaPrevious: mpv.seek(0, true); player.showOsd(); break
        case Qt.Key_MediaStop: player.exit(); break
        case Qt.Key_Escape: case Qt.Key_Back: case Qt.Key_Backspace:
            // Position is saved, so leaving is safe; the details page offers Resume.
            player.exit()
            break
        default:
            return
        }
        e.accepted = true
    }
}
