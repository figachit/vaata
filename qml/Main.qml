import QtQuick
import QtQuick.Controls as QQC

Window {
    id: app
    // Fullscreen starts at the screen's size: laid out at another size while hidden, the first screen would lay out (and
    // decode its pictures) again once shown.
    readonly property bool startsFull: startFullScreen && settings.fullscreen
    width: startsFull ? Screen.width : 1280
    height: startsFull ? Screen.height : 800
    color: Theme.bg
    title: appName
    // Hidden until the first screen's pictures are decoded (see `opened`), so it opens complete, not on placeholders.
    visibility: !opened ? Window.Hidden : startsFull ? Window.FullScreen : Window.Windowed
    property bool opened: false
    // Opens once no picture on screen has been loading for two ticks in a row, or after 400 ms whatever is left: the
    // pictures are on disk, so this is the time to decode them, a moment Steam's own loading screen covers on the Deck.
    property int quietTicks: 0
    Timer {
        interval: 30; repeat: true; running: !app.opened
        onTriggered: {
            app.quietTicks = ArtKeeper.pending === 0 ? app.quietTicks + 1 : 0
            if (app.quietTicks >= 2) app.opened = true
        }
    }
    Timer { interval: 400; running: !app.opened; onTriggered: app.opened = true }

    // Player volume, kept between videos for this session.
    property real volume: 100
    property bool muted: false
    property bool showRemaining: true   // player shows remaining (or total) time
    // The built-in keyboard is hidden unless a TV remote may be in use (a CEC adapter is open); the button in a text field turns it on or off, until the app closes.
    property bool builtinKeyboard: cec.connected
    Connections { target: cec; function onStatusChanged() { if (cec.connected) app.builtinKeyboard = true } }

    Binding { target: Theme; property: "accentName"; value: settings.accentColor }
    Binding { target: Theme; property: "reduceMotion"; value: settings.reduceMotion }
    Binding { target: Theme; property: "highContrast"; value: settings.highContrast }
    // Posters are fetched wide enough for the covers (Covers per row, screen size). The wait keeps a window being dragged from refetching them.
    CoverGridLayout { id: coverSizer; span: app.width - Theme.gutter * 2 }
    Timer {
        id: coverSizeTimer
        interval: 1500; running: true
        onTriggered: library.setCoverWidth(Theme.coverDecodeWidth(coverSizer.coverWidth, Screen.devicePixelRatio))
    }
    Connections { target: coverSizer; function onCoverWidthChanged() { coverSizeTimer.restart() } }
    Binding { target: Theme; property: "scale"; value: Math.max(0.6, Math.min(app.width / 1280, app.height / 800)) }
    // How far you sit: close (a handheld's own screen, in your hands), desk (a monitor at arm's length) or couch (a TV across
    // the room, which may crop the edges). The Viewing distance setting, or else what displayInfo reads from the screens.
    readonly property string distance: displayInfo.distance
    readonly property bool tvSafe: settings.tvSafeArea === "on" || (settings.tvSafeArea !== "off" && distance === "couch")
    // On the couch the TV's remote sets the volume, so the player's button goes (Auto).
    readonly property bool volumeButton: settings.volumeButton === "on" || (settings.volumeButton !== "off" && distance !== "couch")
    Binding { target: Theme; property: "safeX"; value: app.tvSafe ? app.width * 0.05 : 0 }
    Binding { target: Theme; property: "safeY"; value: app.tvSafe ? app.height * 60 / 1080 : 0 }
    // The text scale: the distance's base (a little bigger from the couch) plus the Interface size's step. See DisplayInfo.
    Binding { target: Theme; property: "density"; value: Theme.densityFor(app.distance === "close", Theme.scale) }
    Binding { target: Theme; property: "textScale"; value: displayInfo.textScaleFor(app.distance, settings.textSize) }

    // The title page; an episode opens its show's, on that episode. A file nothing identified (a phone video in Other) has no
    // page worth opening: it plays, from where it stopped (its menu, hold A, has Identify and File info).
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
    // rowId: a Settings row to open on, such as "tmdbKey".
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
    function openIdentify(type, id, title, year) {
        // ("version": one file of a movie)
        stack.push(identifyComp, { type: type === "version" ? "movie" : type, onlyVersion: type === "version", itemId: id, initialQuery: title + (year > 0 ? " " + year : "") })
    }
    function back() { if (stack.depth > 1) stack.pop() }
    // Back out of this page and the title's own page under it (the title changed kind, so its page no longer exists).
    function backPast(type, id) {
        if (stack.depth <= 1) return
        // Both pages go in one pop, so one page-close sound. Any page can be under, so this is a dynamic lookup.
        const under = stack.get(stack.depth - 2)
        if (under && under.itemId === id && under.type === type && stack.depth > 2) stack.pop(stack.get(stack.depth - 3)) // qmllint disable missing-property
        else stack.pop()
    }
    function toast(msg, ms) { toastItem.show(msg, ms) }

    // Titles back after their drive was away: watch state was kept all along, so say so.
    Connections {
        target: library
        function onTitlesReturned(titles, drive) {
            let what = titles === 1 ? qsTr("1 title") : qsTr("%1 titles").arg(titles)
            sounds.notify("connect")
            app.toast(drive !== "" ? qsTr("%1 is back. %2 available again, with your progress.").arg(drive).arg(what)
                                   : (titles === 1 ? qsTr("1 title is available again.") : qsTr("%1 titles are available again.").arg(titles)), 6000)
        }
        // ...and when it goes, so the titles don't seem lost.
        function onTitlesGone(titles, drive) {
            let what = titles === 1 ? qsTr("1 title") : qsTr("%1 titles").arg(titles)
            sounds.notify("disconnect")
            app.toast(qsTr("%1 was unplugged. %2 hidden until it's back.").arg(drive || qsTr("A drive")).arg(what), 6000)
        }
        // A failed library save is a dialog, not a status line: changes may be lost.
        function onLibraryError(message) {
            dialog.open(qsTr("Couldn't save your library"), message, [{ text: qsTr("Close"), action: null }], null,
                        { art: "save", error: true })
        }
    }

    // Ask resume / start over when there is a saved position.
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
    // Before the player opens: is the file still there? A drive that is not connected, or a moved file, gets its own message instead of a player that fails.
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
        // Home focuses this title when it shows again (see Home.refresh).
        let p = library.playInfo(itemId)
        lastPlayed = p.kind === "episode" ? { show: p.showId } : { movie: p.movieId || itemId }
        stack.push(playerComp, { itemId: itemId, startPosition: position })
    }
    // What was played last: {movie: id} or {show: id}, until Home uses it.
    property var lastPlayed: null
    function openTrailer(key, title, logo) { stack.push(trailerComp, { youtubeKey: key, title: title, logo: logo || "" }) }
    function openHidden() { stack.push(hiddenComp) }
    function openRemoved() { stack.push(removedComp) }
    function openGallery() { stack.push(galleryComp) }
    function openArtwork(type, id, title) { stack.push(artworkComp, { type: type, itemId: id, title: title }) }

    // Title, episode and file menus: TitleActions.
    TitleActions { id: actions }
    // Confirmation, file info and the page stack, for the files that need them. Reached through `app`.
    function confirm(title, message, choices, onCancel, opts) { dialog.open(title, message, choices, onCancel, opts) }
    function openFileInfoLoading(title) { fileInfoDialog.openLoading(title) }
    // Fills the dialog that is waiting for the probe; one the user already closed stays closed.
    function openFileInfo(title, info) { if (fileInfoDialog.loading) fileInfoDialog.open(title, info) }
    // Back when the page on top is a title's own page and the title was just removed. Focus goes to the page on top when a dialog's target is gone.
    function focusPage() { if (stack.currentItem) stack.currentItem.forceActiveFocus() }
    function leaveTitlePage() {
        const cur = stack.currentItem
        // Any page can be on top, so this is a dynamic lookup.
        if (cur && cur.itemId !== undefined && stack.depth > 1) back() // qmllint disable missing-property
    }
    function titleMenu(card, fromDetails, fromFeatured) { actions.titleMenu(card, fromDetails, fromFeatured) }
    function seasonMenu(showId, showTitle, season) { actions.seasonMenu(showId, showTitle, season) }
    function episodeMenu(ep) { actions.episodeMenu(ep) }
    function versionMenu(version) { actions.versionMenu(version) }

    function confirmQuit() {
        if (!settings.confirmQuit) { Qt.quit(); return }   // Settings, Ask before quitting
        dialog.open(qsTr("Quit %1?").arg(appName), "", [
            { text: qsTr("Quit"), action: function() { Qt.quit() } },
            { text: qsTr("Cancel"), action: null },
        ])
    }

    // Button hints stay hidden until keys keep doing nothing (two presses within 4 s that no page handled), then fade in for a while.
    property bool hintsShown: false
    // What the pointer's item does with the mouse, for the hint bar: [{btn: "click", text}, ...]. HoldMouseArea sets it
    // while hovered and takes it back only if it is still the owner.
    property var mouseHints: []
    property var mouseHintsOwner: null
    // The pointer's real position and whether the cursor shows. Hover goes through hoverAt(): a MouseArea's containsMouse can stay true after a tap (Steam turns taps into clicks that jump the pointer), so a tapped card would keep its outline.
    property point pointerPos: Qt.point(-1, -1)
    readonly property bool pointerShown: cursorTimer.running
    function hoverAt(item) {
        if (!pointerShown || !item) return false
        let p = item.mapFromItem(null, pointerPos.x, pointerPos.y)
        return p.x >= 0 && p.y >= 0 && p.x < item.width && p.y < item.height
    }
    // Once a button acts, the hints go soon after (not at once). Only for action buttons: d-pad moves are often still looking.
    property real lastMissAt: 0
    // The playback page that set the app's playing state (see PlaybackOverlay). A page closing only clears that state while it still owns it.
    property Item playbackOwner: null
    property real holdKeyAt: 0   // when a HoldAction took A's press (see onKeyPressed)
    // Interface sounds for key presses: what the press did decides the cue. Toggles and notices add their own; the most telling one plays (UiSounds).
    Connections {
        target: keyInjector
        function onKeyPressed(key) {
            app.soundFor(key)
            app.checkHintsFor(key)
        }
    }
    // Hints shown and a press no page took: hide them sooner.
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
        // Delivery happens right after this; a press no page took is a miss.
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
                // On a tile A can still become a hold; HoldAction clicks on release instead.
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
            default:   // letters, digits, space, backspace: typing into a field
                // (a Space that went on as Enter to a tile is silent here: HoldAction sounds it)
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

    // Keyboard-driven actions live in this scope. A key no page accepted bubbles up to it. Space goes on as Enter from
    // here (dialogs and the player's panels do the same for theirs).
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
        // A page opening or closing has its own sound, instead of the press or B that did it.
        // Starts at 0 and is set once the first page is in, so pushing it at startup is no sound.
        property int lastDepth: 0
        Component.onCompleted: lastDepth = depth
        onDepthChanged: { if (lastDepth > 0) sounds.play(depth > lastDepth ? "page-open" : "page-close"); lastDepth = depth }
        onCurrentItemChanged: if (currentItem) currentItem.forceActiveFocus()

        // The page underneath stays opaque while the new one fades in over it, so the app background never shows through. The fading page is drawn as a layer: faded part by part, its backdrop would brighten the page below before its shading covered it again.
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

    // Where the pictures already shown are held decoded (ArtKeeper).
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

    // Mouse: the cursor hides after a moment of inactivity. Right-click or the mouse's Back button acts as Back (KeyInjector).
    // The cursor is hidden by KeyInjector as an application override: an item over the whole window (a HoverHandler for
    // the cursor shape) would take the hover from every item under it.
    Connections {
        target: keyInjector
        function onPointerMoved(pos) { cursorTimer.restart(); app.pointerPos = pos }
        // Mouse press or touch: hide the button glyphs (KeyInjector marks the mouse in use).
        function onPointerPressed(pos) { sounds.input(); app.pointerPos = pos }
    }
    // The screensaver, after the time set in Settings without input. Not over a playing video (that holds the inhibitor)
    // or while another app or the Steam menu is in front. It doesn't keep the system from dimming or sleeping.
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
        // A fresh install starts with the setup; one that has folders or a key is marked done instead (AppSettings).
        if (startGallery) Qt.callLater(openGallery)   // vaata --gallery
        else if (settings.shouldRunSetup()) Qt.callLater(openSetup)
    }

    // Desktop Mode: KDE keeps an active fullscreen window above everything, including Steam's on-screen keyboard, which would then open hidden behind us. While it is open, drop to a maximised window.
    property bool fullScreenBeforeSteamKeyboard: false
    function steamKeyboardShown(shown) {
        if (gamingMode) return
        if (shown && app.visibility === Window.FullScreen) {
            fullScreenBeforeSteamKeyboard = true
            app.visibility = Window.Maximized
        } else if (!shown && fullScreenBeforeSteamKeyboard) {
            fullScreenBeforeSteamKeyboard = false
            app.visibility = Window.FullScreen
        }
    }

    // Remembered for the next start, except in Gaming Mode, where the window is always fullscreen.
    function toggleFullScreen() {
        const on = app.visibility !== Window.FullScreen
        if (!gamingMode) settings.fullscreen = on
        app.visibility = on ? Window.FullScreen : Window.Windowed
    }
    Shortcut { sequences: ["F11"]; onActivated: app.toggleFullScreen() }
}
