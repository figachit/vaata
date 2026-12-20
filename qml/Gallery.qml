import QtQuick

// Every shared control in the states that can be shown side by side, for design review (Settings, Experiments,
// "Component gallery", or `kinazala --gallery`). The "Start here" sections are the ones suggested to improve first.
// A state a component can't be put in from outside (hover, focus on several items at once) is shown as a live copy to
// point at or move to; Button pins any state with previewState. ▲ ▼ scroll, B goes back. The controls here change nothing in the app.
FocusScope {
    id: page

    // What the live demos change, so they respond like the real thing.
    property bool demoOn: true
    property bool demoCheck: true
    property string demoPicked: ""
    property int demoStep: 10
    property int demoOption: 1
    property int artTone: 0          // the illustrations' colour: an accent, or the last for errors (red)
    property string dotsFull: ""     // the dot screen shown over the whole page, by style
    function openDots(style) { dotsFull = style; dotsOverlay.forceActiveFocus() }
    function closeDots() { dotsFull = ""; page.forceActiveFocus() }
    readonly property var demoOptions: [qsTr("Small"), qsTr("Medium"), qsTr("Large")]
    readonly property var buttonTones: [
        { t: qsTr("Neutral"), tone: "neutral", quiet: false, label: qsTr("Play") },
        { t: qsTr("Accent"), tone: "accent", quiet: false, label: qsTr("Save") },
        { t: qsTr("Danger"), tone: "danger", quiet: false, label: qsTr("Remove") }
    ]
    readonly property var buttonStates: [
        { t: qsTr("Rest"), look: "rest", checked: false },
        { t: qsTr("Quiet"), look: "rest", checked: false, quiet: true },
        { t: qsTr("Hover"), look: "hover", checked: false },
        { t: qsTr("Focus"), look: "focus", checked: false },
        { t: qsTr("Pressed"), look: "pressed", checked: false },
        { t: qsTr("Clicked"), look: "clickFocus", checked: false },
        { t: qsTr("Disabled"), look: "disabled", checked: false },
        { t: qsTr("Checked"), look: "rest", checked: true },
        { t: qsTr("Checked, hover"), look: "hover", checked: true },
        { t: qsTr("Checked, focus"), look: "focus", checked: true },
        { t: qsTr("Checked, disabled"), look: "disabled", checked: true }
    ]
    readonly property var sampleCard: ({ id: 1, type: "movie", title: "After Hours", subtitle: "1985", poster: "", watched: false,
                                         progress: 0, isNew: false, favorite: false })

    Rectangle { anchors.fill: parent; color: Theme.bg }

    ScrollPane {
        id: flick
        anchors { fill: parent; bottomMargin: Theme.px(72) }   // the hint bar's strip stays clear
        contentHeight: content.height + Theme.edgeTop * 2
        step: page.height / 3

        Column {
            id: content
            x: Theme.gutter
            y: Theme.edgeTop
            width: page.width - Theme.gutter * 2
            spacing: Theme.space(56)

            Column {
                spacing: Theme.gap(10)
                Text { text: qsTr("Component gallery"); color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.fontPage; font.weight: Font.Bold }
                Text {
                    width: Math.min(content.width, Theme.px(900))
                    wrapMode: Text.Wrap
                    lineHeight: 1.3
                    text: qsTr("Every shared control, in each state it can be put in. Tiles marked Try it are working copies: point at them, move to them or press them. Sections marked Start here are the ones to improve first. Need a new control? Start from Button (a tone), EntryField (text) or Pressable (a different shape), never from scratch.")
                    color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.fontBody
                }
            }

            // ── Suggested first ──────────────────────────────────────────

            Section {
                title: "Button"
                priority: 1
                why: qsTr("Rebuilt: one base Button with three tones (neutral, accent, danger) and the same states for all; any of them can be quiet (no fill at rest). Colours come from one base colour per tone. Focus changes colour only.")
                Tile { label: qsTr("Every tone in every state"); StateGrid { looks: page.buttonStates.filter(function(x) { return !x.checked }) } }
                Tile { label: qsTr("Checked (on), in every state"); StateGrid { looks: page.buttonStates.filter(function(x) { return x.checked }) } }
                Tile { label: qsTr("Icon and text"); Button { text: qsTr("Trailer"); icon.name: "play"; focusPolicy: Qt.NoFocus } }
                Tile { label: qsTr("Busy"); Button { text: qsTr("Search"); icon.name: "search"; tone: "accent"; busy: true; focusPolicy: Qt.NoFocus } }
                Tile { label: qsTr("Busy, focus"); Button { text: qsTr("Search"); icon.name: "search"; tone: "accent"; busy: true; previewState: "focus"; focusPolicy: Qt.NoFocus } }
                Tile { label: qsTr("Icon colour"); Button { text: qsTr("Favorite"); icon.name: "heart"; checkable: true; checked: true; iconColor: Theme.danger; focusPolicy: Qt.NoFocus } }
                Tile { label: qsTr("Icon colour, focus"); Button { text: qsTr("Watched"); icon.name: "check"; checkable: true; checked: true; iconColor: Theme.good; previewState: "focus"; focusPolicy: Qt.NoFocus } }
                Tile { label: qsTr("IconButton"); IconButton { text: qsTr("Settings"); icon.name: "settings"; focusPolicy: Qt.NoFocus } }
                Tile { label: qsTr("IconButton, focus"); IconButton { text: qsTr("Settings"); icon.name: "settings"; previewState: "focus"; focusPolicy: Qt.NoFocus } }
                Tile { label: qsTr("IconButton, disabled"); IconButton { text: qsTr("Settings"); icon.name: "settings"; previewState: "disabled"; focusPolicy: Qt.NoFocus } }
                Tile {
                    label: qsTr("Tip (focus)")
                    Item {
                        width: tipBtn.width; height: tipBtn.height + Theme.px(28)
                        IconButton { id: tipBtn; text: qsTr("Search"); icon.name: "search"; tip: text; tipDelay: 0; previewState: "focus"; focusPolicy: Qt.NoFocus }
                    }
                }
                Tile { label: qsTr("Reveal label, rest"); IconButton { text: qsTr("Search"); icon.name: "search"; revealLabel: true; focusPolicy: Qt.NoFocus } }
                Tile { label: qsTr("Reveal label, focus"); IconButton { text: qsTr("Search"); icon.name: "search"; revealLabel: true; previewState: "focus"; focus: false; focusPolicy: Qt.NoFocus } }
            }

            Section {
                title: qsTr("Rows: SettingRow and FormRow")
                priority: 2
                why: qsTr("SettingRow (player panels) and FormRow (Settings) are one family: both sit on ListRow for the states and the fill, and on RowControl for the switch, stepper, select and value at the right edge, so they cannot drift apart.")
                Tile {
                    label: qsTr("SettingRow: rest, current, selected, adjustable, switch, chevron, header")
                    Column {
                        width: Theme.px(560)
                        SettingRow { width: parent.width; label: qsTr("Rest"); value: qsTr("Value") }
                        SettingRow { width: parent.width; label: qsTr("Current (focus)"); value: qsTr("Value"); current: true }
                        SettingRow { width: parent.width; label: qsTr("Selected"); picked: true }
                        SettingRow { width: parent.width; label: qsTr("Adjustable, current"); value: page.demoStep + " s"; adjustable: true; current: true; onAdjust: (d) => page.demoStep += d }
                        SettingRow { width: parent.width; label: qsTr("Switch"); switchable: true; on: page.demoOn; onClicked: page.demoOn = !page.demoOn }
                        SettingRow { width: parent.width; label: qsTr("Opens a list"); value: qsTr("English"); chevron: true }
                        SettingRow { width: parent.width; label: qsTr("Header"); header: true }
                        SettingRow { width: parent.width; label: qsTr("With detail"); detail: qsTr("A line under the label"); value: qsTr("On") }
                    }
                }
                Tile {
                    label: qsTr("Row states: rest, hover, clicked, focus, pressed, disabled")
                    Column {
                        width: Theme.px(560)
                        Repeater {
                            model: ["rest", "hover", "clickFocus", "focus", "pressed", "disabled"]
                            delegate: SettingRow {
                                required property string modelData
                                width: parent.width
                                label: modelData
                                value: qsTr("Value")
                                previewState: modelData
                                dimmed: modelData === "disabled"
                            }
                        }
                    }
                }
                Tile {
                    label: qsTr("Stepper: both ways, at the start, at the end")
                    Row {
                        spacing: Theme.pad(24)
                        Stepper { value: "50%" }
                        Stepper { value: "0%"; canPrevious: false }
                        Stepper { value: "100%"; canNext: false }
                    }
                }
                Tile {
                    label: qsTr("FormRow (try it: ▲ ▼ inside, click a row)")
                    FormList {
                        id: demoList
                        width: Theme.px(640)
                        height: contentHeight
                        interactive: false
                        model: [
                            { label: qsTr("Switch row"), detail: qsTr("Flips with A or a click"),
                              toggle: function() { return page.demoOn }, action: function() { page.demoOn = !page.demoOn } },
                            { label: qsTr("Stepper row"), value: function() { return page.demoStep + " s" }, adjustable: true,
                              adjust: function(d) { page.demoStep += d } },
                            { label: qsTr("Options row"), value: function() { return page.demoOptions[page.demoOption] }, adjustable: true,
                              options: function() { return page.demoOptions }, choose: function(i) { page.demoOption = i },
                              adjust: function(d) { page.demoOption = (page.demoOption + d + 3) % 3 } },
                            { label: qsTr("Action row"), detail: qsTr("Runs something"), action: function() { app.toast(qsTr("Action")) } },
                            { label: qsTr("Value row"), value: function() { return qsTr("None") }, action: function() {} }
                        ]
                    }
                }
            }

            Section {
                title: qsTr("Text input: EntryField and OnScreenKeyboard")
                priority: 3
                why: qsTr("One field everywhere (Search, Identify, Settings, setup), one fill. Hover lifts it half a notch, focus a whole one (keys hidden). With the keys shown the focused key is the cue and only the caret blinks. Invalid is a red wash on top of any state; disabled fades it.")
                Tile { label: qsTr("Rest, with placeholder"); InputDemo { previewState: "rest"; placeholder: qsTr("Search movies and shows") } }
                Tile { label: qsTr("Hover"); InputDemo { previewState: "hover"; placeholder: qsTr("Search movies and shows") } }
                Tile { label: qsTr("Focus (keys hidden)"); InputDemo { previewState: "focus"; placeholder: qsTr("Search movies and shows") } }
                Tile { label: qsTr("Typing (keys shown): caret only"); InputDemo { previewState: "typing"; text: "Blade Runner" } }
                Tile { label: qsTr("With text"); InputDemo { previewState: "rest"; text: "Blade Runner" } }
                Tile { label: qsTr("Invalid"); InputDemo { previewState: "rest"; text: "8f2a91c04d7e"; invalid: true; secret: false } }
                Tile { label: qsTr("Invalid, focus"); InputDemo { previewState: "focus"; text: "8f2a91c04d7e"; invalid: true } }
                Tile { label: qsTr("Disabled"); InputDemo { previewState: "disabled"; text: "Blade Runner" } }
                Tile { label: qsTr("Disabled, empty"); InputDemo { previewState: "disabled"; placeholder: qsTr("Search movies and shows") } }
                Tile { label: qsTr("Secret"); InputDemo { previewState: "rest"; text: "8f2a91c04d7e"; secret: true } }
                // The keys and the field's own buttons, each state pinned.
                Tile {
                    label: qsTr("Key: rest, hover, pressed, focus, Shift on, on + hover")
                    Row {
                        spacing: Theme.pad(10)
                        Repeater {
                            model: [{ p: "rest" }, { p: "hover" }, { p: "pressed" }, { p: "focus" }, { p: "rest", on: true }, { p: "hover", on: true }]
                            delegate: KeyCap {
                                required property var modelData
                                width: Theme.px(72); height: Theme.controlH
                                label: "a"
                                previewState: modelData.p
                                on: modelData.on === true
                            }
                        }
                    }
                }
                Tile {
                    label: qsTr("Field buttons: rest, hover, clicked, pressed, focus")
                    Row {
                        spacing: Theme.pad(14)
                        Repeater {
                            model: ["rest", "hover", "clickFocus", "pressed", "focus"]
                            delegate: FieldAction {
                                required property string modelData
                                size: Theme.controlH
                                icon.name: "keyboard"
                                label: qsTr("Keyboard")
                                previewState: modelData
                            }
                        }
                    }
                }
                Tile {
                    label: qsTr("Try it: the real field with its keys")
                    EntryField { width: Theme.px(520); board: kb1; placeholder: qsTr("Type here") }
                }
                Tile {
                    label: qsTr("Keys (try it: click a key, or move to them)")
                    OnScreenKeyboard { id: kb1; shown: true }
                }
            }

            Section {
                title: "TabPill"
                priority: 4
                why: qsTr("Rebuilt on Button: a quiet neutral Button with every Button state. Selected is the checked wash, the focused tab is the white pill, the others have dim labels. Home, seasons and Search's filters all select as focus moves.")
                Tile { label: qsTr("Rest"); TabPill { label: qsTr("Movies"); count: "69" } }
                Tile { label: qsTr("Hover"); TabPill { label: qsTr("Movies"); count: "69"; previewState: "hover" } }
                Tile { label: qsTr("Pressed"); TabPill { label: qsTr("Movies"); count: "69"; previewState: "pointerPressed" } }
                Tile { label: qsTr("Disabled"); TabPill { label: qsTr("Movies"); count: "69"; enabled: false } }
                Tile { label: qsTr("Selected"); TabPill { label: qsTr("Movies"); count: "69"; sel: true } }
                Tile { label: qsTr("Selected, hover"); TabPill { label: qsTr("Movies"); count: "69"; sel: true; previewState: "hover" } }
                Tile { label: qsTr("Selected, focus"); TabPill { label: qsTr("Movies"); count: "69"; sel: true; lit: true } }
                Tile { label: qsTr("Selected, pressed"); TabPill { label: qsTr("Movies"); count: "69"; sel: true; previewState: "pressed" } }
                Tile { label: qsTr("Selected, not filled (Home's hero)"); TabPill { label: qsTr("Movies"); count: "69"; sel: true; selFill: false } }
                Tile { label: qsTr("New episodes"); TabPill { label: qsTr("Season 2"); count: "8"; news: 3 } }
                Tile { label: qsTr("No count"); TabPill { label: qsTr("Specials") } }
                Tile { label: qsTr("Caps (Home)"); TabPill { label: qsTr("Movies"); count: "69"; caps: true; implicitHeight: Theme.controlH; sidePadding: Theme.space(22) } }
                Tile { label: qsTr("Caps, focus"); TabPill { label: qsTr("Movies"); count: "69"; caps: true; implicitHeight: Theme.controlH; sidePadding: Theme.space(22); sel: true; lit: true } }
            }

            Section {
                title: qsTr("Controls built inside screens")
                priority: 5
                why: qsTr("These are drawn by the screen that uses them, not shared, so they can't be shown here and each has its own focus, hover and choice looks. Each should become a component in this gallery.")
                Repeater {
                    model: [
                        qsTr("Setup: the device cards (Handheld, TV, Desktop)"),
                        qsTr("Setup: the folder rows with a checkbox, and the folder browser rows"),
                        qsTr("Add a library folder: the folder rows"),
                        qsTr("Identify: the search result rows"),
                        qsTr("Player: the time dialog, the chapter strip and the volume popup"),
                        qsTr("Home: the notices")
                    ]
                    Text { required property string modelData; text: "•  " + modelData; color: Theme.textSoft; font.family: Theme.font; font.pixelSize: Theme.fontBody }
                }
            }

            // ── The rest ──────────────────────────────────────────

            Section {
                title: "Switch"
                why: qsTr("Every state, off and on. The switch takes no focus: a focused row shows its own fill around it (see Rows).")
                Repeater {
                    model: [false, true]
                    delegate: Repeater {
                        id: onRow
                        required property bool modelData
                        model: ["rest", "hover", "pressed", "disabled"]
                        delegate: Tile {
                            id: swTile
                            required property string modelData
                            label: (onRow.modelData ? qsTr("On") : qsTr("Off")) + ", " + modelData
                            Switch { checked: onRow.modelData; previewState: swTile.modelData; accessibleName: swTile.label }
                        }
                    }
                }
                Tile { label: qsTr("Try it: click to flip"); Switch { checked: page.demoOn; accessibleName: qsTr("Demo"); onClicked: page.demoOn = !page.demoOn } }
            }

            Section {
                title: "Checkbox"
                why: qsTr("A row-sized check with a label and a detail (a path). It never flips itself: the owner binds checked and acts on toggled. Every state, off and on.")
                Repeater {
                    model: [false, true]
                    delegate: Repeater {
                        id: cbRow
                        required property bool modelData
                        model: ["rest", "hover", "clickFocus", "focus", "pressed", "disabled"]
                        delegate: Tile {
                            id: cbTile
                            required property string modelData
                            label: (cbRow.modelData ? qsTr("On") : qsTr("Off")) + ", " + modelData
                            Checkbox { width: Theme.px(300); checked: cbRow.modelData; previewState: cbTile.modelData; label: qsTr("Movies"); detail: "/mnt/data" }
                        }
                    }
                }
                Tile { label: qsTr("Try it: click or A"); Checkbox { width: Theme.px(300); checked: page.demoCheck; label: qsTr("Movies"); detail: "/mnt/data"; onToggled: page.demoCheck = !page.demoCheck } }
            }

            Section {
                title: "Menu"
                why: qsTr("A short list of actions under the control that opened it: ▲ ▼ move, A picks, B closes, and the focus goes back to the opener.")
                Tile {
                    label: qsTr("Try it: click to open")
                    Button {
                        id: menuBtn
                        text: page.demoPicked === "" ? qsTr("Sort") : page.demoPicked
                        onActivated: demoMenu.open(menuBtn)
                    }
                }
                Menu {
                    id: demoMenu
                    objectName: "demoMenu"
                    items: [{ text: qsTr("By name"), action: qsTr("By name"), checked: page.demoPicked === qsTr("By name") },
                            { text: qsTr("By year"), action: qsTr("By year"), checked: page.demoPicked === qsTr("By year") },
                            { text: qsTr("Remove"), action: "", danger: true }]
                    onPicked: (a) => page.demoPicked = a
                }
            }

            Section {
                title: "Stepper"
                Tile { label: qsTr("Try it: click ‹ ›"); Stepper { value: page.demoStep + " s"; accessibleName: qsTr("Seconds"); onStep: (d) => page.demoStep += d } }
            }

            Section {
                title: "Select"
                Tile {
                    label: qsTr("Try it: click to open")
                    Select {
                        model: page.demoOptions
                        currentIndex: page.demoOption
                        displayText: page.demoOptions[page.demoOption]
                        accessibleName: qsTr("Size")
                        onChosen: (i) => page.demoOption = i
                    }
                }
                Tile {
                    label: qsTr("With colour dots")
                    Select {
                        model: Theme.accents.map(function(a) { return a.t })
                        colors: Theme.accents.map(function(a) { return a.c })
                        currentIndex: 0
                        displayText: Theme.accents[0].t
                        accessibleName: qsTr("Accent")
                    }
                }
            }

            Section {
                title: "PosterCard"
                Tile { label: qsTr("Rest"); PosterCard { card: page.sampleCard; showNew: true } }
                Tile { label: qsTr("Focus"); PosterCard { card: page.sampleCard; focused: true } }
                Tile { label: qsTr("Hover"); PosterCard { card: page.sampleCard; hovered: true } }
                Tile { label: qsTr("Held"); PosterCard { card: page.sampleCard; focused: true; holding: true } }
                Tile { label: qsTr("In progress"); PosterCard { card: Object.assign({}, page.sampleCard, { progress: 0.4 }) } }
                Tile { label: qsTr("Watched"); PosterCard { card: Object.assign({}, page.sampleCard, { watched: true }) } }
                Tile { label: qsTr("New"); PosterCard { card: Object.assign({}, page.sampleCard, { isNew: true }); showNew: true } }
                Tile { label: qsTr("Favorite"); PosterCard { card: Object.assign({}, page.sampleCard, { favorite: true }) } }
                Tile { label: qsTr("Episode still"); PosterCard { card: Object.assign({}, page.sampleCard, { title: "Pilot", code: "S01E01" }); landscape: true } }
            }

            Section {
                title: qsTr("Spring motion")
                why: qsTr("Material 3 springs. Press Play (Enter, or click) and again before it stops: the motion bends instead of restarting. Spatial springs may overshoot, effects springs never do. Reduce motion turns them off.")
                Tile { label: qsTr("Spatial, calm (0.9)"); SpringDemo { token: Theme.spatial } }
                Tile { label: qsTr("Spatial, fast (0.6)"); SpringDemo { token: Theme.spatialFast } }
                Tile { label: qsTr("Spatial, slow (0.9)"); SpringDemo { token: Theme.spatialSlow } }
                Tile { label: qsTr("Effects (fade)"); SpringDemo { token: Theme.effects; fade: true } }
                Tile { label: qsTr("Spinner (reading a file)"); Spinner {} }
                Tile { label: qsTr("Effects, fast (fade)"); SpringDemo { token: Theme.effectsFast; fade: true } }
            }

            Section {
                title: qsTr("Dialog and toast")
                priority: 6
                why: qsTr("One layout for every dialog: art, title, text, content, then the actions. One action is a centered button, two are equal buttons with the main one on the right, more stack with the main one on top. Focus starts on the first safe action and only the main action turns amber. B cancels.")
                Tile { label: qsTr("One action, with art (try it)"); Button { text: qsTr("Open"); onActivated: app.confirm(qsTr("Couldn't save your library"), qsTr("The disk may be full. Free some space and try again."), [{ text: qsTr("Close"), action: null }], null, { art: "save", error: true }) } }
                Tile { label: qsTr("Two actions (try it)"); Button { text: qsTr("Open"); onActivated: app.confirm(qsTr("Quit Kinazala?"), "", [{ text: qsTr("Quit"), action: function() {} }, { text: qsTr("Cancel"), action: null }]) } }
                Tile { label: qsTr("Two, one destructive: starts on Cancel (try it)"); Button { text: qsTr("Open"); onActivated: app.confirm(qsTr("Remove this folder?"), qsTr("Your files stay on the drive. Watch history is kept if you add it back."), [{ text: qsTr("Remove"), danger: true, action: function() {} }, { text: qsTr("Cancel"), action: null }], null, { detail: "/run/media/deck/Movies" }) } }
                Tile { label: qsTr("Three actions stack (try it)"); Button { text: qsTr("Open"); onActivated: app.confirm(qsTr("Blade Runner"), qsTr("You stopped at 41:20."), [{ text: qsTr("Resume 41:20"), action: function() {} }, { text: qsTr("Start over"), action: function() {} }, { text: qsTr("Cancel"), action: null }]) } }
                Tile { label: qsTr("Hold to confirm (try it)"); Button { text: qsTr("Open"); onActivated: app.confirm(qsTr("Delete the file?"), qsTr("Hold A to delete it from the drive."), [{ text: qsTr("Delete"), danger: true, hold: true, action: function() {} }, { text: qsTr("Cancel"), action: null }]) } }
                Tile { label: qsTr("Toast (try it)"); Button { text: qsTr("Show a toast"); onActivated: app.toast(qsTr("Saved images cleared")) } }
            }

            Section {
                title: "HintBar"
                Tile {
                    label: qsTr("Always shown")
                    HintBar { always: true; hints: [{ btn: "A", text: qsTr("Select") }, { btn: "B", text: qsTr("Back") }, { btn: "X", text: qsTr("Remove") }, { btn: "Y", text: qsTr("Search") }] }
                }
            }

            Section {
                title: qsTr("Icons")
                Repeater {
                    model: Object.keys(IconData.icons).sort()
                    Tile {
                        id: iconTile
                        required property string modelData
                        label: modelData
                        Icon { name: iconTile.modelData; size: Theme.px(28) }
                    }
                }
            }

            Section {
                title: qsTr("Illustrations")
                why: qsTr("The drawings of the empty states and of dialogs with art. The detail and the glow take the accent; an error draws them in red. Pick a colour to see them all in it.")
                Tile {
                    label: qsTr("Colour")
                    Select {
                        readonly property var names: Theme.accents.map(function(a) { return a.t }).concat([qsTr("Error")])
                        model: names
                        colors: Theme.accents.map(function(a) { return a.c }).concat([Theme.error])
                        currentIndex: page.artTone
                        displayText: names[page.artTone]
                        accessibleName: qsTr("Illustration colour")
                        onChosen: (i) => page.artTone = i
                    }
                }
                Repeater {
                    model: Object.keys(IconData.drawings)
                    Tile {
                        id: artTile
                        required property string modelData
                        label: modelData
                        Illustration {
                            name: artTile.modelData
                            size: Theme.px(72)
                            tone: page.artTone < Theme.accents.length ? Theme.accents[page.artTone].c : Theme.error
                        }
                    }
                }
            }

            Section {
                title: qsTr("Dot screen")
                why: qsTr("The backdrop for an empty library and for titles with no picture. Settings, Experiments, Empty screen style picks one. It moves for 45 seconds, then rests; Reduce motion keeps it still.")
                Repeater {
                    model: [{ t: qsTr("Ripple"), style: "ripple" }, { t: qsTr("Quiet"), style: "quiet" }]
                    Tile {
                        id: dotTile
                        required property var modelData
                        label: modelData.t
                        Column {
                            spacing: Theme.gap(12)
                            DotScreen { width: Theme.px(480); height: Theme.px(300); style: dotTile.modelData.style }
                            Button { text: qsTr("Full screen"); onActivated: page.openDots(dotTile.modelData.style) }
                        }
                    }
                }
            }

            Section {
                title: qsTr("Colours and type")
                Repeater {
                    model: ["bg", "surface", "surfaceHi", "text", "textSoft", "textDim", "textFaint", "accent", "accentInk", "good", "danger",
                            "dangerFill", "fillSubtle", "fillControl", "fillSelected", "fillStrong", "fillRow", "fillRowSelected", "fillRowHover", "fillRowPressed",
                            "hairline", "track", "scrim"]
                    Tile {
                        id: swatch
                        required property string modelData
                        label: modelData
                        Rectangle {
                            width: Theme.px(96); height: Theme.px(56); radius: Theme.shape.md
                            color: Theme[swatch.modelData]   // qmllint disable missing-property
                            border.width: 1; border.color: Theme.hairline
                        }
                    }
                }
                Repeater {
                    model: [["fontDisplay", Theme.fontDisplay], ["fontPage", Theme.fontPage], ["fontTitle", Theme.fontTitle],
                            ["fontBody", Theme.fontBody], ["fontCaption", Theme.fontCaption]]
                    Tile {
                        id: typeTile
                        required property var modelData
                        label: modelData[0] + " · " + modelData[1] + " px"
                        Text { text: qsTr("The quick brown fox"); color: Theme.text; font.family: Theme.font; font.pixelSize: typeTile.modelData[1] }
                    }
                }
            }
        }
    }

    HintBar {
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: Theme.gutter; bottomMargin: Theme.pad(20) }
        always: true
        hints: [{ btn: "B", text: qsTr("Back") }]
    }

    // A dot screen over the whole page, as it would sit behind a screen. A, B or a click closes it.
    Item {
        id: dotsOverlay
        anchors.fill: parent
        z: 10
        visible: page.dotsFull !== ""
        DotScreen { anchors.fill: parent; style: page.dotsFull === "" ? "ripple" : page.dotsFull }
        MouseArea { anchors.fill: parent; onClicked: page.closeDots() }
        HintBar {
            anchors { left: parent.left; bottom: parent.bottom; leftMargin: Theme.gutter; bottomMargin: Theme.pad(20) }
            always: true
            hints: [{ btn: "B", text: qsTr("Close") }]
        }
        Keys.onEscapePressed: (e) => { if (!e.isAutoRepeat) page.closeDots() }
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) page.closeDots() }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) page.closeDots() }
    }

    // ▲ ▼ scroll a third of the screen; B leaves.
    Keys.onUpPressed: flick.scrollBy(-1)
    Keys.onDownPressed: flick.scrollBy(1)
    Keys.onEscapePressed: (e) => { if (!e.isAutoRepeat) app.back() }

    // Every tone (a row) in the given states (columns), pinned with previewState.
    component StateGrid: Grid {
        id: grid
        property var looks: []
        columns: looks.length + 1
        columnSpacing: Theme.space(24)
        rowSpacing: Theme.gap(18)
        verticalItemAlignment: Grid.AlignVCenter
        Item { width: 1; height: 1 }
        Repeater {
            model: grid.looks
            Text { required property var modelData; text: modelData.t; color: Theme.textFaint; font.family: Theme.font; font.pixelSize: Theme.fontCaption }
        }
        Repeater {
            model: page.buttonTones.length * (grid.looks.length + 1)
            Loader {
                id: cell
                required property int index
                readonly property int col: index % (grid.looks.length + 1) - 1
                readonly property var tone: page.buttonTones[Math.floor(index / (grid.looks.length + 1))]
                sourceComponent: col < 0 ? toneLabel : toneButton
                Component {
                    id: toneLabel
                    Text { text: cell.tone.t; color: Theme.textSoft; font.family: Theme.font; font.pixelSize: Theme.fontBody }
                }
                Component {
                    id: toneButton
                    Button {
                        readonly property var st: grid.looks[cell.col]
                        text: cell.tone.label
                        tone: cell.tone.tone
                        quiet: st.quiet === true
                        previewState: st.look
                        checkable: st.checked
                        checked: st.checked
                        focusPolicy: Qt.NoFocus
                    }
                }
            }
        }
    }

    // A box that travels (or fades) between two ends on a spring token.
    component SpringDemo: Row {
        id: demo
        property var token
        property bool fade: false
        property bool on: false
        spacing: Theme.pad(16)
        Button { id: play; anchors.verticalCenter: parent.verticalCenter; text: qsTr("Play"); onActivated: demo.on = !demo.on }
        Rectangle {
            id: track
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.px(220); height: Theme.px(40); radius: Theme.shape.sm; color: Theme.surface
            Rectangle {
                width: Theme.px(32); height: width; radius: Theme.shape.sm; color: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
                x: demo.fade ? Theme.px(94) : Theme.px(4) + (track.width - width - Theme.px(8)) * move.value
                opacity: demo.fade ? move.value : 1
            }
            Spring { id: move; target: demo.on ? 1 : 0; stiffness: demo.token.stiffness; damping: demo.token.damping }
        }
    }

    // A component and its name under it.
    // A field pinned to one state: its own hidden board holds the text.
    component InputDemo: Item {
        id: demo
        property string previewState
        property string placeholder
        property string text
        property bool invalid: false
        property bool secret: false
        implicitWidth: Theme.px(520)
        implicitHeight: entry.height
        OnScreenKeyboard { id: demoBoard; shown: false; visible: false; text: demo.text }
        EntryField {
            id: entry
            width: demo.implicitWidth
            board: demoBoard
            previewState: demo.previewState
            placeholder: demo.placeholder
            accessibleName: qsTr("Sample field")
            invalid: demo.invalid
            secret: demo.secret
            enabled: demo.previewState !== "disabled"
        }
    }

    component Tile: Column {
        id: tile
        property string label
        default property alias body: holder.data
        spacing: Theme.gap(10)
        Item { id: holder; width: childrenRect.width; height: childrenRect.height }
        Text { text: tile.label; color: Theme.textFaint; font.family: Theme.font; font.pixelSize: Theme.fontCaption }
    }

    // A component's title, its "Start here" mark and why, and its states.
    component Section: Column {
        id: sec
        property string title
        property int priority: 0      // 1, 2, … for the ones suggested first
        property string why
        default property alias tiles: flow.data
        width: content.width
        spacing: Theme.gap(20)
        Row {
            spacing: Theme.pad(14)
            Text { anchors.verticalCenter: parent.verticalCenter; text: sec.title; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.fontTitle; font.weight: Font.DemiBold }
            Rectangle {
                visible: sec.priority > 0
                anchors.verticalCenter: parent.verticalCenter
                width: startText.implicitWidth + Theme.pad(20); height: Theme.even(startText.implicitHeight + Theme.pad(8)); radius: height / 2
                color: Theme.accent
                Text { id: startText; anchors.centerIn: parent; text: qsTr("Start here · %1").arg(sec.priority); color: Theme.accentText; font.family: Theme.font; font.pixelSize: Theme.fontCaption; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
            }
        }
        Text {
            visible: sec.why !== ""
            width: Math.min(sec.width, Theme.px(900))
            wrapMode: Text.Wrap
            lineHeight: 1.3
            text: sec.why
            color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.fontBody
        }
        Flow { id: flow; width: sec.width; spacing: Theme.space(28) }
    }
}
