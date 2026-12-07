pragma ComponentBehavior: Bound
import QtQuick

// First-run setup: one question a screen. How you watch, the library folders, the TMDB key (sent from a phone with a
// QR code, or typed), an optional OpenSubtitles key, and a last screen. It opens on a fresh install and from
// Settings, About ("Run setup again"); run again it starts from what is set and never removes a folder or a key.
// The name of the app is not in it. See docs/superpowers/specs/2026-12-06-first-run-setup-design.md.
Modal {
    id: root
    z: 800
    accessibleName: qsTr("Set up")
    cardWidth: Math.max(Theme.px(920), ekb.width + 2 * inset)
    cardHeight: col.implicitHeight + 2 * inset
    onDismissed: back()
    onShownChanged: if (!shown) phoneEntry.stop()
    // At startup the page below takes the focus after this opens, so it is given again once the dialog is up.
    onOpened: focusStep()

    readonly property var steps: ["welcome", "distance", "folders", "tmdb", "subs", "done"]
    property int step: 0
    readonly property string name: steps[step]
    property string distance: "close"
    property var picked: ({})              // path -> true, the suggested folders ticked
    property var places: []                // suggested folders not in the library yet: {name, path, icon}
    property bool typing: false            // TMDB step: typing the key instead of waiting for the phone
    property Item returnFocus: null
    readonly property bool keyOk: library.tmdbKeyStatus === "valid"
    readonly property int pickedCount: Object.keys(picked).length
    property bool replacing: false         // a key is set and the screen asks for another
    readonly property bool haveOs: settings.osApiKey !== ""
    readonly property bool needKey: name === "tmdb" ? !keyOk || replacing : name === "subs" ? !haveOs || replacing : false
    readonly property bool entryShown: (name === "tmdb" || name === "subs") && typing
    // Where Up goes from the buttons at the bottom: the last control of the step.
    readonly property Item upTarget: name === "distance" ? distRep.itemAt(Math.max(0, distances.findIndex(function(d) { return d.k === distance })))
        : name === "folders" ? (browsing ? browseList : browseBtn)
        : entryShown ? (ekb.shown ? ekb : efield.button)
        : name === "tmdb" ? (tmdbPhone.visible ? tmdbPhone.typeButton : typeBtnB.visible ? typeBtnB : phoneBtn.visible ? phoneBtn : tmdbOk.visible ? tmdbOk.changeButton : null)
        : name === "subs" ? (osPhone.visible ? osPhone.typeButton : typeBtnS.visible ? typeBtnS : phoneBtnS.visible ? phoneBtnS : osOk.visible ? osOk.changeButton : null) : null
    function wanted() { return name === "subs" ? "os" : "tmdb" }
    function typeIt() { phoneEntry.stop(); ekb.text = ""; typing = true; Qt.callLater(focusStep) }
    function usePhone() { typing = false; if (!phoneEntry.start(wanted())) typing = true; Qt.callLater(focusStep) }
    function replaceKey() { replacing = true; oldKey = name === "tmdb" ? settings.tmdbKey : ""; keptOld = false; usePhone() }
    property string oldKey: ""             // the TMDB key that worked before "Use a different key": back if the new one is refused
    property bool keptOld: false           // it came back, so say why
    // Continue needs: some folder (ticked now or already in the library) and a working key.
    readonly property bool canGo: name === "tmdb" ? keyOk || (library.tmdbKeyStatus !== "invalid" && library.tmdbKeyStatus !== "checking" && settings.tmdbKey !== "") || (typing && ekb.text.trim() !== "") : name === "folders" ? pickedCount > 0 || settings.roots.length > 0 : true
    readonly property string detectedDistance: displayInfo.detectedTv ? "couch" : "close"
    readonly property var distances: [
        { k: "close", icon: "gamepad", t: qsTr("Handheld"), d: qsTr("Steam Deck or similar. Compact layout, controller hints.") },
        { k: "couch", icon: "tv", t: qsTr("TV"), d: qsTr("Couch and controller. Larger text and more space.") },
        { k: "desk", icon: "desktop", t: qsTr("Desktop"), d: qsTr("Mouse and keyboard. Windowed, with pointer hints.") }]

    function folderCount(n) { return n === 1 ? qsTr("1 folder") : qsTr("%1 folders").arg(n) }
    function hasRoot(p) {
        const r = settings.roots
        for (let i = 0; i < r.length; ++i) if (r[i].path === p) return true
        return false
    }
    function open() {
        returnFocus = parent.Window.activeFocusItem
        step = 0
        typing = false
        picked = ({})
        extra = ({})
        replacing = false
        browsing = false
        distance = settings.display === "auto" ? detectedDistance : settings.display
        places = library.quickLocations().filter(function(q) { return !hasRoot(q.path) })
        ekb.text = ""
        shown = true
        arrive()
    }
    function close() {
        shown = false
        settings.setupDone = true
        if (returnFocus && returnFocus.visible) returnFocus.forceActiveFocus()
        else app.focusPage()
    }
    function toggle(path) {
        const p = Object.assign({}, picked)
        if (p[path]) delete p[path]
        else p[path] = true
        picked = p
    }
    // The step's effects happen when you move on from it, so Back leaves nothing half done.
    function leave() {
        if (name === "distance") settings.display = distance === detectedDistance && settings.display === "auto" ? "auto" : distance
        else if (name === "folders") { const live = library.quickLocations().map(function(q) { return q.path }); for (const p of Object.keys(picked)) if (live.indexOf(p) >= 0 || extra[p]) settings.addRoot(p, "auto") }
        else if (name === "tmdb") phoneEntry.stop()
        else if (name === "subs") { phoneEntry.stop(); if (typing && ekb.text.trim() !== "") settings.osApiKey = ekb.text.trim() }
    }
    function next() {
        if (!canGo) return
        if (name === "done") { close(); return }
        leave()
        step += 1
        arrive()
    }
    function skipSetup() {
        app.confirm(qsTr("Skip setup?"), qsTr("You can run it again from Settings, under About."),
                    [{ text: qsTr("Skip setup"), danger: true, action: function() { root.close() } },
                     { text: qsTr("Keep going"), action: null }], null, { plain: true })
    }
    function back() {
        if (browsing) { browseBack(); return }
        if (step === 0) { skipSetup(); return }
        if (name === "tmdb" || name === "subs") phoneEntry.stop()
        step -= 1
        arrive()
    }
    function arrive() {
        replacing = false
        oldKey = ""
        keptOld = false
        if (name === "tmdb" || name === "subs") {
            typing = false
            ekb.text = ""
            if (needKey && !phoneEntry.start(wanted())) typing = true
        }
        Qt.callLater(focusStep)
    }
    function focusStep() {
        if (name === "distance") { const c = distRep.itemAt(Math.max(0, distances.findIndex(function(d) { return d.k === distance }))); c.forceActiveFocus() }
        else if (name === "folders" && browsing) browseList.forceActiveFocus()
        else if (name === "folders" && placesRep.count > 0) placesRep.itemAt(0).forceActiveFocus()
        else if (name === "folders") browseBtn.forceActiveFocus()
        else if (entryShown) { ekb.row = 1; ekb.col = 0; ekb.forceActiveFocus() }
        else if (name === "tmdb" && tmdbPhone.visible) tmdbPhone.typeButton.forceActiveFocus()
        else if (name === "tmdb" && typeBtnB.visible) typeBtnB.forceActiveFocus()
        else if (name === "subs" && osPhone.visible) osPhone.typeButton.forceActiveFocus()
        else if (name === "subs" && typeBtnS.visible) typeBtnS.forceActiveFocus()
        else nextBtn.forceActiveFocus()
    }
    onKeyOkChanged: if (shown && name === "tmdb") Qt.callLater(focusStep)
    // Browsing for another folder happens in this dialog, on the same list as the library folder page.
    property bool browsing: false
    property string browsePath: ""
    property var extra: ({})               // folders chosen by browsing: they exist, so Continue adds them
    readonly property var browseEntries: {
        const out = []
        if (browsePath === "") {
            const q = library.quickLocations()
            for (let i = 0; i < q.length; ++i) out.push({ kind: "dir", icon: q[i].icon, name: q[i].name, path: q[i].path, detail: q[i].path })
            return out
        }
        out.push({ kind: "use", icon: "check", name: qsTr("Add this folder"), path: browsePath })
        if (browsePath !== "/") out.push({ kind: "up", icon: "arrowUp", name: qsTr("Up one level"), path: browsePath.substring(0, browsePath.lastIndexOf("/")) || "/" })
        const d = library.listDirs(browsePath)
        for (let j = 0; j < d.length; ++j) out.push({ kind: "dir", icon: "folder", name: d[j].name, path: d[j].path })
        return out
    }
    function browse() { browsePath = ""; browsing = true; Qt.callLater(focusStep) }
    function browseBack() {
        if (browsePath === "") browsing = false
        else browsePath = browsePath === "/" ? "" : browsePath.substring(0, browsePath.lastIndexOf("/")) || "/"
        Qt.callLater(focusStep)
    }
    function browseOpen(e) {
        if (e.kind !== "use") { browsePath = e.path; browseList.currentIndex = 0; return }
        if (!hasRoot(e.path)) {
            if (!places.some(function(q) { return q.path === e.path })) places = places.concat([{ name: e.path.split("/").pop() || e.path, path: e.path, icon: "folder" }])
            const x = Object.assign({}, extra); x[e.path] = true; extra = x
            const p = Object.assign({}, picked); p[e.path] = true; picked = p
        }
        browsing = false
        Qt.callLater(focusStep)
    }

    Connections {
        target: phoneEntry
        function onReceived(tmdb, os) {
            if (!root.shown) return
            if (os) { settings.osApiKey = os; if (root.name === "subs") root.replacing = false }
            if (tmdb) { settings.tmdbKey = tmdb; if (root.name === "tmdb") root.replacing = false }
            // What this screen asked for did not come: the page has closed, so offer a fresh code.
            else if (root.name === "tmdb" && root.needKey) phoneEntry.start("tmdb")
            else if (root.name === "subs" && !os && root.needKey) phoneEntry.start("os")
            if (root.shown) Qt.callLater(root.focusStep)
        }
    }

    // A key the phone sent was refused (or could not be checked): the page has closed, so offer a fresh code to try again.
    Connections {
        target: library
        function onTmdbKeyStatusChanged() {
            const st = library.tmdbKeyStatus
            if (root.shown && st === "invalid" && root.oldKey !== "" && settings.tmdbKey !== root.oldKey) {
                settings.tmdbKey = root.oldKey
                root.keptOld = true
                return
            }
            if (root.shown && root.name === "tmdb" && !root.typing && !phoneEntry.listening && (st === "invalid" || st === "offline"))
                phoneEntry.start("tmdb")
        }
    }

    component Title: Text {
        width: parent.width
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fs(36, 0.5)
        font.letterSpacing: Theme.displaySpacing(Theme.fs(36, 0.5))
        font.weight: Font.Bold
        wrapMode: Text.Wrap
    }
    component Body: Text {
        width: Math.min(parent.width, Theme.px(720))   // about 75 characters a line
        color: Theme.textDim
        font.family: Theme.font
        font.pixelSize: Theme.fs(19)
        lineHeight: 1.3                                 // light text on dark wants a little more air
        wrapMode: Text.Wrap
    }

    Column {
        id: col
        x: root.inset
        y: root.inset
        width: parent.width - 2 * root.inset
        spacing: root.section

        // Progress: the four questions (not the welcome and the last screen).
        Row {
            visible: root.step >= 1 && root.step <= 4
            spacing: Theme.pad(8)
            Repeater {
                model: 4
                Rectangle {
                    required property int index
                    width: index + 1 === root.step ? Theme.even(Theme.px(36)) : Theme.even(Theme.px(12))
                    height: Theme.even(Theme.px(12))
                    radius: height / 2
                    color: index + 1 <= root.step ? Theme.accent : Theme.track
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Step %1 of 4").arg(root.step)
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
            }
        }

        // 0 Welcome
        Column {
            visible: root.name === "welcome"
            width: parent.width
            spacing: Theme.gap(14)
            Text {
                text: qsTr("Welcome").toUpperCase()
                color: Theme.accent
                font.family: Theme.font
                font.pixelSize: Theme.fontBody
                font.weight: Font.DemiBold
                font.letterSpacing: Theme.px(3)
            }
            Title { text: qsTr("Let's set up your library") }
            Body { text: qsTr("Four quick questions: where you watch, where your films are, and keys so we can fetch posters and subtitles. About two minutes. Everything can be changed later in Settings.") }
        }

        // 1 How you watch
        Column {
            visible: root.name === "distance"
            width: parent.width
            spacing: Theme.gap(12)
            Title { text: qsTr("Where will you watch?") }
            Body { text: qsTr("This sets the text size and the button hints. We guessed from this screen.") }
            Row {
                id: distRow
                spacing: Theme.gap(12)
                Repeater {
                    id: distRep
                    model: root.distances
                    Rectangle {
                        id: card
                        required property var modelData
                        required property int index
                        readonly property bool on: root.distance === modelData.k
                        readonly property bool lit: on || activeFocus
                        readonly property bool hov: cardMouse.containsMouse && app.hoverAt(card)
                        width: Math.floor((distRow.parent.width - 2 * distRow.spacing) / 3)
                        height: Theme.even(Math.max(Theme.px(210), cardCol.implicitHeight + tagBox.height + 3 * Theme.pad(16)))
                        radius: Theme.px(16)
                        // The chosen card is plain white with dark text, as a focused primary button is: no tinted fill.
                        color: lit ? Theme.text : hov ? Theme.fillStrong : Theme.fillSelected
                        activeFocusOnTab: true
                        onActiveFocusChanged: if (activeFocus) root.distance = modelData.k
                        function pick() { root.distance = modelData.k }
                        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) pick() }
                        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) pick() }
                        KeyNavigation.left: index > 0 ? distRep.itemAt(index - 1) : null
                        KeyNavigation.right: index < 2 ? distRep.itemAt(index + 1) : null
                        KeyNavigation.down: nextBtn
                        MouseArea { id: cardMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { card.forceActiveFocus(); card.pick() } }
                        Column {
                            id: cardCol
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.pad(16) }
                            spacing: Theme.gap(8)
                            Icon { name: card.modelData.icon; size: Theme.even(Theme.px(32)); color: card.lit ? Theme.accentInk : Theme.text }
                            Text {
                                width: parent.width
                                text: card.modelData.t
                                color: card.lit ? Theme.accentInk : Theme.text
                                font.family: Theme.font
                                font.pixelSize: Theme.fontBody
                                font.weight: Font.DemiBold
                            }
                            Text {
                                width: parent.width
                                text: card.modelData.d
                                wrapMode: Text.WordWrap
                                color: card.lit ? Qt.rgba(Theme.accentInk.r, Theme.accentInk.g, Theme.accentInk.b, 0.75) : Theme.textDim
                                font.family: Theme.font
                                font.pixelSize: Theme.fontCaption
                            }
                        }
                        Rectangle {
                            id: tagBox
                            visible: card.modelData.k === root.detectedDistance
                            anchors { left: parent.left; bottom: parent.bottom; margins: Theme.pad(16) }
                            width: tag.implicitWidth + Theme.pad(20)
                            height: tag.implicitHeight + Theme.pad(8)
                            radius: height / 2
                            color: Theme.accent
                            Text {
                                id: tag
                                anchors.centerIn: parent
                                text: qsTr("Detected")
                                color: Theme.accentText
                                font.family: Theme.font
                                font.pixelSize: Theme.fontCaption
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }
        }

        // 2 Folders
        Column {
            visible: root.name === "folders"
            width: parent.width
            spacing: Theme.gap(10)
            Title { text: root.browsing ? qsTr("Add a folder") : qsTr("Where are your films and shows?") }
            Body {
                text: root.browsing ? (root.browsePath === "" ? qsTr("Choose a place to look in.") : root.browsePath)
                    : settings.roots.length > 0 ? qsTr("%1 already in your library. Tick more to add.").arg(root.folderCount(settings.roots.length))
                    : qsTr("Tick the folders to add. You can add more later in Settings.")
                elide: Text.ElideMiddle
                maximumLineCount: 1
            }
            Column {
                visible: !root.browsing
                width: parent.width
                spacing: Theme.pad(6)
                Repeater {
                    id: placesRep
                    model: root.places
                    Rectangle {
                        id: prow
                        required property var modelData
                        required property int index
                        readonly property bool on: !!root.picked[modelData.path]
                        readonly property bool hov: rowMouse.containsMouse && app.hoverAt(prow)
                        width: parent.width
                        height: Theme.even(Theme.px(64))
                        radius: Theme.px(14)
                        color: activeFocus ? Theme.text : hov ? Theme.fillStrong : Theme.fillSelected
                        activeFocusOnTab: true
                        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) root.toggle(modelData.path) }
                        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) root.toggle(modelData.path) }
                        KeyNavigation.up: index > 0 ? placesRep.itemAt(index - 1) : null
                        KeyNavigation.down: index < placesRep.count - 1 ? placesRep.itemAt(index + 1) : browseBtn
                        MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { prow.forceActiveFocus(); root.toggle(prow.modelData.path) } }
                        Rectangle {
                            id: box
                            anchors { left: parent.left; leftMargin: Theme.pad(18); verticalCenter: parent.verticalCenter }
                            width: Theme.even(Theme.px(28)); height: width; radius: Theme.px(8)
                            color: prow.on ? Theme.accent : "transparent"
                            border.width: Theme.even(Theme.px(2)); border.color: prow.on ? Theme.accent : prow.activeFocus ? Theme.accentInk : Theme.textFaint
                            Icon { anchors.centerIn: parent; visible: prow.on; name: "check"; size: Theme.even(Theme.px(20)); color: Theme.accentInk; stroke: 3 }
                        }
                        Text {
                            anchors { left: box.right; leftMargin: Theme.pad(16); right: pathText.left; rightMargin: Theme.pad(16); verticalCenter: parent.verticalCenter }
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: prow.modelData.name
                            color: prow.activeFocus ? Theme.accentInk : Theme.text
                            font.family: Theme.font
                            font.pixelSize: Theme.fontBody
                            font.weight: Font.DemiBold
                        }
                        Text {
                            id: pathText
                            anchors { right: parent.right; rightMargin: Theme.pad(18); verticalCenter: parent.verticalCenter }
                            textFormat: Text.PlainText
                            width: Math.min(implicitWidth, parent.width * 0.55)
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideMiddle
                            text: prow.modelData.path
                            color: prow.activeFocus ? Qt.rgba(Theme.accentInk.r, Theme.accentInk.g, Theme.accentInk.b, 0.75) : Theme.textDim
                            font.family: Theme.font
                            font.pixelSize: Theme.fontCaption
                        }
                    }
                }
                Button {
                    id: browseBtn
                    text: qsTr("Browse")
                    icon.name: "folder"
                    onActivated: root.browse()
                    KeyNavigation.up: placesRep.count > 0 ? placesRep.itemAt(placesRep.count - 1) : null
                    KeyNavigation.down: nextBtn
                }
            }
            ListView {
                id: browseList
                visible: root.browsing
                width: parent.width
                height: Theme.even(Theme.px(300))
                clip: true
                spacing: Theme.pad(2)
                model: root.browseEntries
                highlightMoveDuration: 100
                KeyNavigation.down: nextBtn
                Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat && root.browseEntries[currentIndex]) root.browseOpen(root.browseEntries[currentIndex]) }
                Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat && root.browseEntries[currentIndex]) root.browseOpen(root.browseEntries[currentIndex]) }
                delegate: Rectangle {
                    id: brow
                    required property var modelData
                    required property int index
                    readonly property bool current: ListView.isCurrentItem && browseList.activeFocus
                    width: browseList.width
                    height: Theme.controlH + Theme.pad(4)
                    radius: Theme.radius
                    color: current ? Theme.text : bMouse.containsMouse && app.hoverAt(brow) ? Theme.fillRowHover : "transparent"
                    MouseArea { id: bMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { browseList.forceActiveFocus(); browseList.currentIndex = brow.index; root.browseOpen(brow.modelData) } }
                    Icon {
                        id: bglyph
                        x: Theme.pad(14); anchors.verticalCenter: parent.verticalCenter
                        name: brow.modelData.icon; size: Theme.px(24)
                        color: brow.current ? Theme.accentInk : brow.modelData.kind === "use" ? Theme.accent : Theme.textDim
                    }
                    Text {
                        anchors { left: bglyph.right; leftMargin: Theme.pad(14); right: parent.right; rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
                        text: brow.modelData.name
                        textFormat: Text.PlainText
                        color: brow.current ? Theme.accentInk : brow.modelData.kind === "use" ? Theme.accent : Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontBody
                        elide: Text.ElideMiddle
                    }
                }
            }
        }

        // 3 TMDB key
        Column {
            visible: root.name === "tmdb"
            width: parent.width
            spacing: Theme.gap(12)
            Title { text: qsTr("Add your TMDB key") }
            Body { text: qsTr("It fetches posters, descriptions and cast. Without it your films show as plain file names.") }

            KeyPanel {
                id: tmdbOk
                visible: root.keyOk && !root.replacing
                label: qsTr("Key works")
                secret: settings.tmdbKey
                onChange: root.replaceKey()
                below: nextBtn
            }
            PhonePanel {
                id: tmdbPhone
                visible: root.name === "tmdb" && root.needKey && !root.typing && phoneEntry.listening
                site: "themoviedb.org"
                below: nextBtn
                onTypeIt: root.typeIt()
            }

            Body { visible: root.keptOld && root.keyOk && !root.replacing; color: Theme.danger; text: qsTr("TMDB didn't accept the new key, so the one that works is kept.") }
            // How the last check went.
            Body {
                visible: root.needKey && !root.keyOk && settings.tmdbKey !== "" && library.tmdbKeyStatus !== "none"
                color: library.tmdbKeyStatus === "invalid" ? Theme.danger : Theme.textDim
                text: library.tmdbKeyStatus === "checking" ? qsTr("Checking…")
                    : library.tmdbKeyStatus === "invalid" ? qsTr("TMDB didn't accept this key. Check it and try again.")
                    : qsTr("Couldn't check. You're offline. Connect and try again.")
            }
            Body { visible: root.needKey && root.typing; text: qsTr("No key yet? It is free: sign in at themoviedb.org, then Settings, then API.") }
            Row {
                spacing: Theme.pad(10)
                Button {
                    id: typeBtnB
                    visible: root.needKey && !root.typing && !phoneEntry.listening
                    text: qsTr("Type it here instead")
                    onActivated: root.typeIt()
                    KeyNavigation.right: phoneBtn
                    KeyNavigation.down: nextBtn
                }
                Button {
                    id: phoneBtn
                    visible: root.needKey && !phoneEntry.listening
                    text: qsTr("Use my phone")
                    KeyNavigation.left: typeBtnB
                    KeyNavigation.down: efield.button
                    onActivated: root.usePhone()
                }
            }
        }

        // 4 OpenSubtitles key: optional, the same ways in.
        Column {
            visible: root.name === "subs"
            width: parent.width
            spacing: Theme.gap(12)
            Row {
                spacing: Theme.pad(14)
                Title { id: subsTitle; width: implicitWidth; text: qsTr("Subtitles from OpenSubtitles") }
                Rectangle {
                    anchors.verticalCenter: subsTitle.verticalCenter
                    width: optTag.implicitWidth + Theme.pad(20); height: optTag.implicitHeight + Theme.pad(8); radius: height / 2
                    color: "transparent"; border.width: Theme.even(Theme.px(2)); border.color: Theme.hairline
                    Text { id: optTag; anchors.centerIn: parent; text: qsTr("Optional"); color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.fontCaption; font.weight: Font.DemiBold }
                }
            }
            Body { text: qsTr("Lets you search and download subtitles while a film plays. The key is free at opensubtitles.com, under API consumers. Skip it and you can still use subtitle files next to the video.") }
            KeyPanel {
                id: osOk
                visible: root.haveOs && !root.replacing
                label: qsTr("Key saved")
                secret: settings.osApiKey
                onChange: root.replaceKey()
                below: nextBtn
            }
            PhonePanel {
                id: osPhone
                visible: root.name === "subs" && root.needKey && !root.typing && phoneEntry.listening
                site: "opensubtitles.com"
                below: nextBtn
                onTypeIt: root.typeIt()
            }
            Row {
                spacing: Theme.pad(10)
                Button {
                    id: typeBtnS
                    visible: root.name === "subs" && root.needKey && !root.typing && !phoneEntry.listening
                    text: qsTr("Type it here instead")
                    onActivated: root.typeIt()
                    KeyNavigation.right: phoneBtnS
                    KeyNavigation.down: nextBtn
                }
                Button {
                    id: phoneBtnS
                    visible: root.name === "subs" && root.needKey && !phoneEntry.listening
                    text: qsTr("Use my phone")
                    KeyNavigation.left: typeBtnS
                    KeyNavigation.down: efield.button
                    onActivated: root.usePhone()
                }
            }
        }

        // The text entry for the TMDB and OpenSubtitles keys (as in Settings).
        Column {
            visible: root.entryShown
            width: parent.width
            spacing: Theme.gap(10)
            EntryField {
                id: efield
                width: ekb.width
                board: ekb
                fill: Theme.surfaceHi
                placeholder: root.name === "tmdb" ? qsTr("TMDB API key") : qsTr("Paste key")
                onButtonDown: if (ekb.shown) ekb.forceActiveFocus(); else nextBtn.forceActiveFocus()
                onButtonUp: if (phoneBtn.visible) phoneBtn.forceActiveFocus(); else if (phoneBtnS.visible) phoneBtnS.forceActiveFocus()
            }
            OnScreenKeyboard {
                id: ekb
                onDone: root.name === "tmdb" ? root.checkTyped() : root.next()
                onExitDown: nextBtn.forceActiveFocus()
                onExitUp: if (shown) efield.button.forceActiveFocus()
            }
        }

        // 5 Done: the same kind of page as the welcome: a label, a title, a line, and what was set as small chips.
        Column {
            visible: root.name === "done"
            width: parent.width
            spacing: Theme.gap(14)
            Row {
                spacing: Theme.pad(14)
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.even(Theme.px(40)); height: width; radius: width / 2
                    color: Theme.good
                    Icon { anchors.centerIn: parent; name: "check"; size: Theme.even(Theme.px(24)); color: Theme.accentInk; stroke: 3 }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("All set").toUpperCase()
                    color: Theme.good
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                    font.weight: Font.DemiBold
                    font.letterSpacing: Theme.px(3)
                }
            }
            Title { text: qsTr("Your library is on its way") }
            Body { text: library.scanning ? qsTr("We are looking through your folders. You can start watching while it runs.") : qsTr("Everything is in place. You can change any of it later in Settings.") }
            Flow {
                width: parent.width
                spacing: Theme.pad(10)
                Repeater {
                    model: [
                        { ok: true, t: (root.distances.find(function(d) { return d.k === root.distance }) || {}).t || "" },
                        { ok: true, t: root.folderCount(settings.roots.length) },
                        { ok: root.keyOk, t: root.keyOk ? qsTr("TMDB connected") : qsTr("No TMDB key") },
                        { ok: settings.osApiKey !== "", t: settings.osApiKey !== "" ? qsTr("Subtitles key added") : qsTr("Subtitles skipped") }]
                    Rectangle {
                        id: chip
                        required property var modelData
                        width: chipRow.implicitWidth + Theme.pad(28); height: Theme.even(Theme.px(44)); radius: height / 2
                        color: Theme.fillSelected
                        Row {
                            id: chipRow
                            anchors.centerIn: parent
                            spacing: Theme.pad(8)
                            Icon { anchors.verticalCenter: parent.verticalCenter; name: chip.modelData.ok ? "check" : "close"; size: Theme.even(Theme.px(18)); color: chip.modelData.ok ? Theme.good : Theme.textFaint }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: chip.modelData.t; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.fontBody }
                        }
                    }
                }
            }
            Rectangle {
                visible: library.scanning
                width: Math.min(parent.width, Theme.px(560)); height: Theme.even(Theme.px(8)); radius: height / 2
                color: Theme.track
                clip: true
                Rectangle {
                    id: scanBar
                    width: parent.width * 0.25; height: parent.height; radius: height / 2
                    color: Theme.accent
                    SequentialAnimation on x {
                        running: library.scanning && root.shown && root.name === "done"
                        loops: Animation.Infinite
                        NumberAnimation { from: -scanBar.width; to: scanBar.parent.width; duration: 1400 }
                    }
                }
            }
        }

        // The buttons.
        Item {
            width: parent.width
            height: nextBtn.height
            Row {
            anchors.right: parent.right
            layoutDirection: Qt.RightToLeft
            spacing: Theme.pad(10)
            Button {
                id: nextBtn
                text: root.name === "welcome" ? qsTr("Get started") : root.name === "done" ? qsTr("Open library")
                    : root.name === "subs" ? qsTr("Finish") : qsTr("Continue")
                primary: activeFocus && root.canGo
                enabled: root.canGo
                onActivated: root.name === "tmdb" && root.typing && ekb.text.trim() !== "" && ekb.text.trim() !== settings.tmdbKey ? root.checkTyped() : root.next()
                KeyNavigation.left: skipBtn.visible ? skipBtn : backBtn.visible ? backBtn : null
                KeyNavigation.up: root.upTarget
            }
            Button {
                id: skipBtn
                visible: root.name === "subs"
                text: qsTr("Skip for now")
                onActivated: { ekb.text = ""; root.next() }
                KeyNavigation.left: backBtn
                KeyNavigation.right: nextBtn
                KeyNavigation.up: root.upTarget
            }
            }
            Button {
                id: backBtn
                anchors.left: parent.left
                visible: root.step > 0 && root.name !== "done"
                text: qsTr("Back")
                onActivated: root.back()
                KeyNavigation.right: skipBtn.visible ? skipBtn : nextBtn
                KeyNavigation.up: root.upTarget
            }
        }

        // At the bottom of the screen, as on the pages, and always shown: this is the first thing the controller does.
        HintBar {
            parent: root.card.parent
            always: true
            x: Math.round((parent.width - width) / 2)
            y: parent.height - height - Theme.space(24)
            hints: root.name === "done" ? [{ btn: "A", text: qsTr("Select") }]
                 : [{ btn: "A", text: qsTr("Select") }, { btn: "B", text: root.step === 0 ? qsTr("Skip setup") : qsTr("Back") },
                    { btn: "Y", text: root.name === "subs" ? qsTr("Skip for now") : qsTr("Skip setup") }]
        }
    }

    // Typing: the check is the Continue button's job while the key is not yet known to work.
    function checkTyped() {
        const v = ekb.text.trim()
        if (v === "") return
        settings.tmdbKey = v
        replacing = false
        typing = false
        Qt.callLater(focusStep)
    }

    // B, as on every panel: Escape (the gamepad) and Back; Backspace too, except where it deletes a character.
    onKeyPressed: (e) => {
        if (e.key === Qt.Key_F1) {   // Y
            e.accepted = true
            if (e.isAutoRepeat || name === "done") return
            if (name === "subs") { ekb.text = ""; next() } else skipSetup()
            return
        }
        if (e.key !== Qt.Key_Escape && e.key !== Qt.Key_Back && !(e.key === Qt.Key_Backspace && !root.entryShown)) return
        e.accepted = true
        if (!e.isAutoRepeat) back()
    }
}
