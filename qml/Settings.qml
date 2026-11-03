import QtQuick

FocusScope {
    id: page
    // Opaque, so Home doesn't show through while this page fades in over it
    // (and then vanish at once when the fade ends).
    Rectangle { anchors.fill: parent; color: Theme.bg }

    readonly property var languages: ["en-US", "en-GB", "uk-UA", "cs-CZ", "de-DE", "fr-FR", "es-ES", "it-IT", "pl-PL", "pt-BR", "nl-NL", "sv-SE", "ru-RU", "ja-JP", "ko-KR", "zh-CN"]
    readonly property var sorts: [{ k: "title", t: qsTr("Title") }, { k: "year", t: qsTr("Year") }, { k: "added", t: qsTr("Date added") }]
    readonly property var kinds: [{ k: "auto", t: qsTr("Auto") }, { k: "movies", t: qsTr("Movies") }, { k: "tv", t: qsTr("TV shows") }, { k: "other", t: qsTr("Other") }]

    readonly property var logoModes: [{ k: "both", t: qsTr("Home and title page") }, { k: "home", t: qsTr("Home only") },
                                      { k: "details", t: qsTr("Title page only") }, { k: "off", t: qsTr("Off") }]

    function kindLabel(k) { for (var i = 0; i < kinds.length; ++i) if (kinds[i].k === k) return kinds[i].t; return k }
    function cycle(list, value, dir) {
        var i = list.indexOf(value)
        return list[(i + dir + list.length) % list.length]
    }
    function onOff(b) { return b ? qsTr("On") : qsTr("Off") }
    function masked(s) { return s ? "••••••" + s.slice(-4) : qsTr("Not set") }
    // Line under a key/login row describing the last check.
    function statusText(st, okText, badText, hint) {
        switch (st) {
        case "checking": return qsTr("Checking…")
        case "valid": return okText
        case "invalid": return badText
        case "offline": return qsTr("Couldn't check: no connection to the service")
        }
        return hint
    }
    Component.onCompleted: {
        // Re-check on open, e.g. after the network came back.
        if (library.tmdbKeyStatus !== "valid") library.verifyTmdbKey()
        if (opensubs.keyStatus !== "valid") opensubs.verify()
    }

    readonly property var rows: {
        var r = []
        r.push({ header: true, label: qsTr("Library folders") })
        var roots = settings.roots
        for (var i = 0; i < roots.length; ++i) {
            (function(idx, root) {
                r.push({ label: root.path, value: function() { return page.kindLabel(root.kind) }, adjustable: true,
                         detail: qsTr("A: change type · X: remove"),
                         adjust: function(dir) {
                             var ks = page.kinds.map(function(k) { return k.k })
                             settings.setRootKind(idx, page.cycle(ks, root.kind, dir))
                         },
                         remove: function() {
                             dialog.open(qsTr("Remove folder?"), root.path + "\n" + qsTr("Watch history is kept if you add it again."), [
                                 { text: qsTr("Remove"), action: function() { settings.removeRoot(idx) } },
                                 { text: qsTr("Cancel"), action: null } ])
                         } })
            })(i, roots[i])
        }
        r.push({ label: qsTr("Add folder…"), action: function() { app.openFolderPicker() } })
        r.push({ label: qsTr("Rescan library"), value: function() { return library.scanning ? qsTr("Scanning…") : "" },
                 action: function() { library.rescan() } })

        r.push({ header: true, label: qsTr("Metadata") })
        r.push({ label: qsTr("TMDB API key"),
                 value: function() { return settings.tmdbKey || library.tmdbKeyStatus === "none" ? page.masked(settings.tmdbKey) : qsTr("From environment") },
                 status: function() { return library.tmdbKeyStatus },
                 detail: function() { return page.statusText(library.tmdbKeyStatus, qsTr("Key works"), qsTr("TMDB rejected this key"),
                                                             qsTr("Free key from themoviedb.org → Settings → API")) },
                 action: function() { editor.edit(qsTr("TMDB API key"), settings.tmdbKey, function(v) { settings.tmdbKey = v.trim() }) } })
        r.push({ label: qsTr("Identify unmatched titles"),
                 value: function() { return library.unmatchedCount > 0 ? String(library.unmatchedCount) : qsTr("None") },
                 detail: qsTr("Look up titles that found no match again"),
                 action: function() {
                     if (library.tmdbKeyStatus !== "valid") { app.toast(qsTr("Add a working TMDB API key first")); return }
                     library.identifyUnmatched(); app.toast(qsTr("Looking up unmatched titles…"))
                 } })
        r.push({ label: qsTr("Re-identify all titles"),
                 detail: qsTr("Fetch metadata for the whole library again; titles you identified by hand keep their match"),
                 action: function() {
                     if (library.tmdbKeyStatus !== "valid") { app.toast(qsTr("Add a working TMDB API key first")); return }
                     dialog.open(qsTr("Re-identify all titles?"), qsTr("Descriptions and artwork are downloaded again. This can take a few minutes."), [
                         { text: qsTr("Re-identify"), action: function() { library.reidentifyAll() } },
                         { text: qsTr("Cancel"), action: null } ])
                 } })
        r.push({ label: qsTr("Metadata language"), value: function() { return settings.metadataLanguage }, adjustable: true,
                 adjust: function(dir) { settings.metadataLanguage = page.cycle(page.languages, settings.metadataLanguage, dir) } })

        r.push({ header: true, label: qsTr("Playback") })
        r.push({ label: qsTr("Subtitle languages"), value: function() { return settings.subtitleLanguages || qsTr("Any") },
                 detail: qsTr("Comma separated, in order of preference (e.g. en,uk)"),
                 action: function() { editor.edit(qsTr("Subtitle languages"), settings.subtitleLanguages, function(v) { settings.subtitleLanguages = v.replace(/\s+/g, "") }) } })
        r.push({ label: qsTr("Audio languages"), value: function() { return settings.audioLanguages || qsTr("Original") },
                 action: function() { editor.edit(qsTr("Audio languages"), settings.audioLanguages, function(v) { settings.audioLanguages = v.replace(/\s+/g, "") }) } })
        r.push({ label: qsTr("Autoplay next episode"), value: function() { return page.onOff(settings.autoplayNext) },
                 action: function() { settings.autoplayNext = !settings.autoplayNext } })
        r.push({ label: qsTr("Skip intros automatically"), value: function() { return page.onOff(settings.skipIntro) },
                 detail: qsTr("When the file has an intro chapter"),
                 action: function() { settings.skipIntro = !settings.skipIntro } })
        r.push({ label: qsTr("Night mode"), value: function() { return page.onOff(settings.nightMode) },
                 detail: qsTr("Evens out loud and quiet scenes. The same switch as in the player's Audio menu"),
                 action: function() { settings.nightMode = !settings.nightMode } })

        r.push({ header: true, label: qsTr("Online subtitles (OpenSubtitles.com)") })
        r.push({ label: qsTr("API key"), value: function() { return page.masked(settings.osApiKey) },
                 status: function() { return opensubs.keyStatus },
                 detail: function() { return page.statusText(opensubs.keyStatus, qsTr("Key works"), qsTr("OpenSubtitles rejected this key"),
                                                             qsTr("From opensubtitles.com/consumers")) },
                 action: function() { editor.edit(qsTr("OpenSubtitles API key"), settings.osApiKey, function(v) { settings.osApiKey = v.trim() }) } })
        r.push({ label: qsTr("Username"), value: function() { return settings.osUser || qsTr("Not set") },
                 status: function() { return opensubs.loginStatus },
                 detail: function() { return page.statusText(opensubs.loginStatus, qsTr("Signed in"), qsTr("Wrong username or password"),
                                                             qsTr("Optional, raises the daily download limit")) },
                 action: function() { editor.edit(qsTr("OpenSubtitles username"), settings.osUser, function(v) { settings.osUser = v.trim() }) } })
        r.push({ label: qsTr("Password"), value: function() { return settings.osPassword ? "••••••" : qsTr("Not set") },
                 action: function() { editor.edit(qsTr("OpenSubtitles password"), "", function(v) { settings.osPassword = v }, true) } })

        r.push({ header: true, label: qsTr("Home screen") })
        r.push({ label: qsTr("Title logos"),
                 value: function() { return (page.logoModes.filter(function(m) { return m.k === settings.titleLogos })[0] || page.logoModes[0]).t },
                 detail: qsTr("Show a title's logo instead of its name, when TMDB has one"), adjustable: true,
                 adjust: function(dir) { settings.titleLogos = page.cycle(page.logoModes.map(function(m) { return m.k }), settings.titleLogos, dir) } })
        r.push({ label: qsTr("Accent colour"), adjustable: true,
                 value: function() { return Theme.accentEntry(settings.accentColor).t },
                 detail: qsTr("Highlights, progress bars and the main buttons"),
                 adjust: function(dir) {
                     var ks = Theme.accents.map(function(a) { return a.k })
                     settings.accentColor = page.cycle(ks, Theme.accentEntry(settings.accentColor).k, dir)
                 },
                 action: function() {
                     var ks = Theme.accents.map(function(a) { return a.k })
                     settings.accentColor = page.cycle(ks, Theme.accentEntry(settings.accentColor).k, 1)
                 } })
        r.push({ label: qsTr("Fade watched"), value: function() { return page.onOff(settings.fadeWatched) },
                 detail: qsTr("Dim watched titles and episodes everywhere"),
                 action: function() { settings.fadeWatched = !settings.fadeWatched } })
        r.push({ label: qsTr("Reduce motion"), value: function() { return page.onOff(settings.reduceMotion) },
                 detail: qsTr("Fade instead of sliding, popping and zooming"),
                 action: function() { settings.reduceMotion = !settings.reduceMotion } })
        r.push({ label: qsTr("Hidden titles"), value: function() { return library.revision >= 0 ? String(library.hiddenTitles().length) : "" },
                 detail: qsTr("Titles you hid from the title menu; unhide them here"),
                 action: function() { app.openHidden() } })
        r.push({ label: qsTr("Removed titles"), value: function() { return String(settings.excludedPaths.length) },
                 detail: qsTr("Files and folders removed from the library; put them back here"),
                 action: function() { app.openRemoved() } })
        r.push({ header: true, label: qsTr("Remote & controller") })
        r.push({ label: qsTr("HDMI-CEC TV remote"), value: function() { return page.onOff(settings.cecEnabled) },
                 detail: function() { return cec.status }, action: function() { settings.cecEnabled = !settings.cecEnabled } })
        r.push({ label: qsTr("Text input"), value: function() { return settings.steamKeyboard ? qsTr("Steam keyboard") : qsTr("Built-in keyboard") },
                 detail: qsTr("Which keyboard search and text fields use. Steam keyboard: Steam's own keyboard opens by itself. STEAM + X opens it anytime"),
                 action: function() { settings.steamKeyboard = !settings.steamKeyboard } })
        r.push({ label: qsTr("Controller"), detail: qsTr("Detected controller (information only); button labels in hints follow it"), value: function() { return gamepad.connected ? gamepad.name : qsTr("None") } })

        r.push({ header: true, label: qsTr("About") })
        r.push({ label: "Kinazala", value: function() { return appVersion } })
        return r
    }

    Text {
        id: heading
        // Lined up with the rows' text, not the screen edge: the list is a
        // centred column.
        x: list.x + Theme.px(14)
        y: Theme.px(32)
        text: qsTr("Settings")
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontPage
        font.letterSpacing: Theme.displaySpacing(Theme.fontPage)
        font.weight: Font.Bold
    }

    ListView {
        id: list
        anchors { top: heading.bottom; topMargin: Theme.px(4); bottom: hints.top; bottomMargin: Theme.px(10); horizontalCenter: parent.horizontalCenter }
        width: Math.min(parent.width - Theme.gutter * 2, Theme.px(860))
        clip: true
        focus: true
        spacing: Theme.px(2)
        model: page.rows
        currentIndex: 1
        // The rows are rebuilt when library folders change (type, remove), and
        // a new model resets the ListView to the top: go back to the row the
        // user was on, past headers.
        property int keepIndex: 1
        onModelChanged: Qt.callLater(function() {
            var i = Math.max(0, Math.min(list.keepIndex, list.count - 1))
            while (i > 0 && page.rows[i] && page.rows[i].header) --i
            if (page.rows[i] && page.rows[i].header) i = Math.min(list.count - 1, i + 1)
            list.currentIndex = i
            list.positionViewAtIndex(i, ListView.Contain)
        })

        highlightMoveDuration: 120
        preferredHighlightBegin: height * 0.3
        preferredHighlightEnd: height * 0.7
        highlightRangeMode: ListView.ApplyRange
        delegate: SettingRow {
            width: list.width
            header: modelData.header === true
            label: modelData.label
            // detail and status may be functions so they update live.
            detail: typeof modelData.detail === "function" ? modelData.detail() : (modelData.detail || "")
            status: modelData.status ? modelData.status() : ""
            value: modelData.value ? modelData.value() : ""
            adjustable: modelData.adjustable === true
            current: ListView.isCurrentItem && list.activeFocus
            onClicked: { list.forceActiveFocus(); list.currentIndex = list.keepIndex = index; list.activate() }
            onAdjust: (dir) => { list.forceActiveFocus(); list.currentIndex = list.keepIndex = index; if (page.rows[index].adjust) page.rows[index].adjust(dir) }
        }
        function step(dir) {
            var i = currentIndex + dir
            while (i >= 0 && i < count && page.rows[i].header) i += dir
            if (i >= 0 && i < count) currentIndex = keepIndex = i
        }
        Keys.onUpPressed: step(-1)
        Keys.onDownPressed: step(1)
        Keys.onLeftPressed: { var r = page.rows[currentIndex]; if (r.adjust) r.adjust(-1) }
        Keys.onRightPressed: { var r = page.rows[currentIndex]; if (r.adjust) r.adjust(1) }
        Keys.onReturnPressed: activate()
        function activate() {
            var r = page.rows[currentIndex]
            if (r.action) r.action()
            else if (r.adjust) r.adjust(1)
        }
        Keys.onPressed: (e) => {
            var r = page.rows[currentIndex]
            if (e.key === Qt.Key_F2 && r && r.remove) { r.remove(); e.accepted = true }
        }
    }

    // Rows scroll out under soft edges instead of being cut mid-line.
    Rectangle {
        anchors { left: list.left; right: list.right; top: list.top }
        height: Theme.px(24)
        visible: !list.atYBeginning
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.bg }
            GradientStop { position: 1; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0) }
        }
    }
    Rectangle {
        anchors { left: list.left; right: list.right; bottom: list.bottom }
        height: Theme.px(40)
        visible: !list.atYEnd
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0) }
            GradientStop { position: 1; color: Theme.bg }
        }
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(16) }
        hints: [{ btn: "A", text: qsTr("Change") }, { btn: "◀▶", text: qsTr("Adjust") }, { btn: "X", text: qsTr("Remove") }, { btn: "B", text: qsTr("Back") }]
    }

    // Text editing overlay
    FocusScope {
        id: editor
        anchors.fill: parent
        visible: false
        z: 10
        property string title
        property bool secret: false
        property var callback: null

        function edit(t, value, cb, isSecret) {
            title = t
            secret = isSecret === true
            callback = cb
            ekb.text = value || ""
            visible = true
            ekb.row = 1; ekb.col = 0
            ekb.forceActiveFocus()
        }
        function finish(save) {
            if (save && callback) callback(ekb.text)
            visible = false
            list.forceActiveFocus()
        }

        Rectangle { anchors.fill: parent; color: Theme.scrim }
        MouseArea { anchors.fill: parent }
        Column {
            anchors.centerIn: parent
            spacing: Theme.px(18)
            Text {
                text: editor.title
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
            }
            Rectangle {
                width: ekb.width
                height: Theme.px(52)
                radius: Theme.radius
                color: Theme.surface
                Text {
                    anchors { fill: parent; leftMargin: Theme.px(14); rightMargin: Theme.px(14) }
                    verticalAlignment: Text.AlignVCenter
                    text: editor.secret ? ekb.displayMasked() : ekb.displayText
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontTitle
                    font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
                    elide: Text.ElideLeft
                }
            }
            OnScreenKeyboard {
                id: ekb
                doneLabel: qsTr("Save")
                onDone: editor.finish(true)
            }
            HintBar { hints: [{ btn: "LB", text: qsTr("Delete word"), key: Qt.Key_PageUp }, { btn: "B", text: qsTr("Cancel") }] }
        }
        Keys.onEscapePressed: finish(false)
    }

    Keys.onPressed: (e) => { if (e.key === Qt.Key_Backspace) { keyInjector.tap(Qt.Key_Escape); e.accepted = true } }
    Keys.onEscapePressed: app.back()
}
