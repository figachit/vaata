import QtQuick
import QtQuick.Window
import QtQuick.Controls as QQC

Window {
    id: app
    width: 1280
    height: 800
    visible: true
    color: Theme.bg
    title: "Kinazala"
    visibility: startFullScreen ? Window.FullScreen : Window.Windowed

    // Player volume, kept between videos for this session.
    property real volume: 100
    property bool muted: false
    property bool showRemaining: true   // player shows remaining (or total) time

    Binding { target: Theme; property: "accentName"; value: settings.accentColor }
    Binding { target: Theme; property: "reduceMotion"; value: settings.reduceMotion }
    Binding { target: Theme; property: "scale"; value: Math.max(0.6, Math.min(app.width / 1280, app.height / 800)) }
    // The Deck's own panel is 1280×800 and shows every pixel; anything else
    // is taken to be a TV (or monitor) that may crop the edges.
    readonly property bool onDeckScreen: Screen.width === 1280 && Screen.height === 800
    readonly property bool tvSafe: settings.tvSafeArea === "on" || (settings.tvSafeArea !== "off" && !onDeckScreen)
    // On a TV its remote sets the volume, so the player's button goes (Auto).
    readonly property bool volumeButton: settings.volumeButton === "on" || (settings.volumeButton !== "off" && onDeckScreen)
    Binding { target: Theme; property: "safeX"; value: app.tvSafe ? app.width * 80 / 1920 : 0 }
    Binding { target: Theme; property: "safeY"; value: app.tvSafe ? app.height * 60 / 1080 : 0 }
    // Text size: Auto is Larger on a TV and Default on the Deck.
    readonly property string textSize: settings.textSize === "auto" || !settings.textSize
                                       ? (onDeckScreen ? "default" : "larger") : settings.textSize
    Binding { target: Theme; property: "textScale"; value: app.textSize === "larger" ? 1.3 : app.textSize === "large" ? 1.15 : 1.0 }

    function openCard(card) {
        if (card.type === "episode")
            playItem(card.id, card)
        else
            stack.push(detailsComp, { type: card.type, itemId: card.id })
    }
    function openDetails(type, id) { stack.push(detailsComp, { type: type, itemId: id }) }
    function openSearch(text) { stack.push(searchComp, { initialText: text || "" }) }
    function openSettings() { stack.push(settingsComp) }
    function openFolderPicker() { stack.push(folderComp) }
    function openIdentify(type, id, title, year) {
        stack.push(identifyComp, { type: type, itemId: id, initialQuery: title + (year > 0 ? " " + year : "") })
    }
    function back() { if (stack.depth > 1) stack.pop() }
    // Back out of this page and the title's own page under it, if any (the
    // title changed kind, so its page no longer exists).
    function backPast(type, id) {
        back()
        var cur = stack.currentItem
        // Any page can be on top, so this is a dynamic lookup.
        if (cur && cur.itemId === id && cur.type === type && stack.depth > 1) back() // qmllint disable missing-property
    }
    function toast(msg, ms) { toastItem.show(msg, ms) }

    // Titles back after their drive was away (an SD card plugged in again):
    // their watch state was kept all along, so say so.
    Connections {
        target: library
        function onTitlesReturned(titles, drive) {
            var what = titles === 1 ? qsTr("1 title") : qsTr("%1 titles").arg(titles)
            sounds.notify("connect")
            app.toast(drive !== "" ? qsTr("%1 is back: %2, with your progress").arg(drive).arg(what)
                                   : qsTr("%1 back, with your progress").arg(what), 6000)
        }
        // ...and when it goes, so the titles don't seem lost.
        function onTitlesGone(titles, drive) {
            var what = titles === 1 ? qsTr("1 title hidden") : qsTr("%1 titles hidden").arg(titles)
            sounds.notify("disconnect")
            app.toast(qsTr("%1 was removed: %2 until it's back").arg(drive || qsTr("A drive")).arg(what), 6000)
        }
        // The library couldn't be saved: a dialog, not a status line, as
        // changes may be lost.
        function onLibraryError(message) {
            dialog.open(qsTr("Couldn't save the library"), message, [{ text: qsTr("OK"), action: null }], null,
                        { art: "save", error: true })
        }
    }

    // Ask resume / start over when there is a saved position.
    function playItem(itemId, card) {
        var info = library.playInfo(itemId)
        if (!info.path) return
        if (info.position > 30) {
            dialog.open(info.title, info.subtitle || "", [
                { text: qsTr("Resume from %1").arg(Theme.formatTime(info.position)),
                  action: function() { startPlayer(itemId, info.position) } },
                { text: qsTr("Start over"), action: function() { startPlayer(itemId, 0) } },
            ])
        } else {
            startPlayer(itemId, 0)
        }
    }
    // Before the player opens: is the file still there? A drive that isn't
    // connected, or a file that moved, gets its own message and a way on
    // (instead of a player that fails a moment later).
    function startPlayer(itemId, position) {
        var f = library.fileState(itemId)
        if (f.state === "drive") {
            dialog.open(qsTr("%1 isn't connected").arg(f.drive),
                        qsTr("This title is on that drive. Plug it in, then try again."), [
                { text: qsTr("Try again"), action: function() { app.startPlayer(itemId, position) } },
                { text: qsTr("Back"), action: null } ], null, { art: "drive", error: true })
            return
        }
        if (f.state === "missing") {
            dialog.open(qsTr("This file was moved or renamed"),
                        qsTr("A rescan finds it again if it's still in a library folder.") + "\n" + f.path, [
                { text: qsTr("Rescan library"), action: function() { library.rescan(); app.toast(qsTr("Rescanning the library…")) } },
                { text: qsTr("Back"), action: null } ], null, { art: "file", error: true })
            return
        }
        // Home focuses this title when it shows again (see Home.refresh).
        var p = library.playInfo(itemId)
        lastPlayed = p.kind === "episode" ? { show: p.showId } : { movie: itemId }
        stack.push(playerComp, { itemId: itemId, startPosition: position })
    }
    // What was played last: {movie: id} or {show: id}, until Home uses it.
    property var lastPlayed: null
    function openTrailer(key, title, logo) { stack.push(trailerComp, { youtubeKey: key, title: title, logo: logo || "" }) }
    function openHidden() { stack.push(hiddenComp) }
    function openRemoved() { stack.push(removedComp) }
    function openArtwork(type, id, title) { stack.push(artworkComp, { type: type, itemId: id, title: title }) }

    // Everything you can do with a title, from anywhere a poster is shown
    // (hold A, ☰ on a tile, a long mouse/touch press, or More… on its page).
    function titleMenu(card, fromDetails) {
        sounds.input()   // often after a long press: its menu still answers it
        if (!card || card.type === "more") return
        var type = card.type === "movie" ? "movie" : "show"
        var id = card.type === "episode" ? card.showId : card.id
        var d = library.details(type, id)
        if (d.id === undefined) return
        if (fromDetails) {
            // The title page's ⋯ button: only what the page has no button for
            // (play, watched, favorite and Identify are there already), and
            // the More… items directly, not one menu deeper.
            var rest = []
            if (d.matched)
                rest.push({ text: qsTr("Change artwork…"), action: function() { openArtwork(type, id, d.title) } })
            dialog.open(d.title, d.subtitle || "", rest.concat(moreItems(type, id, d)))
            return
        }
        var playId = card.type === "episode" ? card.id : d.playId
        var pos = playId > 0 ? (library.playInfo(playId).position || 0) : 0
        var label = card.type === "episode" ? card.code : (type === "show" ? d.playLabel : "")
        var list = []
        if (playId > 0) {
            if (pos > 30) {
                list.push({ text: label ? qsTr("Resume %1").arg(label) : qsTr("Resume from %1").arg(Theme.formatTime(pos)),
                            action: function() { startPlayer(playId, pos) } })
                list.push({ text: qsTr("Start over"), action: function() { startPlayer(playId, 0) } })
            } else {
                list.push({ text: label ? qsTr("Play %1").arg(label) : qsTr("Play"), action: function() { startPlayer(playId, 0) } })
            }
        }
        list.push({ text: qsTr("Open title page"), action: function() { openDetails(type, id) } })
        list.push({ text: d.watched ? qsTr("Mark unwatched") : qsTr("Mark watched"),
                    action: function() { library.setWatched(type, id, !d.watched) } })
        list.push({ text: d.favorite ? qsTr("Remove from favorites") : qsTr("Add to favorites"),
                    action: function() { library.toggleFavorite(type, id) } })
        if (d.matched)
            list.push({ text: qsTr("Change artwork…"), action: function() { openArtwork(type, id, d.title) } })
        else
            list.push({ text: qsTr("Identify…"), action: function() { openIdentify(type, id, d.title, d.year) } })
        list.push({ text: qsTr("More…"), action: function() { moreMenu(type, id, d) } })
        dialog.open(d.title, d.subtitle || "", list)
    }
    // One episode: play/resume, watched, favorite (its own, shown in the
    // show's Favorites tab). Hold A / ☰ on an episode, or a long press.
    function episodeMenu(ep) {
        sounds.input()   // often after a long press: its menu still answers it
        if (!ep || ep.id === undefined) return
        var pos = library.playInfo(ep.id).position || 0
        var list = []
        if (pos > 30) {
            list.push({ text: qsTr("Resume from %1").arg(Theme.formatTime(pos)), action: function() { startPlayer(ep.id, pos) } })
            list.push({ text: qsTr("Start over"), action: function() { startPlayer(ep.id, 0) } })
        } else {
            list.push({ text: qsTr("Play"), action: function() { startPlayer(ep.id, 0) } })
        }
        list.push({ text: ep.watched ? qsTr("Mark unwatched") : qsTr("Mark watched"),
                    action: function() { library.setWatched("episode", ep.id, !ep.watched) } })
        list.push({ text: qsTr("File info…"), action: function() { showFileInfo(ep.id) } })
        // (A film's part is no episode: the film itself is the favourite.)
        if (ep.type !== "part")
            list.push({ text: ep.episodeFavorite ? qsTr("Remove from favorites") : qsTr("Add to favorites"),
                        action: function() {
                            library.toggleEpisodeFavorite(ep.id)
                            toast(ep.episodeFavorite ? qsTr("Removed from favorites") : qsTr("Added to the show's favorites"))
                        } })
        dialog.open((ep.code || "") + (ep.episodeTitle ? " · " + ep.episodeTitle : ""), ep.title || "", list)
    }

    // File info: the probe reads the file in the background; the dialog
    // opens when it answers (only for the file asked for last).
    property int fileInfoId: 0
    function showFileInfo(itemId) {
        fileInfoId = itemId
        library.requestFileInfo(itemId)
    }
    Connections {
        target: library
        function onFileInfoReady(itemId, info) {
            if (itemId !== app.fileInfoId) return
            app.fileInfoId = 0
            var p = library.playInfo(itemId)
            var title = p.kind === "episode" ? (p.code + " · " + p.episodeTitle) : (p.title || "")
            fileInfoDialog.open(title, info)
        }
    }

    // Less frequent actions, behind More… in the title menu (and listed
    // directly in the title page's ⋯ menu).
    function moreMenu(type, id, d) { dialog.open(d.title, d.subtitle || "", moreItems(type, id, d)) }
    function moreItems(type, id, d) {
        var list = []
        if (d.matched)
            list.push({ text: qsTr("Identify…"), action: function() { openIdentify(type, id, d.title, d.year) } })
        // A show's file: the episode Play would start.
        var fileId = type === "movie" ? id : (d.playId || 0)
        if (fileId > 0)
            list.push({ text: qsTr("File info…"), action: function() { showFileInfo(fileId) } })
        list.push({ text: qsTr("Move to category…"), action: function() { categoryMenu(type, id, d.title, d.category || "") } })
        list.push({ text: d.hidden ? qsTr("Unhide") : qsTr("Hide"), action: function() {
            library.setHidden(type, id, !d.hidden)
            toast(d.hidden ? qsTr("“%1” is visible again").arg(d.title)
                           : qsTr("“%1” hidden. Settings → Hidden titles brings it back.").arg(d.title))
        } })
        list.push({ text: qsTr("Remove from library…"), danger: true, action: function() { removeMenu(type, id, d.title) } })
        return list
    }
    // Remove a title for good: out of the library (files kept, never re-added),
    // or with its files deleted from disk after a second confirmation.
    function removeMenu(type, id, title) {
        var info = library.removalInfo(type, id)
        var where = info.paths.join("\n")
        var leave = function() {
            // Don't stay on the page of a title that no longer exists.
            var cur = stack.currentItem
            // Any page can be on top, so this is a dynamic lookup.
            if (cur && cur.itemId !== undefined && stack.depth > 1) back() // qmllint disable missing-property
        }
        dialog.open(qsTr("Remove “%1”?").arg(title),
                    qsTr("It disappears from Kinazala and isn't added back when the library is scanned. The files stay on disk; Settings → Removed titles brings it back."), [
            { text: qsTr("Remove from library"), action: function() {
                library.removeTitle(type, id, false)
                sounds.play("remove")
                toast(qsTr("“%1” removed from the library").arg(title))
                leave()
            } },
            { text: qsTr("Delete files from disk…"), action: function() {
                dialog.open(qsTr("Delete “%1” from disk?").arg(title),
                            (info.files === 1 ? qsTr("1 file, %1, will be deleted permanently:").arg(Theme.formatSize(info.bytes))
                                               : qsTr("%1 files, %2, will be deleted permanently:").arg(info.files).arg(Theme.formatSize(info.bytes)))
                            + "\n" + where + "\n" + qsTr("This can't be undone."), [
                    { text: qsTr("Cancel"), action: null },
                    { text: qsTr("Delete permanently"), danger: true, action: function() {
                        if (library.removeTitle(type, id, true)) {
                            sounds.play("remove")
                            toast(qsTr("“%1” deleted").arg(title))
                            leave()
                        } else {
                            toast(qsTr("Couldn't delete all files of “%1”. Is the drive read-only?").arg(title))
                        }
                    } },
                ])
            } },
            { text: qsTr("Cancel"), action: null },
        ])
    }
    function categoryMenu(type, id, title, current) {
        var cats = [{ k: "", t: qsTr("Automatic") }, { k: "movies", t: qsTr("Movies") },
                    { k: "shows", t: qsTr("Series") }, { k: "other", t: qsTr("Other") }]
        dialog.open(qsTr("Move “%1” to").arg(title), "", cats.map(function(c) {
            return { text: (c.k === current ? "✓  " : "") + c.t, action: function() {
                // A show moved to Movies is probably a film in parts, or a
                // movie misread as a show: offer to make it movies for real.
                if (type === "show" && c.k === "movies") app.showToMoviesMenu(id, title)
                else if (type === "movie" && c.k === "shows") app.movieToShowMenu(id, title)
                else library.setCategory(type, id, c.k)
            } }
        }))
    }
    function showToMoviesMenu(id, title) {
        dialog.open(qsTr("Make “%1” movies?").arg(title),
                    qsTr("Each of its files becomes a movie and is looked up again. Watch state is kept, and a rescan won't make it a series again."), [
            { text: qsTr("Make movies"), action: function() {
                var n = library.convertToMovies(id, 0).length
                if (n === 0) return   // not saved: the library error says why
                app.toast(n === 1 ? qsTr("“%1” is now a movie").arg(title) : qsTr("“%1” is now %2 movies").arg(title).arg(n))
                app.backPast("show", id)
            } },
            { text: qsTr("List under Movies only"), action: function() { library.setCategory("show", id, "movies") } },
            { text: qsTr("Cancel"), action: null } ])
    }

    function movieToShowMenu(id, title) {
        dialog.open(qsTr("Make “%1” a series?").arg(title),
                    qsTr("It and the other videos in its folder become episodes of one series, looked up again. Watch state is kept, and a rescan won't make them movies again."), [
            { text: qsTr("Make a series"), action: function() {
                var showId = library.convertToShow(id, 0)
                if (showId <= 0) return
                app.toast(qsTr("“%1” is now a series").arg(title))
                app.backPast("movie", id)
                app.openDetails("show", showId)
            } },
            { text: qsTr("List under Series only"), action: function() { library.setCategory("movie", id, "shows") } },
            { text: qsTr("Cancel"), action: null } ])
    }

    function confirmQuit() {
        dialog.open(qsTr("Quit Kinazala?"), "", [
            { text: qsTr("Quit"), action: function() { Qt.quit() } },
            { text: qsTr("Cancel"), action: null },
        ])
    }

    // Button hints stay hidden until they would help: when keys keep doing
    // nothing (two presses within 4 s that no page handled), they fade in
    // for a while. Every page's HintBar follows `hintsShown`.
    property bool hintsShown: false
    // Where the pointer really is (last movement or press), and whether the
    // cursor is showing. Hover looks go through hoverAt(): a MouseArea's own
    // containsMouse can stay true after a tap (Steam turns taps into mouse
    // clicks that jump the pointer without "leaving" what it was over), so a
    // tapped card would keep its outline.
    property point pointerPos: Qt.point(-1, -1)
    readonly property bool pointerShown: cursorTimer.running
    function hoverAt(item) {
        if (!pointerShown || !item) return false
        var p = item.mapFromItem(null, pointerPos.x, pointerPos.y)
        return p.x >= 0 && p.y >= 0 && p.x < item.width && p.y < item.height
    }
    // And once a button does something, they've done their job: they go
    // soon after (not at once: a glance back is still possible). Only for
    // action buttons; the d-pad moving around is often still looking.
    property real lastMissAt: 0
    property real holdKeyAt: 0   // when a HoldAction took A's press (see onKeyPressed)
    // Interface sounds for key presses: what a press did decides the cue.
    // Toggles and notices add their own, and the most telling one of a
    // press plays (UiSounds). The player and trailer set when they allow it.
    Connections {
        target: keyInjector
        function onKeyPressed(key) {
            sounds.input()
            var at = Date.now()
            Qt.callLater(function() {
                var missed = app.lastMissAt >= at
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
                    if (!missed) sounds.play("type")
                }
            })
        }
    }
    Connections {
        target: keyInjector
        function onKeyPressed(key) {
            if (!app.hintsShown) return
            switch (key) {
            case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Escape: case Qt.Key_Back:
            case Qt.Key_F1: case Qt.Key_F2: case Qt.Key_F3: case Qt.Key_F10: case Qt.Key_Menu:
            case Qt.Key_PageUp: case Qt.Key_PageDown:
                break
            default:
                return
            }
            var at = Date.now()
            // Delivery happens right after this; a press no page took is a miss.
            Qt.callLater(function() {
                if (app.lastMissAt < at && app.hintsShown) { hintsTimer.interval = 1500; hintsTimer.restart() }
            })
        }
    }
    property var missedKeys: []
    function keyMissed(e) {
        if (e.isAutoRepeat) return
        switch (e.key) {
        case Qt.Key_Shift: case Qt.Key_Control: case Qt.Key_Alt: case Qt.Key_Meta: case Qt.Key_AltGr:
        case Qt.Key_CapsLock: case Qt.Key_NumLock: case Qt.Key_Super_L: case Qt.Key_Super_R:
        case Qt.Key_VolumeUp: case Qt.Key_VolumeDown: case Qt.Key_VolumeMute:
            return
        }
        var now = Date.now()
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

    // Everything keyboard-driven lives in this scope; a key no page accepted
    // bubbles up to it.
    FocusScope {
        anchors.fill: parent
        focus: true
        Keys.onPressed: (e) => { app.keyMissed(e); e.accepted = false }

    QQC.StackView {
        id: stack
        anchors.fill: parent
        initialItem: homeComp
        focus: true
        // A page opening or closing has its own sound (instead of the press
        // or B that did it; see UiSounds' ranking).
        property int lastDepth: 1
        onDepthChanged: { sounds.play(depth > lastDepth ? "page-open" : "page-close"); lastDepth = depth }
        onCurrentItemChanged: if (currentItem) currentItem.forceActiveFocus()

        // The page underneath stays opaque while the new one fades in over it
        // (and the closing one fades out over it), so the app background
        // never shows through mid-transition.
        // The fading page is drawn as one picture (a layer) while it fades:
        // faded part by part, its backdrop would brighten the page under it
        // before its dark shading covered it again, and the bottom shade
        // seemed to vanish and come back (Home → title page).
        pushEnter: Transition {
            SequentialAnimation {
                PropertyAction { property: "layer.enabled"; value: true }
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 180 }
                PropertyAction { property: "layer.enabled"; value: false }
            }
        }
        pushExit: Transition { PauseAnimation { duration: 180 } }
        popEnter: Transition { PropertyAction { property: "opacity"; value: 1 } }
        popExit: Transition {
            SequentialAnimation {
                PropertyAction { property: "layer.enabled"; value: true }
                NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 180 }
                PropertyAction { property: "layer.enabled"; value: false }
            }
        }
    }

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

    ConfirmDialog { id: dialog }
    FileInfoDialog { id: fileInfoDialog }
    Toast { id: toastItem }
    }

    // Mouse: the cursor hides after a moment of inactivity (it's mostly the
    // Deck trackpad), right-click or the mouse "back" button acts as Back.
    // The overlay sits on top but only takes right/back clicks; left clicks
    // and hover still reach the UI underneath.
    Item {
        anchors.fill: parent
        z: 10000
        HoverHandler {
            // Qt also sends hover updates when content moves under a resting
            // cursor (scrolling, page slides); only real movement counts.
            property point last: Qt.point(-1, -1)
            onPointChanged: {
                var p = point.scenePosition
                if (Math.abs(p.x - last.x) + Math.abs(p.y - last.y) < 3) return
                last = p
                cursorTimer.restart()   // before the position, so hover checks see the cursor shown
                app.pointerPos = p
                keyInjector.noteMouse()
            }
            cursorShape: cursorTimer.running ? Qt.ArrowCursor : Qt.BlankCursor
        }
        // Any mouse press or touch: hide the button glyphs (passive, so the
        // UI underneath still gets the press).
        PointHandler {
            onActiveChanged: if (active) {
                sounds.input()
                keyInjector.noteMouse()
                app.pointerPos = point.scenePosition
            }
        }
        TapHandler {
            acceptedButtons: Qt.RightButton | Qt.BackButton
            onTapped: keyInjector.tap(Qt.Key_Escape)
        }
    }
    Timer { id: cursorTimer; interval: 2500 }

    // In Desktop Mode KDE keeps an active fullscreen window above everything,
    // Steam's on-screen keyboard included, so it would open hidden behind us.
    // While it's open we drop to a maximised window and go back afterwards.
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

    function toggleFullScreen() {
        app.visibility = app.visibility === Window.FullScreen ? Window.Windowed : Window.FullScreen
    }
    Shortcut { sequences: ["F11"]; onActivated: app.toggleFullScreen() }
}
