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
    readonly property var subFonts: [
        { key: "noto", name: "Noto Sans" }, { key: "inter", name: "Inter" },
        { key: "dejavu", name: "DejaVu Sans" }, { key: "serif", name: qsTr("Serif") },
    ]
    function subFontName() {
        for (var i = 0; i < subFonts.length; ++i) if (subFonts[i].key === settings.subFont) return subFonts[i].name
        return subFonts[0].name
    }
    function cycle(list, value, dir) {
        var i = list.indexOf(value)
        return list[(i + dir + list.length) % list.length]
    }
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
        library.measureCache() // the Storage row's size, measured in the background
        // Re-check on open, e.g. after the network came back.
        if (library.tmdbKeyStatus !== "valid") library.verifyTmdbKey()
        if (opensubs.keyStatus !== "valid") opensubs.verify()
    }

    readonly property var rows: {
        var r = []
        r.push({ header: true, label: qsTr("Library folders"), icon: "grid" })
        var roots = settings.roots
        for (var i = 0; i < roots.length; ++i) {
            (function(idx, root) {
                r.push({ label: root.path.split("/").pop() || root.path, value: function() { return page.kindLabel(root.kind) }, adjustable: true,
                         detail: root.path + "  ·  " + qsTr("X removes it"),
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
        r.push({ label: qsTr("Rescan library"), button: true, value: function() { return library.scanning ? qsTr("Scanning…") : "" },
                 action: function() { library.rescan() } })

        r.push({ header: true, label: qsTr("Metadata"), icon: "image" })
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
        // Artwork and video stills kept on the device. Details and artwork
        // refresh by themselves now and then; clearing just starts over.
        r.push({ label: qsTr("Storage"), value: function() { return library.cacheBytes < 0 ? "…" : Theme.formatSize(library.cacheBytes) },
                 detail: qsTr("Artwork and video stills kept on this device. Updated from TMDB now and then"),
                 action: function() {
                     dialog.open(qsTr("Clear the cache?"), qsTr("Artwork is downloaded again and video stills are taken again, in the background. Your library and progress stay."), [
                         { text: qsTr("Clear cache"), action: function() { library.clearCache(); app.toast(qsTr("Cache cleared")) } },
                         { text: qsTr("Cancel"), action: null } ])
                 } })

        r.push({ header: true, label: qsTr("Playback"), icon: "play" })
        r.push({ label: qsTr("Subtitle languages"), value: function() { return settings.subtitleLanguages || qsTr("Any") },
                 detail: qsTr("Comma separated, in order of preference (e.g. en,uk)"),
                 action: function() { editor.edit(qsTr("Subtitle languages"), settings.subtitleLanguages, function(v) { settings.subtitleLanguages = v.replace(/\s+/g, "") }) } })
        r.push({ label: qsTr("Audio languages"), value: function() { return settings.audioLanguages || qsTr("Original") },
                 action: function() { editor.edit(qsTr("Audio languages"), settings.audioLanguages, function(v) { settings.audioLanguages = v.replace(/\s+/g, "") }) } })
        r.push({ label: qsTr("Autoplay next episode"), toggle: function() { return settings.autoplayNext },
                 action: function() { settings.autoplayNext = !settings.autoplayNext } })
        r.push({ label: qsTr("Skip intros automatically"), toggle: function() { return settings.skipIntro },
                 detail: qsTr("When the file has an intro chapter"),
                 action: function() { settings.skipIntro = !settings.skipIntro } })
        r.push({ label: qsTr("Pause when away"), toggle: function() { return settings.pauseWhenAway },
                 detail: qsTr("Pause while the Steam menu or another app is open, and play on when you're back"),
                 action: function() { settings.pauseWhenAway = !settings.pauseWhenAway } })
        // Subtitles' look (plain-text ones). Size and line height can also be
        // changed while watching, in the Subtitles panel; it's the same setting.
        r.push({ label: qsTr("Subtitle font"), adjustable: true,
                 value: function() { return page.subFontName() },
                 detail: qsTr("For plain subtitles (SRT); styled ones keep their own"),
                 adjust: function(dir) { settings.subFont = page.cycle(page.subFonts.map(function(f) { return f.key }), settings.subFont || "noto", dir) } })
        r.push({ label: qsTr("Subtitle size"), adjustable: true,
                 value: function() { return Math.round(settings.subScale * 100) + "%" },
                 adjust: function(dir) { settings.subScale = Math.round(Math.max(0.5, Math.min(2.5, settings.subScale + dir * 0.1)) * 10) / 10 } })
        r.push({ label: qsTr("Subtitle line height"), adjustable: true,
                 value: function() { return settings.subLeading.toFixed(2) },
                 detail: qsTr("Space between lines, as a multiple of the letter size"),
                 adjust: function(dir) { settings.subLeading = Math.round(Math.max(1.0, Math.min(2.0, settings.subLeading + dir * 0.05)) * 100) / 100 } })
        r.push({ label: qsTr("Volume button"), adjustable: true,
                 value: function() { return settings.volumeButton === "on" ? qsTr("Show") : settings.volumeButton === "off" ? qsTr("Hide") : qsTr("Auto") },
                 detail: qsTr("In the player. Auto: hidden on a TV, where its remote sets the volume"),
                 adjust: function(dir) { settings.volumeButton = page.cycle(["auto", "on", "off"], settings.volumeButton || "auto", dir) } })
        r.push({ label: qsTr("Night mode"), toggle: function() { return settings.nightMode },
                 detail: qsTr("Evens out loud and quiet scenes. The same switch as in the player's Audio menu"),
                 action: function() { settings.nightMode = !settings.nightMode } })

        r.push({ header: true, label: qsTr("Online subtitles"), icon: "subtitles", note: qsTr("From OpenSubtitles.com") })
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

        r.push({ header: true, label: qsTr("Appearance"), icon: "sliders" })
        r.push({ label: qsTr("Title logos"),
                 value: function() { return (page.logoModes.filter(function(m) { return m.k === settings.titleLogos })[0] || page.logoModes[0]).t },
                 detail: qsTr("Show a title's logo instead of its name, when TMDB has one"), adjustable: true,
                 adjust: function(dir) { settings.titleLogos = page.cycle(page.logoModes.map(function(m) { return m.k }), settings.titleLogos, dir) } })
        r.push({ label: qsTr("Accent color"), adjustable: true,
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
        r.push({ label: qsTr("Titles under covers"), toggle: function() { return settings.coverTitles },
                 detail: qsTr("Off shows only the covers in the grids"),
                 action: function() { settings.coverTitles = !settings.coverTitles } })
        r.push({ label: qsTr("Text size"), adjustable: true,
                 value: function() {
                     var k = settings.textSize || "auto"
                     return k === "default" ? qsTr("Default") : k === "large" ? qsTr("Large") : k === "larger" ? qsTr("Larger") : qsTr("Auto")
                 },
                 detail: qsTr("Larger reads better from across a room. Auto: Larger on a TV, Default on the Deck's own screen"),
                 adjust: function(dir) { settings.textSize = page.cycle(["auto", "default", "large", "larger"], settings.textSize || "auto", dir) } })
        r.push({ label: qsTr("TV safe area"), adjustable: true,
                 value: function() { return settings.tvSafeArea === "on" ? qsTr("On") : settings.tvSafeArea === "off" ? qsTr("Off") : qsTr("Auto") },
                 detail: qsTr("Keeps text and buttons clear of the edges, which some TVs cut off. Auto: on when not on the Deck's own screen"),
                 adjust: function(dir) { settings.tvSafeArea = page.cycle(["auto", "on", "off"], settings.tvSafeArea || "auto", dir) } })
        r.push({ label: qsTr("Interface sounds"), toggle: function() { return settings.uiSounds },
                 detail: qsTr("Soft sounds for moving, choosing and notices. In the player only while paused"),
                 action: function() { settings.uiSounds = !settings.uiSounds } })
        r.push({ label: qsTr("Reduce motion"), toggle: function() { return settings.reduceMotion },
                 detail: qsTr("Fade instead of sliding, popping and zooming"),
                 action: function() { settings.reduceMotion = !settings.reduceMotion } })
        r.push({ label: qsTr("Hidden titles"), value: function() { return String(library.hiddenCount) },
                 detail: qsTr("Titles you hid from the title menu; unhide them here"),
                 action: function() { app.openHidden() } })
        r.push({ label: qsTr("Removed titles"), value: function() { return String(settings.excludedPaths.length) },
                 detail: qsTr("Files and folders removed from the library; put them back here"),
                 action: function() { app.openRemoved() } })
        r.push({ header: true, label: qsTr("Remote & controller"), icon: "keyboard" })
        r.push({ label: qsTr("HDMI-CEC TV remote"), toggle: function() { return settings.cecEnabled },
                 detail: function() { return cec.status }, action: function() { settings.cecEnabled = !settings.cecEnabled } })
        r.push({ label: qsTr("Text input"), value: function() { return settings.steamKeyboard ? qsTr("Steam keyboard") : qsTr("Built-in keyboard") },
                 adjustable: true, adjust: function() { settings.steamKeyboard = !settings.steamKeyboard },
                 detail: qsTr("Which keyboard search and text fields use. Steam keyboard: Steam's own keyboard opens by itself. STEAM + X opens it anytime"),
                 action: function() { settings.steamKeyboard = !settings.steamKeyboard } })
        r.push({ label: qsTr("Controller"), detail: qsTr("Detected controller (information only); button labels in hints follow it"), value: function() { return gamepad.connected ? gamepad.name : qsTr("None") } })

        r.push({ header: true, label: qsTr("About"), icon: "more" })
        r.push({ label: "Kinazala", value: function() { return appVersion } })
        return r
    }

    // Sections, as in Plasma's System Settings: a category list on the left,
    // the chosen one's settings on the right as a centred form (labels
    // right-aligned, controls left-aligned, meeting in the middle).
    readonly property var sections: {
        var out = [], cur = null
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i].header) { cur = { title: rows[i].label, icon: rows[i].icon, note: rows[i].note || "", rows: [] }; out.push(cur) }
            else if (cur) cur.rows.push(rows[i])
        }
        return out
    }
    property int section: 0
    readonly property var current: sections[Math.min(section, sections.length - 1)] || ({ title: "", rows: [] })
    function goSection(i) {
        if (i < 0 || i >= sections.length || i === section) return
        section = i
        rowList.currentIndex = rowList.keepIndex = 0
        rowList.positionViewAtBeginning()
    }

    // --- Categories ---------------------------------------------------------
    Item {
        id: sidebar
        width: Theme.px(300)
        anchors { top: parent.top; bottom: hints.top; left: parent.left }

        Text {
            id: heading
            x: Theme.gutter
            y: Theme.edgeTop
            text: qsTr("Settings")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontPage
            font.letterSpacing: Theme.displaySpacing(Theme.fontPage)
            font.weight: Font.Bold
        }
        ListView {
            id: nav
            anchors { top: heading.bottom; topMargin: Theme.px(22); left: parent.left; leftMargin: Theme.gutter - Theme.px(14)
                      right: parent.right; rightMargin: Theme.px(16); bottom: parent.bottom }
            interactive: false
            spacing: Theme.px(2)
            model: page.sections
            currentIndex: page.section
            delegate: Rectangle {
                id: navRow
                readonly property bool sel: index === page.section
                readonly property bool lit: sel && nav.activeFocus
                width: nav.width
                height: Theme.px(46)
                radius: Theme.radius
                color: lit ? Theme.text : sel ? Theme.fillSelected : navMouse.containsMouse && app.hoverAt(navMouse) ? Theme.fillSubtle : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.anim } }
                Row {
                    anchors { left: parent.left; leftMargin: Theme.px(14); verticalCenter: parent.verticalCenter }
                    spacing: Theme.px(12)
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: modelData.icon
                        size: Theme.px(20)
                        color: navRow.lit ? Theme.bg : navRow.sel ? Theme.text : Theme.textDim
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.title
                        color: navRow.lit ? Theme.bg : navRow.sel ? Theme.text : Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontBody
                        font.weight: navRow.sel ? Font.DemiBold : Font.Normal
                    }
                }
                MouseArea {
                    id: navMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { page.goSection(index); rowList.forceActiveFocus() }
                }
            }
            focus: true
            Keys.onUpPressed: page.goSection(page.section - 1)
            Keys.onDownPressed: page.goSection(page.section + 1)
            Keys.onRightPressed: rowList.forceActiveFocus()
            Keys.onReturnPressed: rowList.forceActiveFocus()
            Keys.onEnterPressed: rowList.forceActiveFocus()
        }
        // The divider between the two panes.
        Rectangle {
            anchors { right: parent.right; top: nav.top; bottom: parent.bottom }
            width: 1
            color: Theme.hairline
        }
    }

    // --- The chosen section, as a form ---------------------------------------
    Item {
        id: pane
        anchors { left: sidebar.right; right: parent.right; top: parent.top; bottom: hints.top }
        // Labels end, and controls start, at this line.
        readonly property real formWidth: Math.min(width - Theme.px(80), Theme.px(860))
        readonly property real labelWidth: Math.round(formWidth * 0.4)

        Column {
            id: paneHead
            x: (pane.width - pane.formWidth) / 2
            y: Theme.edgeTop + Theme.px(8)
            spacing: Theme.px(2)
            Text {
                text: page.current.title
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontTitle
                font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
                font.weight: Font.Bold
            }
            Text {
                visible: text !== ""
                text: page.current.note || ""
                color: Theme.textFaint
                font.family: Theme.font
                font.pixelSize: Theme.fontSmall
            }
        }

        ListView {
            id: rowList
            x: (pane.width - pane.formWidth) / 2
            width: pane.formWidth
            anchors { top: paneHead.bottom; topMargin: Theme.px(18); bottom: parent.bottom; bottomMargin: Theme.px(10) }
            clip: true
            model: page.current.rows
            highlightMoveDuration: 120
            preferredHighlightBegin: height * 0.3
            preferredHighlightEnd: height * 0.7
            highlightRangeMode: ListView.ApplyRange
            // The rows are rebuilt when library folders change (type, remove), and
            // a new model resets the list to the top: go back to the row the
            // user was on.
            property int keepIndex: 0
            onModelChanged: Qt.callLater(function() {
                rowList.currentIndex = Math.max(0, Math.min(rowList.keepIndex, rowList.count - 1))
                rowList.positionViewAtIndex(rowList.currentIndex, ListView.Contain)
            })

            delegate: Rectangle {
                id: formRow
                required property var modelData
                required property int index
                readonly property var r: modelData
                readonly property bool cur: ListView.isCurrentItem && rowList.activeFocus
                readonly property bool isToggle: r.toggle !== undefined
                readonly property bool on: isToggle && r.toggle()
                // Only the row being changed: rows refreshing or the list
                // moving past them stay quiet.
                onOnChanged: if (cur) sounds.play(on ? "toggle-on" : "toggle-off")
                onValueChanged: if (cur && r.adjustable) sounds.play("adjust")
                readonly property string value: r.value ? r.value() : ""
                readonly property string detail: typeof r.detail === "function" ? r.detail() : (r.detail || "")
                readonly property string status: r.status ? r.status() : ""
                // A plain action ("Add folder…", "Rescan library"): a button in
                // the control column, no label, as Plasma does.
                readonly property bool isButton: r.button === true || (!isToggle && !r.adjustable && !r.value && !!r.action)
                readonly property color ink: cur ? Theme.bg : Theme.text
                readonly property color soft: cur ? Qt.rgba(0, 0, 0, 0.6) : Theme.textDim
                width: rowList.width
                height: Math.max(Theme.px(52), control.height + Theme.px(20))
                radius: Theme.radius
                color: cur ? Theme.text : rowMouse.pressed ? Theme.fillSelected : rowMouse.containsMouse && app.hoverAt(rowMouse) ? Theme.fillSubtle : "transparent"

                // Divider under each row (not under the highlighted one).
                Rectangle {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: Theme.px(12); rightMargin: Theme.px(12) }
                    height: 1
                    color: Theme.hairline
                    visible: !formRow.cur && formRow.index < rowList.count - 1
                }

                Text {
                    // Right-aligned against the centre line, level with the control.
                    x: 0
                    width: pane.labelWidth - Theme.px(16)
                    y: control.y + controlLine.y + (controlLine.height - height) / 2
                    visible: !formRow.isButton
                    horizontalAlignment: Text.AlignRight
                    text: formRow.r.label
                    color: formRow.ink
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                    elide: Text.ElideMiddle
                }

                Column {
                    id: control
                    x: pane.labelWidth
                    width: parent.width - x - Theme.px(14)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.px(4)

                    Item {
                        id: controlLine
                        width: parent.width
                        height: Theme.px(32)

                        // On/off: a switch.
                        Rectangle {
                            visible: formRow.isToggle
                            anchors.verticalCenter: parent.verticalCenter
                            width: Theme.px(46); height: Theme.px(26); radius: height / 2
                            color: formRow.on ? Theme.accent : formRow.cur ? Qt.rgba(0, 0, 0, 0.18) : Theme.track
                            Behavior on color { ColorAnimation { duration: Theme.anim } }
                            Rectangle {
                                width: Theme.px(20); height: width; radius: width / 2
                                anchors.verticalCenter: parent.verticalCenter
                                x: formRow.on ? parent.width - width - Theme.px(3) : Theme.px(3)
                                Behavior on x { NumberAnimation { duration: Theme.move(140); easing.type: Easing.OutCubic } }
                                color: "white"
                            }
                        }

                        // A choice: ◀ value ▶.
                        Row {
                            visible: formRow.r.adjustable === true
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.px(12)
                            Text { text: "◀"; color: formRow.cur ? formRow.ink : Theme.textFaint; font.pixelSize: Theme.fontSmall; anchors.verticalCenter: parent.verticalCenter
                                   MouseArea { anchors { fill: parent; margins: -Theme.px(10) } onClicked: { rowList.select(formRow.index); formRow.r.adjust(-1) } } }
                            Text { text: formRow.value; color: formRow.ink; font.family: Theme.font; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold
                                   anchors.verticalCenter: parent.verticalCenter }
                            Text { text: "▶"; color: formRow.cur ? formRow.ink : Theme.textFaint; font.pixelSize: Theme.fontSmall; anchors.verticalCenter: parent.verticalCenter
                                   MouseArea { anchors { fill: parent; margins: -Theme.px(10) } onClicked: { rowList.select(formRow.index); formRow.r.adjust(1) } } }
                        }

                        // A value that opens an editor or a page: value ›.
                        Row {
                            visible: !formRow.isToggle && !formRow.r.adjustable && !formRow.isButton
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.px(8)
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: formRow.status === "valid" || formRow.status === "invalid" || formRow.status === "offline"
                                text: formRow.status === "valid" ? "✓" : "✕"
                                color: formRow.status === "valid" ? Theme.good : Theme.danger
                                font.pixelSize: Theme.fontBody
                                font.bold: true
                            }
                            Text { text: formRow.value; color: formRow.ink; font.family: Theme.font; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold
                                   anchors.verticalCenter: parent.verticalCenter }
                            Text { visible: !!formRow.r.action; text: "›"; color: formRow.soft; font.pixelSize: Theme.fontTitle; anchors.verticalCenter: parent.verticalCenter
                                   anchors.verticalCenterOffset: -Theme.px(2) }
                        }

                        // A plain action: a button.
                        Rectangle {
                            visible: formRow.isButton
                            anchors.verticalCenter: parent.verticalCenter
                            width: buttonText.implicitWidth + Theme.px(32)
                            height: Theme.px(34)
                            radius: height / 2
                            color: formRow.cur ? Qt.rgba(0, 0, 0, 0.08) : Theme.fillControl
                            Text {
                                id: buttonText
                                anchors.centerIn: parent
                                // A button's own value replaces its label while it runs ("Scanning…").
                                text: formRow.value || formRow.r.label
                                color: formRow.ink
                                font.family: Theme.font
                                font.pixelSize: Theme.fontBody
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                    // What it does, under the control (Plasma puts help there).
                    Text {
                        width: parent.width
                        visible: text !== ""
                        text: formRow.detail
                        color: formRow.cur ? Qt.rgba(0, 0, 0, 0.6) : Theme.textFaint
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSmall
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    z: -1
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { rowList.select(formRow.index); rowList.activate() }
                }
            }

            function select(i) { forceActiveFocus(); currentIndex = keepIndex = i }
            function activate() {
                var r = page.current.rows[currentIndex]
                if (!r) return
                if (r.action) r.action()
                else if (r.adjust) r.adjust(1)
            }
            Keys.onUpPressed: if (currentIndex > 0) currentIndex = keepIndex = currentIndex - 1
            Keys.onDownPressed: if (currentIndex < count - 1) currentIndex = keepIndex = currentIndex + 1
            // ◀ changes a choice; anywhere else it goes back to the categories.
            Keys.onLeftPressed: { var r = page.current.rows[currentIndex]; if (r && r.adjust) r.adjust(-1); else nav.forceActiveFocus() }
            Keys.onRightPressed: { var r = page.current.rows[currentIndex]; if (r && r.adjust) r.adjust(1) }
            Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) activate() }
            Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) activate() }
            Keys.onEscapePressed: nav.forceActiveFocus()
            Keys.onPressed: (e) => {
                var r = page.current.rows[currentIndex]
                if (e.key === Qt.Key_F2 && r && r.remove) { r.remove(); e.accepted = true }
            }
        }
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(16) }
        hints: nav.activeFocus
               ? [{ btn: "A", text: qsTr("Open") }, { btn: "LB", text: qsTr("Previous") }, { btn: "RB", text: qsTr("Next") }, { btn: "B", text: qsTr("Back") }]
               : [{ btn: "A", text: qsTr("Change") }, { btn: "◀▶", text: qsTr("Adjust") }, { btn: "X", text: qsTr("Remove") }, { btn: "B", text: qsTr("Categories") }]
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
            rowList.forceActiveFocus()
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

    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Backspace) { keyInjector.tap(Qt.Key_Escape); e.accepted = true }
        // L1 / R1: the previous / next category, from either pane.
        else if (e.key === Qt.Key_PageUp || e.key === Qt.Key_PageDown) {
            page.goSection(page.section + (e.key === Qt.Key_PageUp ? -1 : 1))
            e.accepted = true
        }
    }
    Keys.onEscapePressed: app.back()
}
