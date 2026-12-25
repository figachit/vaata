pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T

LibraryPage {
    id: page
    backKeys: false   // its own Back handling, below

    readonly property list<string> languages: ["en-US", "en-GB", "uk-UA", "cs-CZ", "de-DE", "fr-FR", "es-ES", "it-IT", "pl-PL", "pt-BR", "nl-NL", "sv-SE", "ru-RU", "ja-JP", "ko-KR", "zh-CN"]
    readonly property var kinds: [{ k: "auto", t: qsTr("Auto") }, { k: "movies", t: qsTr("Movies") }, { k: "tv", t: qsTr("TV shows") }, { k: "other", t: qsTr("Other") }]

    function kindLabel(k) { for (let i = 0; i < kinds.length; ++i) if (kinds[i].k === k) return kinds[i].t; return k }
    readonly property var subFonts: [
        { key: "dejavu", name: "DejaVu Sans" }, { key: "sans", name: qsTr("Sans-serif") }, { key: "inter", name: "Inter" },
        { key: "serif", name: qsTr("Serif") }, { key: "mono", name: qsTr("Monospace") },
    ]
    function subFontName() {
        for (let i = 0; i < subFonts.length; ++i) if (subFonts[i].key === settings.subFont) return subFonts[i].name
        return subFonts[0].name
    }
    function masked(s) { return s ? "••••••" + s.slice(-4) : qsTr("Not set") }
    // Line under a key/login row describing the last check.
    function statusText(st, okText, badText, hint) {
        switch (st) {
        case "checking": return qsTr("Checking…")
        case "valid": return okText
        case "invalid": return badText
        case "offline": return qsTr("Couldn't check. You're offline. Connect and try again.")
        case "error": return qsTr("Couldn't check. The service is having trouble. Try again later.")
        }
        return hint
    }
    // Open on a row (the missing-key notice goes to "tmdbKey"): its section, and the row selected.
    property string startRow: ""
    function openOnRow() {
        for (let i = 0; i < sections.length; ++i) {
            const j = sections[i].rows.findIndex(function(r) { return r.id === startRow })
            if (j < 0) continue
            section = i
            rowList.currentIndex = rowList.keepIndex = j
            Qt.callLater(function() { rowList.forceActiveFocus(); rowList.positionViewAtIndex(j, ListView.Contain) })
            return
        }
    }
    Component.onCompleted: {
        if (startRow !== "") openOnRow()
        // The Storage row's size, measured in the background.
        library.measureCache()
        // Re-check on open, e.g. after the network came back.
        if (library.tmdbKeyStatus !== "valid") library.verifyTmdbKey()
        if (opensubs.keyStatus !== "valid") opensubs.verify()
    }

    // Every row of every section, in order: a section starts at its header. Each section is its own function, so the binding follows the settings it reads.
    // The neighbor of cur in list, or null past either end: no wrap, so ◀ on the first value can go back.
    function stepKey(list, cur, dir) {
        const i = list.indexOf(cur) + dir
        return i >= 0 && i < list.length ? list[i] : null
    }
    readonly property var rows: [].concat(libraryRows(), metadataRows(), playbackRows(), subtitleRows(), appearanceRows(), inputRows(), experimentRows(), backupRows(), aboutRows(), developerRows())
    function libraryRows() {
        let r = []
        r.push({ header: true, label: qsTr("Library folders"), icon: "grid" })
        const roots = settings.roots
        for (let i = 0; i < roots.length; ++i) {
            (function(idx, root) {
                r.push({ label: root.path.split("/").pop() || root.path, value: function() { return page.kindLabel(root.kind) }, adjustable: true,
                         detail: root.path,
                         options: function() { return page.kinds.map(function(k) { return k.t }) },
                         choose: function(i) { settings.setRootKind(idx, page.kinds[i].k) },
                         adjust: function(dir) {
                             const n = page.stepKey(page.kinds.map(function(k) { return k.k }), root.kind, dir)
                             if (n === null) return false
                             settings.setRootKind(idx, n)
                             return true
                         },
                         remove: function() {
                             app.confirm(qsTr("Remove this folder?"), root.path + "\n" + qsTr("Your files stay on the drive. Watch history is kept if you add it back."), [
                                 { text: qsTr("Remove"), action: function() { settings.removeRoot(idx) } },
                                 { text: qsTr("Cancel"), action: null } ])
                         } })
            })(i, roots[i])
        }
        r.push({ label: qsTr("Add folder…"), action: function() { app.openFolderPicker() } })
        r.push({ label: qsTr("Hidden titles"), value: function() { return String(library.hiddenCount) },
                 detail: qsTr("Titles you hid. Show them again here."),
                 action: function() { app.openHidden() } })
        r.push({ label: qsTr("Removed titles"), value: function() { return String(settings.excludedPaths.length) },
                 detail: qsTr("Files and folders you removed. Add them back here."),
                 action: function() { app.openRemoved() } })
        r.push({ label: qsTr("Update library"), button: true, value: function() { return library.scanning ? qsTr("Updating…") : "" },
                 action: function() { library.rescan() } })
        return r
    }
    function metadataRows() {
        let r = []
        r.push({ header: true, label: qsTr("Titles and artwork"), icon: "image" })
        r.push({ id: "tmdbKey", label: qsTr("TMDB API key"),
                 value: function() { return settings.tmdbKey || library.tmdbKeyStatus === "none" ? page.masked(settings.tmdbKey) : qsTr("Set by the system") },
                 status: function() { return library.tmdbKeyStatus },
                 detail: function() { return page.statusText(library.tmdbKeyStatus, qsTr("Key works"), qsTr("TMDB didn't accept this key. Check it and try again."),
                                                             qsTr("Get a free key at themoviedb.org, under Settings, then API.")) },
                 action: function() { editor.edit(qsTr("TMDB API key"), settings.tmdbKey, function(v) { settings.tmdbKey = v.trim() }, false, "tmdb") } })
        r.push({ label: qsTr("Find missing matches"),
                 value: function() { return library.unmatchedCount > 0 ? String(library.unmatchedCount) : qsTr("None") },
                 detail: qsTr("Try again on titles with no match"),
                 action: function() {
                     if (library.tmdbKeyStatus !== "valid") { app.toast(qsTr("Add a TMDB API key above first")); return }
                     library.identifyUnmatched(); app.toast(qsTr("Looking up unmatched titles…"))
                 } })
        r.push({ label: qsTr("Refresh all titles"),
                 detail: qsTr("Match every title again, then download its info. Titles you matched or named by hand stay as they are."),
                 action: function() {
                     if (library.tmdbKeyStatus !== "valid") { app.toast(qsTr("Add a TMDB API key above first")); return }
                     app.confirm(qsTr("Refresh all titles?"), qsTr("This downloads descriptions and artwork again. It can take a few minutes."), [
                         { text: qsTr("Refresh all"), action: function() { library.reidentifyAll() } },
                         { text: qsTr("Cancel"), action: null } ])
                 } })
        // Ratings, descriptions, credits and artwork again, keeping every match (quicker than re-identifying, which matches again).
        r.push({ label: qsTr("Update title info"),
                 detail: qsTr("Download ratings, descriptions and artwork again. Every title keeps its match."),
                 action: function() {
                     if (library.tmdbKeyStatus !== "valid") { app.toast(qsTr("Add a TMDB API key above first")); return }
                     library.updateDetails(); app.toast(qsTr("Updating title info…"))
                 } })
        r.push({ label: qsTr("Info language"), defaultText: "en-US", changed: function() { return settings.metadataLanguage !== "en-US" }, reset: function() { settings.metadataLanguage = "en-US" }, value: function() { return settings.metadataLanguage }, adjustable: true,
                 options: function() { return page.languages.slice() },
                 choose: function(i) { settings.metadataLanguage = page.languages[i] },
                 adjust: function(dir) {
                     const n = page.stepKey(page.languages, settings.metadataLanguage, dir)
                     if (n === null) return false
                     settings.metadataLanguage = n
                     return true
                 } })
        // Artwork and video stills kept on the device. Details and artwork
        // refresh by themselves now and then; clearing just starts over.
        r.push({ label: qsTr("Saved images"), value: function() { return library.cacheBytes < 0 ? "…" : Theme.formatSize(library.cacheBytes) },
                 detail: qsTr("Covers and video previews saved on this device."),
                 action: function() {
                     app.confirm(qsTr("Clear saved images?"), qsTr("Covers and previews will download again in the background. Your library and progress stay."), [
                         { text: qsTr("Clear images"), action: function() { library.clearCache(); app.toast(qsTr("Saved images cleared")) } },
                         { text: qsTr("Cancel"), action: null } ])
                 } })
        return r
    }
    function playbackRows() {
        let r = []
        r.push({ header: true, label: qsTr("Playback"), icon: "play" })
        r.push({ label: qsTr("Subtitle languages"), defaultText: "en,eng", changed: function() { return settings.subtitleLanguages !== "en,eng" }, reset: function() { settings.subtitleLanguages = "en,eng" }, value: function() { return settings.subtitleLanguages || qsTr("Any") },
                 detail: qsTr("Language codes, best first, separated by commas. Example: en,uk"),
                 action: function() { editor.edit(qsTr("Subtitle languages"), settings.subtitleLanguages, function(v) { settings.subtitleLanguages = v.replace(/\s+/g, "") }) } })
        r.push({ label: qsTr("Audio languages"), defaultText: "en,eng", changed: function() { return settings.audioLanguages !== "en,eng" }, reset: function() { settings.audioLanguages = "en,eng" }, value: function() { return settings.audioLanguages || qsTr("Original language") },
                 action: function() { editor.edit(qsTr("Audio languages"), settings.audioLanguages, function(v) { settings.audioLanguages = v.replace(/\s+/g, "") }) } })
        r.push({ label: qsTr("Autoplay next episode"), defaultText: qsTr("On"), changed: function() { return settings.autoplayNext !== true }, reset: function() { settings.autoplayNext = true }, toggle: function() { return settings.autoplayNext },
                 action: function() { settings.autoplayNext = !settings.autoplayNext } })
        r.push({ label: qsTr("Ask if you're still watching"), defaultText: qsTr("On"), changed: function() { return settings.stillWatching !== true }, reset: function() { settings.stillWatching = true }, toggle: function() { return settings.stillWatching },
                 detail: qsTr("After 3 episodes in a row without a button press."),
                 action: function() { settings.stillWatching = !settings.stillWatching } })
        r.push({ label: qsTr("Skip intros automatically"), defaultText: qsTr("Off"), changed: function() { return settings.skipIntro !== false }, reset: function() { settings.skipIntro = false }, toggle: function() { return settings.skipIntro },
                 detail: qsTr("Works when the app finds the intro."),
                 action: function() { settings.skipIntro = !settings.skipIntro } })
        r.push({ label: qsTr("Pause when away"), defaultText: qsTr("On"), changed: function() { return settings.pauseWhenAway !== true }, reset: function() { settings.pauseWhenAway = true }, toggle: function() { return settings.pauseWhenAway },
                 detail: qsTr("Pauses when you open the Steam menu or another app. Resumes when you return. Also pauses when the TV turns off."),
                 action: function() { settings.pauseWhenAway = !settings.pauseWhenAway } })
        // Plain-text subtitles: size and line height can also change while watching (the Subtitles panel).
        r.push({ label: qsTr("Subtitle font"), defaultText: "DejaVu Sans", changed: function() { return settings.subFont !== "dejavu" }, reset: function() { settings.subFont = "dejavu" }, adjustable: true,
                 value: function() { return page.subFontName() },
                 detail: qsTr("Applies to simple subtitles. Fancy subtitles keep their own font."),
                 options: function() { return page.subFonts.map(function(f) { return f.name }) },
                 choose: function(i) { settings.subFont = page.subFonts[i].key },
                 adjust: function(dir) {
                     const n = page.stepKey(page.subFonts.map(function(f) { return f.key }), settings.subFont || "dejavu", dir)
                     if (n === null) return false
                     settings.subFont = n
                     return true
                 } })
        r.push({ label: qsTr("Subtitle size"), defaultText: "100%", changed: function() { return settings.subScale !== 1.0 }, reset: function() { settings.subScale = 1.0 }, adjustable: true,
                 value: function() { return Math.round(settings.subScale * 100) + "%" },
                 canStep: function(dir) { const v = Math.round((settings.subScale + dir * 0.1) * 10) / 10; return v >= 0.5 && v <= 2.5 },
                 adjust: function(dir) {
                     const v = Math.round((settings.subScale + dir * 0.1) * 10) / 10
                     if (v < 0.5 || v > 2.5) return false
                     settings.subScale = v
                     return true
                 } })
        r.push({ label: qsTr("Subtitle line height"), defaultText: "1.40", changed: function() { return settings.subLeading !== 1.4 }, reset: function() { settings.subLeading = 1.4 }, adjustable: true,
                 value: function() { return settings.subLeading.toFixed(2) },
                 detail: qsTr("How far apart lines sit. Higher means more space."),
                 canStep: function(dir) { const v = Math.round((settings.subLeading + dir * 0.05) * 100) / 100; return v >= 1.0 && v <= 2.0 },
                 adjust: function(dir) {
                     const v = Math.round((settings.subLeading + dir * 0.05) * 100) / 100
                     if (v < 1.0 || v > 2.0) return false
                     settings.subLeading = v
                     return true
                 } })
        r.push({ label: qsTr("Subtitle position"), defaultText: "7%", changed: function() { return settings.subLift !== 7 }, reset: function() { settings.subLift = 7 }, adjustable: true,
                 value: function() { return settings.subLift + "%" },
                 detail: qsTr("How high subtitles sit above the bottom edge. 0% is the very bottom."),
                 canStep: function(dir) { const v = settings.subLift + dir; return v >= 0 && v <= 50 },
                 adjust: function(dir) {
                     const v = settings.subLift + dir
                     if (v < 0 || v > 50) return false
                     settings.subLift = v
                     return true
                 } })
        r.push({ label: qsTr("Volume button"), defaultText: qsTr("Auto"), changed: function() { return settings.volumeButton !== "auto" }, reset: function() { settings.volumeButton = "auto" }, adjustable: true,
                 value: function() { return settings.volumeButton === "on" ? qsTr("Show") : settings.volumeButton === "off" ? qsTr("Hide") : qsTr("Auto") },
                 detail: qsTr("Shows a volume button in the player. Auto hides it from the couch, where the remote sets volume."),
                 options: function() { return [qsTr("Auto"), qsTr("Show"), qsTr("Hide")] },
                 choose: function(i) { settings.volumeButton = ["auto", "on", "off"][i] },
                 adjust: function(dir) {
                     const n = page.stepKey(["auto", "on", "off"], settings.volumeButton || "auto", dir)
                     if (n === null) return false
                     settings.volumeButton = n
                     return true
                 } })
        r.push({ label: qsTr("Night mode"), defaultText: qsTr("Off"), changed: function() { return settings.nightMode !== false }, reset: function() { settings.nightMode = false }, toggle: function() { return settings.nightMode },
                 detail: qsTr("Evens out loud and quiet scenes. Also in the player's Audio menu."),
                 action: function() { settings.nightMode = !settings.nightMode } })
        return r
    }
    function subtitleRows() {
        let r = []
        r.push({ header: true, label: qsTr("Online subtitles"), icon: "subtitles" })
        r.push({ label: qsTr("OpenSubtitles API key"), value: function() { return page.masked(settings.osApiKey) },
                 status: function() { return opensubs.keyStatus },
                 detail: function() { return page.statusText(opensubs.keyStatus, qsTr("Key works"), qsTr("OpenSubtitles didn't accept this key. Check it and try again."),
                                                             qsTr("Get a key at opensubtitles.com/consumers.")) },
                 action: function() { editor.edit(qsTr("OpenSubtitles API key"), settings.osApiKey, function(v) { settings.osApiKey = v.trim() }, false, "os") } })
        r.push({ label: qsTr("Username"), value: function() { return settings.osUser || qsTr("Not set") },
                 status: function() { return opensubs.loginStatus },
                 detail: function() { return page.statusText(opensubs.loginStatus, qsTr("Signed in"), qsTr("Couldn't sign in. Check your username and password."),
                                                             qsTr("Optional. Signing in raises your daily subtitle download limit.")) },
                 action: function() { editor.edit(qsTr("OpenSubtitles username"), settings.osUser, function(v) { settings.osUser = v.trim() }) } })
        r.push({ label: qsTr("Password"), value: function() { return settings.osPassword ? "••••••" : qsTr("Not set") },
                 action: function() { editor.edit(qsTr("OpenSubtitles password"), "", function(v) { settings.osPassword = v }, true) } })
        return r
    }
    readonly property var screenSaverTimes: [0, 2, 5, 10, 30]   // minutes, 0 is off
    function screenSaverText(n) { return n > 0 ? qsTr("%1 minutes").arg(n) : qsTr("Off") }
    function appearanceRows() {
        let r = []
        r.push({ header: true, label: qsTr("Appearance"), icon: "sliders" })
        r.push({ label: qsTr("Accent color"), defaultText: qsTr("Amber"), changed: function() { return settings.accentColor !== "amber" }, reset: function() { settings.accentColor = "amber" }, adjustable: true,
                 value: function() { return Theme.accentEntry(settings.accentColor).t },
                 detail: qsTr("Highlights, progress bars and the main buttons"),
                 options: function() { return Theme.accents.map(function(a) { return a.t }) },
                 optionColors: function() { return Theme.accents.map(function(a) { return a.c }) },
                 choose: function(i) { settings.accentColor = Theme.accents[i].k },
                 adjust: function(dir) {
                     const n = page.stepKey(Theme.accents.map(function(a) { return a.k }), Theme.accentEntry(settings.accentColor).k, dir)
                     if (n === null) return false
                     settings.accentColor = n
                     return true
                 },
                 action: function() {
                     let ks = Theme.accents.map(function(a) { return a.k })
                     settings.accentColor = Theme.cycle(ks, Theme.accentEntry(settings.accentColor).k, 1)
                 } })
        r.push({ label: qsTr("Titles under covers"), defaultText: qsTr("On"), changed: function() { return settings.coverTitles !== true }, reset: function() { settings.coverTitles = true }, toggle: function() { return settings.coverTitles },
                 detail: qsTr("Turn off to show only covers."),
                 action: function() { settings.coverTitles = !settings.coverTitles } })
        r.push({ label: qsTr("Interface size"), defaultText: qsTr("Default"), changed: function() { return settings.textSize !== "default" }, reset: function() { settings.textSize = "default" }, adjustable: true,
                 value: function() {
                     const k = settings.textSize
                     return k === "smaller" ? qsTr("Smaller") : k === "larger" ? qsTr("Larger") : k === "largest" ? qsTr("Largest") : qsTr("Default")
                 },
                 detail: qsTr("A step smaller or larger than your viewing distance suggests."),
                 options: function() { return [qsTr("Smaller"), qsTr("Default"), qsTr("Larger"), qsTr("Largest")] },
                 choose: function(i) { settings.textSize = ["smaller", "default", "larger", "largest"][i] },
                 adjust: function(dir) {
                     const n = page.stepKey(["smaller", "default", "larger", "largest"], settings.textSize || "default", dir)
                     if (n === null) return false
                     settings.textSize = n
                     return true
                 } })
        r.push({ label: qsTr("Viewing distance"), defaultText: qsTr("Auto"), changed: function() { return settings.display !== "auto" }, reset: function() { settings.display = "auto" }, adjustable: true,
                 value: function() { return settings.display === "couch" ? qsTr("Couch") : settings.display === "desk" ? qsTr("Desk") : settings.display === "close" ? qsTr("Close") : qsTr("Auto") },
                 detail: qsTr("How far you sit from the screen. Auto reads the connected screen: Close on a handheld's own screen, Couch on a TV. It sets the base interface size, TV safe area and volume button for you."),
                 options: function() { return [qsTr("Auto"), qsTr("Close"), qsTr("Desk"), qsTr("Couch")] },
                 choose: function(i) { settings.display = ["auto", "close", "desk", "couch"][i] },
                 adjust: function(dir) {
                     const n = page.stepKey(["auto", "close", "desk", "couch"], settings.display || "auto", dir)
                     if (n === null) return false
                     settings.display = n
                     return true
                 } })
        r.push({ label: qsTr("TV safe area"), defaultText: qsTr("Auto"), changed: function() { return settings.tvSafeArea !== "auto" }, reset: function() { settings.tvSafeArea = "auto" }, adjustable: true,
                 value: function() { return settings.tvSafeArea === "on" ? qsTr("On") : settings.tvSafeArea === "off" ? qsTr("Off") : qsTr("Auto") },
                 detail: qsTr("Keeps text away from edges some TVs cut off. Auto turns it on from the couch."),
                 options: function() { return [qsTr("Auto"), qsTr("On"), qsTr("Off")] },
                 choose: function(i) { settings.tvSafeArea = ["auto", "on", "off"][i] },
                 adjust: function(dir) {
                     const n = page.stepKey(["auto", "on", "off"], settings.tvSafeArea || "auto", dir)
                     if (n === null) return false
                     settings.tvSafeArea = n
                     return true
                 } })
        r.push({ label: qsTr("Covers per row"), defaultText: qsTr("Auto"), changed: function() { return settings.coverColumns !== 0 }, reset: function() { settings.coverColumns = 0 }, adjustable: true,
                 value: function() { return settings.coverColumns === 0 ? qsTr("Auto") : String(settings.coverColumns) },
                 detail: qsTr("How many covers fit across. Auto picks for your screen; a small screen shows fewer than you ask for."),
                 options: function() { return [qsTr("Auto"), "5", "6", "7", "8", "9"] },
                 choose: function(i) { settings.coverColumns = [0, 5, 6, 7, 8, 9][i] },
                 adjust: function(dir) {
                     const n = page.stepKey([0, 5, 6, 7, 8, 9], settings.coverColumns, dir)
                     if (n === null) return false
                     settings.coverColumns = n
                     return true
                 } })
        if (!gamingMode)
            r.push({ label: qsTr("Fullscreen"), defaultText: qsTr("On"), changed: function() { return app.visibility !== Window.FullScreen }, reset: function() { if (app.visibility !== Window.FullScreen) app.toggleFullScreen() }, toggle: function() { return app.visibility === Window.FullScreen },
                     detail: qsTr("Turn off to use a movable window. F11 switches it anywhere."),
                     action: function() { app.toggleFullScreen() } })
        r.push({ label: qsTr("Screensaver"), defaultText: page.screenSaverText(5), changed: function() { return settings.screenSaver !== 5 }, reset: function() { settings.screenSaver = 5 }, adjustable: true,
                 value: function() { return page.screenSaverText(settings.screenSaver) },
                 detail: qsTr("Shows pictures from your library after this long without a button press. Never while a video plays."),
                 options: function() { return page.screenSaverTimes.map(page.screenSaverText) },
                 choose: function(i) { settings.screenSaver = page.screenSaverTimes[i] },
                 adjust: function(dir) {
                     const n = page.stepKey(page.screenSaverTimes, settings.screenSaver, dir)
                     if (n === null) return false
                     settings.screenSaver = n
                     return true
                 } })
        r.push({ label: qsTr("Interface sounds"), defaultText: qsTr("On"), changed: function() { return settings.uiSounds !== true }, reset: function() { settings.uiSounds = true }, toggle: function() { return settings.uiSounds },
                 detail: qsTr("Soft sounds when you move, choose, or get a notice. In the player, only while paused."),
                 action: function() { settings.uiSounds = !settings.uiSounds } })
        r.push({ label: qsTr("Reduce motion"), defaultText: qsTr("Off"), changed: function() { return settings.reduceMotion !== false }, reset: function() { settings.reduceMotion = false }, toggle: function() { return settings.reduceMotion },
                 detail: qsTr("Fade screens in instead of sliding or zooming."),
                 action: function() { settings.reduceMotion = !settings.reduceMotion } })
        r.push({ label: qsTr("High contrast"), defaultText: qsTr("Off"), changed: function() { return settings.highContrast !== false }, reset: function() { settings.highContrast = false }, toggle: function() { return settings.highContrast },
                 detail: qsTr("Brighter text and lines, and darker shading behind text on pictures."),
                 action: function() { settings.highContrast = !settings.highContrast } })
        return r
    }
    function inputRows() {
        let r = []
        r.push({ header: true, label: qsTr("Remote and controller"), icon: "keyboard" })
        r.push({ label: qsTr("Ask before quitting"), defaultText: qsTr("On"), changed: function() { return settings.confirmQuit !== true }, reset: function() { settings.confirmQuit = true }, toggle: function() { return settings.confirmQuit },
                 detail: qsTr("B on the home screen asks before closing the app. Off closes it at once."),
                 action: function() { settings.confirmQuit = !settings.confirmQuit } })
        r.push({ label: qsTr("HDMI-CEC TV remote"), defaultText: qsTr("On"), changed: function() { return settings.cecEnabled !== true }, reset: function() { settings.cecEnabled = true }, toggle: function() { return settings.cecEnabled },
                 detail: function() { return cec.status }, action: function() { settings.cecEnabled = !settings.cecEnabled } })
        r.push({ label: qsTr("Controller"), detail: qsTr("The controller we found. Button hints match it."), value: function() { return gamepad.connected ? gamepad.name : qsTr("None") } })
        return r
    }
    // The section is hidden while it has no rows. Header: flask icon, "These may change or go away".
    function experimentRows() {
        let r = []
        r.push({ header: true, label: qsTr("Experiments"), icon: "flask", note: qsTr("These may change or go away") })
        r.push({ label: qsTr("Find intros and credits"), defaultText: qsTr("On"), changed: function() { return settings.findIntros !== true }, reset: function() { settings.findIntros = true }, toggle: function() { return settings.findIntros },
                 detail: qsTr("Compares the sound of episodes in a season to find the intro and the credits. Works without chapters."),
                 action: function() { settings.findIntros = !settings.findIntros } })
        r.push({ label: qsTr("Join movies split into files"), defaultText: qsTr("On"), changed: function() { return settings.joinParts !== true }, reset: function() { settings.joinParts = true }, toggle: function() { return settings.joinParts },
                 detail: qsTr("Plays all the files as one movie, with a chapter for each part. DVD and Blu-ray discs stay separate."),
                 action: function() { settings.joinParts = !settings.joinParts } })
        r.push({ label: qsTr("Show copies of a movie as one"), defaultText: qsTr("On"), changed: function() { return settings.groupVersions !== true }, reset: function() { settings.groupVersions = true }, toggle: function() { return settings.groupVersions },
                 detail: qsTr("Several files of the same movie, such as 4K and 1080p, become one title with a tile for each."),
                 action: function() { settings.groupVersions = !settings.groupVersions } })
        r.push({ label: qsTr("Empty screen style"), defaultText: qsTr("Ripple"), changed: function() { return settings.emptyStyle !== "ripple" }, reset: function() { settings.emptyStyle = "ripple" }, adjustable: true,
                 value: function() { return settings.emptyStyle === "quiet" ? qsTr("Quiet") : qsTr("Ripple") },
                 detail: qsTr("The dot screen behind an empty library and titles with no picture. Ripple is bands of violet and blue; Quiet is soft grey-blue and calmer."),
                 options: function() { return [qsTr("Ripple"), qsTr("Quiet")] },
                 choose: function(i) { settings.emptyStyle = ["ripple", "quiet"][i] },
                 adjust: function(dir) {
                     const n = page.stepKey(["ripple", "quiet"], settings.emptyStyle, dir)
                     if (n === null) return false
                     settings.emptyStyle = n
                     return true
                 } })
        return r
    }
    function backupRows() {
        let r = []
        r.push({ header: true, label: qsTr("Backup"), icon: "drive" })
        r.push({ label: qsTr("Back up now"), value: function() { return backup.busy ? qsTr("Working…") : "" },
                 detail: qsTr("Your library, watch history and settings in one file. Keys and your account are left out."),
                 action: function() { if (!backup.busy) app.openBackupFolder() } })
        r.push({ label: qsTr("Restore a backup"), value: function() { return "" },
                 detail: qsTr("Replaces what is here with what is in the file. You are asked first."),
                 action: function() { if (!backup.busy) app.openBackupFile() } })
        return r
    }
    function aboutRows() {
        let r = []
        r.push({ header: true, label: qsTr("About"), icon: "more" })
        r.push({ label: appName, value: function() { return appVersion }, chevron: false, action: function() { page.tapVersion() } })
        r.push({ label: "mpv", value: function() { return about.mpvVersion() } })
        r.push({ label: "FFmpeg", value: function() { return about.ffmpegVersion() } })
        r.push({ label: qsTr("Run setup again"), value: function() { return "" }, detail: qsTr("The first-run questions: how you watch, folders and keys. Nothing is removed."),
                 action: function() { app.openSetup() } })
        r.push({ label: qsTr("Problem report"), value: function() { return about.lastRunEndedBadly() ? qsTr("Last run crashed") : "" },
                 detail: qsTr("What to send with a bug report. You see it first; nothing is sent."), action: function() { logDialog.open(true) } })
        r.push({ label: qsTr("Licenses and credits"), value: function() { return "" }, action: function() { creditsDialog.open() } })
        return r
    }

    function developerRows() {
        let r = []
        if (!settings.developerMode) return r
        r.push({ header: true, label: qsTr("Developer"), icon: "flask", note: qsTr("For finding out why something fails") })
        r.push({ label: qsTr("Logs"), value: function() { return about.lastRunEndedBadly() ? qsTr("Last run crashed") : "" },
                 detail: qsTr("What the app did, to find out why something failed."), action: function() { logDialog.open(false) } })
        // What the app saw of the screen, for working out why a TV looks wrong.
        r.push({ label: qsTr("Screen"), value: function() { return app.width + " × " + app.height + " px, UI " + Theme.scale.toFixed(2) + ", text " + Theme.textScale.toFixed(1) },
                 detail: qsTr("What Qt reports: %1, %2 ppi.").arg(Screen.name || "?").arg(Math.round(Screen.pixelDensity * 25.4)) })
        r.push({ label: qsTr("Detected display"), value: function() { return displayInfo.detectedTv ? qsTr("External screen") : qsTr("Built-in screen") },
                 detail: displayInfo.reason })
        r.push({ label: qsTr("Viewing distance in use"), value: function() { return (displayInfo.distance === "couch" ? qsTr("Couch") : displayInfo.distance === "desk" ? qsTr("Desk") : qsTr("Close")) + (settings.display === "auto" ? "" : qsTr(" (set by you)")) } })
        for (const o of displayInfo.outputs)
            r.push({ label: qsTr("Output"), value: function() { return o } })
        r.push({ label: qsTr("Device"), value: function() { return displayInfo.device || qsTr("Unknown") } })
        r.push({ label: qsTr("Component gallery"), detail: qsTr("Every control in every state, for design review."),
                 action: function() { app.openGallery() } })
        r.push({ label: qsTr("Turn off developer mode"), detail: qsTr("Hides this section. Tap the version in About seven times to bring it back."),
                 action: function() { settings.developerMode = false; page.section = Math.min(page.section, page.sections.length - 1); app.toast(qsTr("Developer mode is off")) } })
        return r
    }
    // Android's way in: tap the version a few times; a pause starts the count again.
    property int versionTaps: 0
    Timer { id: tapReset; interval: 2000; onTriggered: page.versionTaps = 0 }
    function tapVersion() {
        if (settings.developerMode) { app.toast(qsTr("Developer mode is already on")); return }
        tapReset.restart()
        if (++page.versionTaps >= 7) {
            page.versionTaps = 0
            settings.developerMode = true
            app.toast(qsTr("Developer mode is on"))
        } else if (page.versionTaps >= 4) app.toast(qsTr("%n more tap(s) to turn on developer mode", "", 7 - page.versionTaps))
    }

    // Sections, as in Plasma's System Settings: categories on the left, the chosen one's settings on the right as a list.
    readonly property var sections: {
        let out = [], cur = null
        for (let i = 0; i < rows.length; ++i) {
            if (rows[i].header) { cur = { title: rows[i].label, icon: rows[i].icon, note: rows[i].note || "", rows: [] }; out.push(cur) }
            else if (cur) cur.rows.push(rows[i])
        }
        return out
    }
    property int section: 0
    readonly property var current: sections[Math.min(section, sections.length - 1)] || ({ title: "", rows: [] })
    // Rows of the section on show that differ from their default, and putting them back (after asking).
    readonly property var changedRows: current.rows.filter(function(r) { return r.changed && r.changed() })
    function resetSection() {
        const rows = page.changedRows
        if (rows.length === 0) return
        const title = page.current.title
        app.confirm(qsTr("Reset %1 to defaults?").arg(title), rows.map(function(r) { return r.label }).join("\n"), [
            { text: qsTr("Reset"), action: function() {
                rows.forEach(function(r) { if (r.reset) r.reset() })
                app.toast(qsTr("%1 reset to defaults").arg(title))
                rowList.forceActiveFocus()
            } },
            { text: qsTr("Cancel"), action: null } ], null, { plain: true })
    }
    function goSection(i) {
        if (i < 0 || i >= sections.length || i === section) return
        section = i
        rowList.currentIndex = rowList.keepIndex = 0
        rowList.positionViewAtBeginning()
    }

    // --- Categories ---------------------------------------------------------
    Item {
        id: sidebar
        // As wide as the longest category name needs (icon, gaps and the row's padding with it), never under 300 px.
        property real namesWidth: 0
        width: Math.max(Theme.px(300), namesWidth)
        TextMetrics { id: navMetrics; font.family: Theme.font; font.pixelSize: Theme.fontBody }
        function measureNames() {
            let w = 0
            for (let i = 0; i < page.sections.length; ++i) {
                navMetrics.text = page.sections[i].title
                w = Math.max(w, navMetrics.width)
            }
            // The row: its left padding, the icon and the gap, the name, and room to its right as on the left; the sidebar's
            // own left margin and the gap to the divider.
            namesWidth = w + Theme.gutter - Theme.pad(14) + 2 * Theme.pad(14) + Theme.px(20) + Theme.pad(12) + Theme.pad(14) + Theme.gap(16)
        }
        Component.onCompleted: measureNames()
        Connections { target: Theme; function onFontBodyChanged() { sidebar.measureNames() } }
        anchors { top: parent.top; bottom: hints.top; left: parent.left }

        Label {
            id: heading
            role: "page"
            x: Theme.gutter
            y: Theme.edgeTop
            text: qsTr("Settings")
        }
        ListView {
            id: nav
            anchors { top: heading.bottom; topMargin: Theme.gap(22); left: parent.left; leftMargin: Theme.gutter - Theme.pad(14)
                      right: parent.right; rightMargin: Theme.gap(16); bottom: parent.bottom }
            interactive: false
            spacing: Theme.pad(2)
            model: page.sections
            currentIndex: page.section
            // A category, on Qt Quick Controls' list row. A click opens it; the list keeps the focus for the controller.
            delegate: T.ItemDelegate {
                id: navRow
                required property var modelData
                required property int index
                readonly property bool sel: index === page.section
                // The full look while keys are in use; a click leaves the category's selected fill.
                readonly property bool lit: sel && nav.activeFocus && !keyInjector.mouseActive
                width: nav.width
                height: Theme.navRowH
                focusPolicy: Qt.NoFocus
                hoverEnabled: true
                padding: 0
                Accessible.role: Accessible.PageTab
                Accessible.name: modelData.title
                Accessible.selected: sel
                onClicked: { page.goSection(index); rowList.forceActiveFocus() }
                background: Rectangle {
                    radius: Theme.radius
                    border.width: navRow.lit ? Theme.ringRowWidth : 0
                    border.color: Theme.ringRow
                    color: navRow.lit ? Theme.fillRow : navRow.sel ? Theme.fillRowSelected : navRow.hovered && app.hoverAt(navRow) ? Theme.fillRowHover : Theme.clear
                    Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
                }
                Row {
                    anchors { left: parent.left; leftMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
                    spacing: Theme.pad(12)
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: modelData.icon
                        size: Theme.px(20)
                        color: navRow.lit || navRow.sel ? Theme.text : Theme.textDim
                    }
                    Label {
                        role: "body"
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.title
                        color: navRow.lit || navRow.sel ? Theme.text : Theme.textDim
                    }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }
            focus: true
            Keys.onUpPressed: page.goSection(page.section - 1)
            Keys.onDownPressed: page.goSection(page.section + 1)
            Keys.onRightPressed: rowList.forceActiveFocus()
            Keys.onReturnPressed: (e) => { if (e.isAutoRepeat) return; rowList.forceActiveFocus() }
            Keys.onEnterPressed: (e) => { if (e.isAutoRepeat) return; rowList.forceActiveFocus() }
            // Space acts on its release, once: a held Space opening a dialog must not reach the dialog's buttons.
            property bool spaceDown: false
            Keys.onSpacePressed: (e) => { if (!e.isAutoRepeat) spaceDown = true }
            Keys.onReleased: (e) => {
                if (e.key !== Qt.Key_Space || e.isAutoRepeat) return
                e.accepted = true
                if (spaceDown) { spaceDown = false; rowList.forceActiveFocus() }
            }
        }
        // The divider between the two panes.
        Rectangle {
            anchors { right: parent.right; top: nav.top; bottom: parent.bottom }
            width: 1
            color: Theme.hairline
        }
    }

    // --- The chosen section, as a list ---------------------------------------
    Item {
        id: pane
        anchors { left: sidebar.right; right: parent.right; top: parent.top; bottom: hints.top }
        // The list starts at the left, a step in from the divider, and ends at the right edge of the safe area; a wide screen caps it so a row's label and control stay within reach of each other.
        readonly property real listX: Theme.px(40)
        readonly property real listWidth: Math.min(width - listX - Theme.gutter, Theme.px(900))

        Column {
            id: paneHead
            x: pane.listX + Theme.px(14)   // level with the rows' text
            y: Theme.edgeTop + Theme.px(8)
            spacing: Theme.pad(2)
            Label {
                role: "title"
                text: page.current.title
            }
            Label {
                role: "caption"
                visible: text !== ""
                text: page.current.note || ""
                color: Theme.textFaint
            }
        }

        // Back to the defaults, only while something in this section differs.
        Button {
            id: defaultsBtn
            visible: page.changedRows.length > 0
            x: pane.listX + pane.listWidth - width
            y: paneHead.y + Math.round((paneHead.height - height) / 2)   // level with the title
            text: qsTr("Use defaults")
            onActivated: page.resetSection()
            Keys.onDownPressed: rowList.forceActiveFocus()
            onVisibleChanged: if (!visible && activeFocus) rowList.forceActiveFocus()
        }

        FormList {
            id: rowList
            x: pane.listX
            width: pane.listWidth
            // The first row starts where the first category's row does, in line across the divider. Never above the title and the
            // Use defaults button (room kept for it, so the rows do not jump when it shows).
            anchors { top: parent.top; topMargin: Math.max(nav.y, paneHead.y + Math.max(paneHead.height, defaultsBtn.height) + Theme.px(8)); bottom: parent.bottom; bottomMargin: Theme.pad(10) }
            clip: true
            model: page.current.rows
            highlightMoveDuration: Theme.move(Theme.dur.cursor)
            preferredHighlightBegin: height * 0.3
            preferredHighlightEnd: height * 0.7
            highlightRangeMode: ListView.ApplyRange
            onBack: nav.forceActiveFocus()
            onUpFromTop: if (defaultsBtn.visible) defaultsBtn.forceActiveFocus()
        }
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.gap(16) }
        hints: rowList.onRemove
               ? [{ btn: "A", text: qsTr("Remove") }, { btn: "B", text: qsTr("Back") }]
               : nav.activeFocus
               ? [{ btn: "A", text: qsTr("Open") }, { btn: "LB", text: qsTr("Previous") }, { btn: "RB", text: qsTr("Next") }, { btn: "B", text: qsTr("Back") }]
               : rowList.selecting
               ? [{ btn: "A", text: qsTr("Pick") }, { btn: "B", text: qsTr("Close") }]
               : (((page.current.rows[rowList.currentIndex] || {}).options && (page.current.rows[rowList.currentIndex] || {}).choose)
                  ? [{ btn: "A", text: qsTr("Choose") }]
                  : (page.current.rows[rowList.currentIndex] || {}).adjust
                  ? [{ btn: "◀▶", text: qsTr("Change") }] : [{ btn: "A", text: qsTr("Change") }])
                 .concat([{ btn: "X", text: qsTr("Remove") }, { btn: "B", text: qsTr("Back") }])
                 .filter(function(h) { return h.btn !== "X" || !!(page.current.rows[rowList.currentIndex] || {}).remove })   // only a library folder can go
    }

    CreditsDialog { id: creditsDialog; z: 10 }
    LogDialog { id: logDialog; z: 10 }

    // Text editing: a solid card over a dimmed page, so the settings behind never show through the keys.
    Modal {
        id: editor
        z: 10
        property string title
        accessibleName: title
        property bool secret: false
        property var callback: null
        // An API key can also come from a phone: "tmdb" or "os" (which form the phone gets), empty for other text.
        property string phoneKind: ""
        property string mode: "type"      // "type", "phone" (the code shown) or "got" (the phone sent the key)
        readonly property string keyStatus: phoneKind === "tmdb" ? library.tmdbKeyStatus : phoneKind === "os" ? opensubs.keyStatus : ""
        readonly property string keyValue: phoneKind === "tmdb" ? settings.tmdbKey : phoneKind === "os" ? settings.osApiKey : ""
        // As wide as what it shows: the keyboard, or the code with its steps.
        cardWidth: editCol.width + Theme.px(64)
        cardHeight: editCol.height + Theme.px(56)
        onDismissed: finish(false)
        onShownChanged: if (!shown) phoneEntry.stop()

        function edit(t, value, cb, isSecret, kind) {
            title = t
            secret = isSecret === true
            callback = cb
            phoneKind = kind || ""
            mode = "type"
            ekb.text = value || ""
            shown = true
            ekb.row = 1; ekb.col = 0
            ekb.forceActiveFocus()
        }
        function finish(save) {
            if (save && callback && mode === "type") callback(ekb.text)
            shown = false
            rowList.forceActiveFocus()
        }
        function usePhone() {
            if (!phoneEntry.start(phoneKind)) { app.toast(qsTr("Connect to Wi-Fi to send the key from your phone")); return }
            mode = "phone"
            Qt.callLater(function() { phonePanel.typeButton.forceActiveFocus() })
        }
        function typeIt() {
            phoneEntry.stop()
            mode = "type"
            ekb.row = 1; ekb.col = 0
            Qt.callLater(function() { ekb.forceActiveFocus() })
        }
        Connections {
            target: phoneEntry
            enabled: editor.shown && editor.mode === "phone"
            function onReceived(tmdb, os) {
                const v = editor.phoneKind === "tmdb" ? tmdb : os
                // Nothing for this key came: the page has closed, so show a fresh code.
                if (!v) { phoneEntry.start(editor.phoneKind); return }
                editor.callback(v)
                editor.mode = "got"
                Qt.callLater(function() { doneBtn.forceActiveFocus() })
            }
        }

        Column {
            id: editCol
            anchors.centerIn: parent
            spacing: Theme.gap(18)
            Label {
                role: "title"
                width: ekb.width
                horizontalAlignment: Text.AlignHCenter
                text: editor.title
            }
            EntryField {
                id: efield
                visible: editor.mode === "type"
                width: ekb.width
                board: ekb
                secret: editor.secret
                accessibleName: editor.title
                onButtonDown: if (ekb.shown) ekb.forceActiveFocus(); else (phoneBtn.visible ? phoneBtn : saveBtn).forceActiveFocus()
            }
            OnScreenKeyboard {
                id: ekb
                visible: editor.mode === "type"
                onDone: editor.finish(true)
                onExitDown: (phoneBtn.visible ? phoneBtn : saveBtn).forceActiveFocus()
                // Shown: the keyboard button is above the keys.
                onExitUp: if (shown) efield.button.forceActiveFocus()
            }
            // An API key: send it from a phone instead of typing it. Its own line, so Cancel and Save keep their places.
            Button {
                id: phoneBtn
                visible: editor.mode === "type" && editor.phoneKind !== ""
                width: ekb.width
                text: qsTr("Use my phone")
                icon.name: "phone"
                onActivated: editor.usePhone()
                Keys.onUpPressed: ekb.forceActiveFocus()
                KeyNavigation.down: saveBtn
            }
            PhonePanel {
                id: phonePanel
                visible: editor.mode === "phone"
                site: editor.phoneKind === "tmdb" ? "themoviedb.org" : "opensubtitles.com"
                below: cancelBtn
                onTypeIt: editor.typeIt()
            }
            // The phone sent the key: it is saved, and checked like a typed one.
            KeyPanel {
                id: gotPanel
                visible: editor.mode === "got" && editor.keyStatus === "valid"
                width: ekb.width
                label: qsTr("Key works")
                secret: editor.keyValue
                below: doneBtn
                onChange: editor.usePhone()
            }
            Label {
                role: "body"
                visible: editor.mode === "got" && editor.keyStatus !== "valid"
                width: ekb.width
                wrapMode: Text.Wrap
                text: page.statusText(editor.keyStatus, "", editor.phoneKind === "tmdb" ? qsTr("TMDB didn't accept this key. Check it and try again.")
                                                                                     : qsTr("OpenSubtitles didn't accept this key. Check it and try again."), qsTr("Key saved"))
                color: editor.keyStatus === "invalid" ? Theme.danger : Theme.textDim
            }
            Button {
                id: doneBtn
                visible: editor.mode === "got"
                width: ekb.width
                text: editor.keyStatus === "invalid" ? qsTr("Try again") : qsTr("Done")
                tone: activeFocus ? "accent" : "neutral"
                onActivated: editor.keyStatus === "invalid" ? editor.usePhone() : editor.finish(false)
                Keys.onUpPressed: if (gotPanel.visible) gotPanel.changeButton.forceActiveFocus()
            }
            // Cancel and Save, side by side under the input (only Cancel while the code shows). ☰ saves too.
            Row {
                visible: editor.mode !== "got"
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.pad(10)
                Button {
                    id: cancelBtn
                    width: (ekb.width - Theme.pad(10)) / 2
                    text: qsTr("Cancel")
                    onActivated: editor.finish(false)
                    KeyNavigation.right: saveBtn
                    Keys.onUpPressed: editor.mode === "phone" ? phonePanel.typeButton.forceActiveFocus() : (phoneBtn.visible ? phoneBtn : ekb).forceActiveFocus()
                }
                Button {
                    id: saveBtn
                    visible: editor.mode === "type"
                    width: cancelBtn.width
                    text: qsTr("Save")
                    // The main action is lit amber while it has focus only, as in the dialogs.
                    tone: activeFocus ? "accent" : "neutral"
                    onActivated: editor.finish(true)
                    KeyNavigation.left: cancelBtn
                    Keys.onUpPressed: (phoneBtn.visible ? phoneBtn : ekb).forceActiveFocus()
                }
            }
            HintBar {
                hints: editor.mode === "phone" ? [{ btn: "B", text: qsTr("Type it instead") }]
                     : editor.mode === "got" ? [{ btn: "A", text: qsTr("Select") }, { btn: "B", text: qsTr("Close") }]
                     : [{ btn: "A", text: qsTr("Type") }, { btn: "LB", text: qsTr("Delete word") }, { btn: "B", text: qsTr("Cancel") }].filter(function(h) { return h.btn !== "A" || (!ekb.shown && launchedFromSteam) })
            }
        }
        onKeyPressed: (e) => {
            if (e.key !== Qt.Key_Escape) return
            e.accepted = true
            // B on the code goes back to typing; elsewhere it closes.
            if (!e.isAutoRepeat) { if (mode === "phone") typeIt(); else finish(false) }
        }
    }

    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Backspace) { if (!e.isAutoRepeat) keyInjector.tap(Qt.Key_Escape); e.accepted = true }
        // L1 / R1: the previous / next category, from either pane.
        else if (e.key === Qt.Key_PageUp || e.key === Qt.Key_PageDown) {
            page.goSection(page.section + (e.key === Qt.Key_PageUp ? -1 : 1))
            e.accepted = true
        }
    }
    Keys.onEscapePressed: (e) => { if (!e.isAutoRepeat) app.back() }
}
