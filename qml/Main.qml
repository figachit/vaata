import QtQuick
import QtQuick.Controls as QQC

Window {
    id: app
    // At another size, the first screen would lay out and decode again once shown.
    readonly property bool startsFull: startFullScreen && settings.fullscreen
    width: startsFull ? Screen.width : 1280
    height: startsFull ? Screen.height : 800
    color: Theme.bg
    title: appName
    visibility: !opened ? Window.Hidden : startsFull ? Window.FullScreen : Window.Windowed
    property bool opened: false
    // Nothing loading for two ticks, or 400 ms: Steam's loading screen covers it on the Deck.
    property int quietTicks: 0
    Timer {
        interval: 30; repeat: true; running: !app.opened
        onTriggered: {
            app.quietTicks = ArtKeeper.pending === 0 ? app.quietTicks + 1 : 0
            if (app.quietTicks >= 2) app.opened = true
        }
    }
    Timer { interval: 400; running: !app.opened; onTriggered: app.opened = true }

    property real volume: 100
    property bool muted: false
    property bool showRemaining: true
    // Shown at first when a CEC adapter is open: a TV remote may be in use.
    property bool builtinKeyboard: cec.connected
    Connections { target: cec; function onStatusChanged() { if (cec.connected) app.builtinKeyboard = true } }

    Binding { target: Theme; property: "accentName"; value: settings.accentColor }
    Binding { target: Theme; property: "reduceMotion"; value: settings.reduceMotion }
    Binding { target: Theme; property: "highContrast"; value: settings.highContrast }
    // Waits, so dragging the window doesn't refetch them.
    CoverGridLayout { id: coverSizer; span: app.width - Theme.gutter * 2 }
    Timer {
        id: coverSizeTimer
        interval: 1500; running: true
        onTriggered: library.setCoverWidth(Theme.coverDecodeWidth(coverSizer.coverWidth, Screen.devicePixelRatio))
    }
    Connections { target: coverSizer; function onCoverWidthChanged() { coverSizeTimer.restart() } }
    Binding { target: Theme; property: "scale"; value: Math.max(0.6, Math.min(app.width / 1280, app.height / 800)) }
    readonly property string distance: displayInfo.distance
    readonly property bool tvSafe: settings.tvSafeArea === "on" || (settings.tvSafeArea !== "off" && distance === "couch")
    readonly property bool volumeButton: settings.volumeButton === "on" || (settings.volumeButton !== "off" && distance !== "couch")
    Binding { target: Theme; property: "safeX"; value: app.tvSafe ? app.width * 0.05 : 0 }
    Binding { target: Theme; property: "safeY"; value: app.tvSafe ? app.height * 60 / 1080 : 0 }
    Binding { target: Theme; property: "density"; value: Theme.densityFor(app.distance === "close") }
    Binding { target: Theme; property: "textScale"; value: displayInfo.textScaleFor(app.distance, settings.textSize) }

    // An unidentified video has no page worth opening: it plays.
    function openCard(card) {
        if (card.playsDirectly === true) {
            const d = library.details("movie", card.id)
            if (d.playId > 0) {
                const at = library.playInfo(d.playId).position || 0
                startPlayer(d.playId, at > 30 ? at : 0)
                return
            }
        }
        stack.push(detailsComp, { type: card.type, itemId: card.id })
    }
    function openDetails(type, id) { stack.push(detailsComp, { type: type, itemId: id }) }
    function openSearch(text) { stack.push(searchComp, { initialText: text || "" }) }
    function openSettings(rowId) { stack.push(settingsComp, rowId ? { startRow: rowId } : {}) }
    function openFolderPicker(props) { stack.push(folderComp, props || {}) }
    function openBackupFolder() {
        stack.push(folderComp, { title: qsTr("Back up"), hint: qsTr("Choose where to save the backup"), useText: qsTr("Save here"),
                                 chosen: function(p) { backup.create(p) } })
    }
    function openBackupFile() {
        stack.push(folderComp, { title: qsTr("Restore a backup"), hint: qsTr("Choose the folder your backup is in"), useText: "",
                                 files: function(p) { return backup.filesIn(p) }, chosen: function(p) { backup.open(p) } })
    }
    // Here, not in Settings: a backup goes on when that page is closed.
    Connections {
        target: backup
        function onCreated(path, error) { app.toast(error || qsTr("Backup saved: %1").arg(path.split("/").pop())) }
        function onOpened(info) {
            if (info.error) { app.toast(info.error); return }
            const made = new Date(info.madeAt * 1000).toLocaleString(Qt.locale(), "d MMM yyyy, hh:mm")
            app.confirm(qsTr("Restore this backup?"),
                        (info.titles === 1 ? qsTr("From %1, with 1 title.").arg(made) : qsTr("From %1, with %2 titles.").arg(made).arg(info.titles)) + "\n"
                        + qsTr("It replaces your library, watch history and settings. Your keys, account and videos stay as they are. %1 closes; open it again to finish.").arg(appName), [
                { text: qsTr("Restore and close"), action: function() { backup.restore() } },
                { text: qsTr("Cancel"), action: null } ])
        }
        function onStaged(error) {
            if (error) app.toast(error)
            else Qt.quit()
        }
    }
    function openSetup() { setupWizard.open() }
    // Never over a film, setup or another question.
    property bool closeWanted: false
    readonly property bool mayAskToClose: closeWanted && playbackOwner === null && !setupWizard.shown && !dialog.shown
    onMayAskToCloseChanged: if (mayAskToClose) Qt.callLater(askToClose)
    function askToClose() {
        if (!mayAskToClose) return
        closeWanted = false
        dialog.open(qsTr("Update installed"), qsTr("Close %1 and open it again to use the new version.").arg(appName), [
            { text: qsTr("Close %1").arg(appName), action: function() { Qt.quit() } },
            { text: qsTr("Later"), action: null } ])
    }
    Connections {
        target: updates
        function onFinished(result) {
            if (result === "installed") { app.closeWanted = true; return }
            if (setupWizard.shown) return   // it says so itself
            if (result === "nothing")
                app.toast(updates.state === "available" ? qsTr("The new version isn't ready yet. Try again later.") : qsTr("Updates allowed"))
            else if (result === "failed")
                app.toast(qsTr("Couldn't update. Try again later."))
            else if (gamingMode && settings.updatesAllowed === "")
                dialog.open(qsTr("Allow updates first"),
                            qsTr("Gaming Mode can't show the question your system has to ask. Open %1 in Desktop Mode, go to Settings, About, and press Updates there.").arg(appName),
                            [{ text: qsTr("OK"), action: null }])
            else
                dialog.open(qsTr("Update in Discover"), qsTr("%1 may not install this version itself. Open Discover in Desktop Mode to update.").arg(appName),
                            [{ text: qsTr("OK"), action: null }])
        }
    }
    readonly property bool systemAsks: updates.state === "asking" && settings.updatesAllowed === ""
    onSystemAsksChanged: makeRoom(systemAsks)
    function openIdentify(type, id, title, year) {
        stack.push(identifyComp, { type: type === "version" ? "movie" : type, onlyVersion: type === "version", itemId: id, initialQuery: title + (year > 0 ? " " + year : "") })
    }
    function back() { if (stack.depth > 1) stack.pop() }
    function backPast(type, id) {
        if (stack.depth <= 1) return
        // In one pop, so one sound.
        const under = stack.get(stack.depth - 2)
        if (under && under.itemId === id && under.type === type && stack.depth > 2) stack.pop(stack.get(stack.depth - 3)) // qmllint disable missing-property
        else stack.pop()
    }
    function toast(msg, ms) { toastItem.show(msg, ms) }

    Connections {
        target: library
        function onTitlesReturned(titles, drive) {
            let what = titles === 1 ? qsTr("1 title") : qsTr("%1 titles").arg(titles)
            sounds.notify("connect")
            app.toast(drive !== "" ? qsTr("%1 is back. %2 available again, with your progress.").arg(drive).arg(what)
                                   : (titles === 1 ? qsTr("1 title is available again.") : qsTr("%1 titles are available again.").arg(titles)), 6000)
        }
        function onTitlesGone(titles, drive) {
            let what = titles === 1 ? qsTr("1 title") : qsTr("%1 titles").arg(titles)
            sounds.notify("disconnect")
            app.toast(qsTr("%1 was unplugged. %2 hidden until it's back.").arg(drive || qsTr("A drive")).arg(what), 6000)
        }
        function onLibraryError(message) {
            dialog.open(qsTr("Couldn't save your library"), message, [{ text: qsTr("Close"), action: null }], null,
                        { art: "save", error: true })
        }
    }

    function playItem(itemId, card) {
        const info = library.playInfo(itemId)
        if (!info.path) return
        if (info.position > 30) {
            dialog.open(info.title, info.subtitle || "", [
                { text: qsTr("Resume %1").arg(Theme.formatTime(info.position)),
                  action: function() { startPlayer(itemId, info.position) } },
                { text: qsTr("Start over"), action: function() { startPlayer(itemId, 0) } },
            ])
        } else {
            startPlayer(itemId, 0)
        }
    }
    function startPlayer(itemId, position) {
        const f = library.fileState(itemId)
        if (f.state === "drive") {
            dialog.open(qsTr("%1 isn't plugged in").arg(f.drive),
                        qsTr("This title is on %1. Plug it in, then try again.").arg(f.drive), [
                { text: qsTr("Try again"), action: function() { app.startPlayer(itemId, position) } },
                { text: qsTr("Close"), action: null } ], null, { art: "drive", error: true })
            return
        }
        if (f.state === "missing") {
            dialog.open(qsTr("Can't find this video"),
                        qsTr("It may have been moved or renamed. Update your library to look for it again.") + "\n" + f.path, [
                { text: qsTr("Update library"), action: function() { library.rescan(); app.toast(qsTr("Updating your library…")) } },
                { text: qsTr("Close"), action: null } ], null, { art: "file", error: true })
            return
        }
        let p = library.playInfo(itemId)
        lastPlayed = p.kind === "episode" ? { show: p.showId } : { movie: p.movieId || itemId }
        stack.push(playerComp, { itemId: itemId, startPosition: position })
    }
    property var lastPlayed: null
    function openTrailer(key, title, logo) { stack.push(trailerComp, { trailerKey: key, title: title, logo: logo || "" }) }
    function openHidden() { stack.push(hiddenComp) }
    function openRemoved() { stack.push(removedComp) }
    function openGallery() { stack.push(galleryComp) }
    function openArtwork(type, id, title) { stack.push(artworkComp, { type: type, itemId: id, title: title }) }

    TitleActions { id: actions }
    function confirm(title, message, choices, onCancel, opts) { dialog.open(title, message, choices, onCancel, opts) }
    function confirmDone(title) { if (dialog.shown && dialog.title === title) dialog.close() }
    function openFileInfoLoading(title) { fileInfoDialog.openLoading(title) }
    function openFileInfo(title, info) { if (fileInfoDialog.loading) fileInfoDialog.open(title, info) }
    function focusPage() { if (stack.currentItem) stack.currentItem.forceActiveFocus() }
    function leaveTitlePage() {
        const cur = stack.currentItem
        if (cur && cur.itemId !== undefined && stack.depth > 1) back() // qmllint disable missing-property
    }
    function titleMenu(card, fromDetails, fromFeatured) { actions.titleMenu(card, fromDetails, fromFeatured) }
    function seasonMenu(showId, showTitle, season) { actions.seasonMenu(showId, showTitle, season) }
    function episodeMenu(ep) { actions.episodeMenu(ep) }
    function versionMenu(version) { actions.versionMenu(version) }

    function confirmQuit() {
        if (!settings.confirmQuit) { Qt.quit(); return }
        dialog.open(qsTr("Quit %1?").arg(appName), "", [
            { text: qsTr("Quit"), action: function() { Qt.quit() } },
            { text: qsTr("Cancel"), action: null },
        ])
    }

    // After two presses within 4 s that nothing took.
    property bool hintsShown: false
    // Only the owner takes its hints back.
    property var mouseHints: []
    property var mouseHintsOwner: null
    // containsMouse can stay true after a tap: Steam turns taps into clicks that jump the pointer.
    property point pointerPos: Qt.point(-1, -1)
    readonly property bool pointerShown: cursorTimer.running
    function hoverAt(item) {
        if (!pointerShown || !item) return false
        let p = item.mapFromItem(null, pointerPos.x, pointerPos.y)
        return p.x >= 0 && p.y >= 0 && p.x < item.width && p.y < item.height
    }
    property real lastMissAt: 0
    // A page that closes clears the state only while it still owns it.
    property Item playbackOwner: null
    property real holdKeyAt: 0
    Connections {
        target: keyInjector
        function onKeyPressed(key) {
            app.soundFor(key)
            app.checkHintsFor(key)
        }
    }
    function checkHintsFor(key) {
        if (!app.hintsShown) return
        switch (key) {
        case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Escape: case Qt.Key_Back:
        case Qt.Key_F1: case Qt.Key_F2: case Qt.Key_F3: case Qt.Key_F10: case Qt.Key_Menu:
        case Qt.Key_PageUp: case Qt.Key_PageDown:
            break
        default:
            return
        }
        let at = Date.now()
        // Delivery happens right after this.
        Qt.callLater(function() {
            if (app.lastMissAt < at && app.hintsShown) { hintsTimer.interval = 1500; hintsTimer.restart() }
        })
    }
    function soundFor(key) {
        sounds.input()
        let at = Date.now()
        Qt.callLater(function() {
            const missed = app.lastMissAt >= at
            switch (key) {
            case Qt.Key_Left: case Qt.Key_Right: case Qt.Key_Up: case Qt.Key_Down:
                sounds.play(missed ? "edge" : "move"); break
            case Qt.Key_Return: case Qt.Key_Enter:
                // On a tile A can still become a hold: HoldAction sounds it on release.
                if (app.holdKeyAt >= at) break
                sounds.play(missed ? "edge" : "activate"); break
            case Qt.Key_F1: case Qt.Key_F2: case Qt.Key_F3: case Qt.Key_F10: case Qt.Key_Menu:
                sounds.play(missed ? "edge" : "activate"); break
            case Qt.Key_Escape: case Qt.Key_Back:
                break   // going back is felt enough without a sound
            case Qt.Key_PageUp: case Qt.Key_PageDown:
                sounds.play(missed ? "edge" : "switch"); break
            case Qt.Key_Shift: case Qt.Key_Control: case Qt.Key_Alt: case Qt.Key_Meta: case Qt.Key_Tab:
            case Qt.Key_VolumeUp: case Qt.Key_VolumeDown: case Qt.Key_VolumeMute:
                break
            default:
                if (!missed && !(key === Qt.Key_Space && app.holdKeyAt >= at)) sounds.play("type")
            }
        })
    }
    property list<real> missedKeys: []
    function keyMissed(e) {
        if (e.isAutoRepeat) return
        switch (e.key) {
        case Qt.Key_Shift: case Qt.Key_Control: case Qt.Key_Alt: case Qt.Key_Meta: case Qt.Key_AltGr:
        case Qt.Key_CapsLock: case Qt.Key_NumLock: case Qt.Key_Super_L: case Qt.Key_Super_R:
        case Qt.Key_VolumeUp: case Qt.Key_VolumeDown: case Qt.Key_VolumeMute:
            return
        }
        const now = Date.now()
        lastMissAt = now
        missedKeys = missedKeys.filter(function(t) { return now - t < 4000 }).concat([now])
        if (hintsShown || missedKeys.length >= 2) {
            hintsShown = true
            hintsTimer.interval = 8000
            hintsTimer.restart()
            missedKeys = []
        }
    }
    Timer { id: hintsTimer; interval: 8000; onTriggered: { app.hintsShown = false; interval = 8000 } }

    FocusScope {
        anchors.fill: parent
        focus: true
        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_Space) { keyInjector.spaceAsEnter(true, e.isAutoRepeat); e.accepted = true; return }
            app.keyMissed(e)
            e.accepted = false
        }
        Keys.onReleased: (e) => { if (e.key === Qt.Key_Space) { keyInjector.spaceAsEnter(false, e.isAutoRepeat); e.accepted = true } }

    QQC.StackView {
        id: stack
        anchors.fill: parent
        initialItem: homeComp
        focus: true
        // Set once the first page is in, so pushing it at startup is no sound.
        property int lastDepth: 0
        Component.onCompleted: lastDepth = depth
        onDepthChanged: { if (lastDepth > 0) sounds.play(depth > lastDepth ? "page-open" : "page-close"); lastDepth = depth }
        onCurrentItemChanged: if (currentItem) currentItem.forceActiveFocus()

        // Drawn as a layer: part by part, its backdrop would brighten the page below.
        pushEnter: Transition {
            SequentialAnimation {
                PropertyAction { property: "layer.enabled"; value: true }
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.dur.enter }
                PropertyAction { property: "layer.enabled"; value: false }
            }
        }
        pushExit: Transition { PauseAnimation { duration: Theme.dur.enter } }
        popEnter: Transition { PropertyAction { property: "opacity"; value: 1 } }
        popExit: Transition {
            SequentialAnimation {
                PropertyAction { property: "layer.enabled"; value: true }
                NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Theme.dur.enter }
                PropertyAction { property: "layer.enabled"; value: false }
            }
        }
    }

    Item { id: artHolder; width: 0; height: 0; Component.onCompleted: ArtKeeper.holder = artHolder }
    Component { id: homeComp; Home {} }
    Component { id: detailsComp; Details {} }
    Component { id: searchComp; Search {} }
    Component { id: settingsComp; Settings {} }
    Component { id: folderComp; FolderPicker {} }
    Component { id: identifyComp; Identify {} }
    Component { id: playerComp; Player {} }
    Component { id: trailerComp; TrailerPlayer {} }
    Component { id: hiddenComp; HiddenTitles {} }
    Component { id: removedComp; RemovedTitles {} }
    Component { id: artworkComp; ArtworkPicker {} }
    Component { id: galleryComp; Gallery {} }

    ConfirmDialog { id: dialog }
    SetupWizard { id: setupWizard }
    FileInfoDialog { id: fileInfoDialog }
    Toast { id: toastItem }
    }

    // A HoverHandler for the cursor would take the hover from every item under it (KeyInjector hides it).
    Connections {
        target: keyInjector
        function onPointerMoved(pos) { cursorTimer.restart(); app.pointerPos = pos }
        function onPointerPressed(pos) { sounds.input(); app.pointerPos = pos }
    }
    // Not over a playing video or another app.
    ScreenSaver {}
    Timer {
        id: idleTimer
        interval: Math.max(1, settings.screenSaver) * 60000
        running: settings.screenSaver > 0 && app.opened && Application.state === Qt.ApplicationActive && !inhibitor.active && !keyInjector.asleep
        onTriggered: keyInjector.asleep = true
    }
    Connections {
        target: keyInjector
        function onKeyPressed() { if (idleTimer.running) idleTimer.restart() }
        function onPointerMoved() { if (idleTimer.running) idleTimer.restart() }
        function onPointerPressed() { if (idleTimer.running) idleTimer.restart() }
    }
    Connections { target: Application; function onStateChanged() { if (Application.state !== Qt.ApplicationActive) keyInjector.asleep = false } }
    Timer { id: cursorTimer; interval: 2500; onRunningChanged: keyInjector.hideCursor(!running) }
    Component.onCompleted: {
        keyInjector.hideCursor(true)
        if (startGallery) Qt.callLater(openGallery)
        else if (settings.shouldRunSetup()) Qt.callLater(openSetup)
    }

    // KDE keeps a fullscreen window above Steam's keyboard and the system's questions, so go maximised while one is open.
    property bool fullScreenBefore: false
    function makeRoom(shown) {
        if (gamingMode) return
        if (shown && app.visibility === Window.FullScreen) {
            fullScreenBefore = true
            app.visibility = Window.Maximized
        } else if (!shown && fullScreenBefore) {
            fullScreenBefore = false
            app.visibility = Window.FullScreen
        }
    }

    // Gaming Mode is always fullscreen.
    function toggleFullScreen() {
        const on = app.visibility !== Window.FullScreen
        if (!gamingMode) settings.fullscreen = on
        app.visibility = on ? Window.FullScreen : Window.Windowed
    }
    Shortcut { sequences: ["F11"]; onActivated: app.toggleFullScreen() }
}
