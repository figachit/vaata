pragma Singleton
import QtQuick

QtObject {
    // UI scale relative to the Deck's 1280x800 screen; set by Main.qml.
    property real scale: 1.0
    function px(v) { return Math.round(v * scale) }

    // Colour roles, as Material 3 (the source of truth); the shorter names below are what the screens use. QML reads a
    // name starting "on" and a capital as a signal handler, so Material's onSurface and onPrimary are surfaceInk and primaryInk.
    readonly property color surfaceContainerLowest: "#0B0D11"   // the page
    readonly property color surfaceContainerLow: "#161A21"      // panels and dialogs
    readonly property color surfaceContainerHigh: "#222833"     // raised cards, menus
    readonly property color surfaceContainerHighest: Qt.tint(surfaceContainerHigh, Qt.rgba(1, 1, 1, 0.08))
    readonly property color surfaceInk: "#F2F4F7"
    readonly property color surfaceInkVariant: highContrast ? surfaceInk : "#A3ACB9"
    readonly property color outline: Qt.rgba(1, 1, 1, highContrast ? 0.28 : 0.12)
    readonly property color primary: accentEntry(accentName).c
    readonly property color primaryInk: contrast(accentInk, primary) >= contrast("white", primary) ? accentInk : "white"
    readonly property color error: "#E5484D"
    // State layers (Material): the content colour laid over a container at an opacity by state. Focus is not a layer
    // here: it is the white pill (or the row fill), which a controller needs to see from the couch.
    function stateOpacity(look) {
        return look === "hover" ? 0.08 : look === "clickFocus" || look === "pressed" || look === "pointerPressed" ? 0.10
             : look === "dragged" ? 0.16 : 0
    }
    // The layer drawn over the base (source-over). Qt.tint would mix in the RGB of a transparent base, black, and darken.
    function layered(base, on, look) {
        const a = stateOpacity(look), b = Qt.color(base), c = Qt.color(on)
        if (a === 0) return b
        const outA = a + b.a * (1 - a)
        const mix = (x, y) => (x * a + y * b.a * (1 - a)) / outA
        return Qt.rgba(mix(c.r, b.r), mix(c.g, b.g), mix(c.b, b.b), outA)
    }

    readonly property color bg: surfaceContainerLowest
    readonly property color surface: surfaceContainerLow
    readonly property color surfaceHi: surfaceContainerHigh
    readonly property color text: surfaceInk
    // High contrast (Settings, Appearance): each text level steps up one, lines and the focus ring get stronger, shading over art darker.
    property bool highContrast: false
    readonly property color textDim: surfaceInkVariant
    // A notch brighter than textDim, for body text read over artwork (descriptions).
    readonly property color textSoft: highContrast ? text : "#BEC5CF"
    // 5.4:1 on bg, 4.8:1 on surface: small metadata and captions use it.
    readonly property color textFaint: highContrast ? "#BEC5CF" : "#7E8796"
    // Accent colour, chosen in Settings (Main.qml binds accentName).
    property string accentName: "amber"
    readonly property var accents: [
        { k: "amber",  t: qsTr("Amber"),  c: "#F5A524" },
        { k: "coral",  t: qsTr("Coral"),  c: "#FF6B5B" },
        { k: "rose",   t: qsTr("Rose"),   c: "#F0609E" },
        { k: "violet", t: qsTr("Violet"), c: "#9D7BFF" },
        { k: "sky",    t: qsTr("Sky"),    c: "#3BA7FF" },
        { k: "mint",   t: qsTr("Mint"),   c: "#2FD4A0" },
    ]
    function accentEntry(k) {
        for (let i = 0; i < accents.length; ++i) if (accents[i].k === k) return accents[i]
        return accents[0]
    }
    readonly property color accent: primary
    // Text on accent-coloured surfaces: whichever of dark or white has the
    // higher contrast with the accent (dark for all the current accents).
    readonly property color accentInk: "#1A1205"
    readonly property color accentText: primaryInk

    // WCAG relative luminance and contrast ratio.
    function luminance(c) {
        const col = Qt.color(c)
        function ch(v) { return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * ch(col.r) + 0.7152 * ch(col.g) + 0.0722 * ch(col.b)
    }
    function contrast(a, b) {
        let la = luminance(a), lb = luminance(b)
        return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05)
    }
    readonly property color danger: error            // red text and icons
    readonly property color dangerFill: "#D13438"    // filled buttons: white label at 4.9:1
    // A button's colours by tone, derived from one base colour each (as Android derives its roles from a seed): the
    // focused pill (container), its label (on), and pressed, the pill a step darker, or lighter where darker would leave
    // the label under 4.5:1 (a dark label on a mid accent). tst_theme checks every accent.
    function toneRoles(tone) {
        const c = tone === "accent" ? accent : tone === "danger" ? dangerFill : text
        const on = tone === "accent" ? accentText : tone === "danger" ? "white" : bg
        const darker = Qt.tint(c, Qt.rgba(0, 0, 0, 0.15))
        return { container: c, on: on, rest: tone === "danger" ? danger : text,
                 pressed: contrast(on, darker) >= 4.5 ? darker : Qt.tint(c, Qt.rgba(1, 1, 1, 0.2)) }
    }
    // A checked (on) button: its tone's own tint behind a label in that colour, as Android marks a selected chip; focused
    // or pressed it is the tone's pill. Neutral's colour is white: its wash is stronger, past the white hover (0.24) and
    // clicked (0.16) fills. Alpha by state: rest, hover or clicked, disabled.
    function checkedTone(tone) { return tone === "danger" || tone === "accent" ? tone : "neutral" }
    function toneBase(tone) { return tone === "danger" ? danger : tone === "accent" ? accent : text }
    function checkedFill(look, tone) {
        const a = Qt.color(toneBase(tone))
        const n = checkedTone(tone) === "neutral"
        return Qt.rgba(a.r, a.g, a.b, look === "disabled" ? (n ? 0.12 : 0.08)
                                    : look === "hover" || look === "pointerPressed" || look === "clickFocus" ? (n ? 0.42 : 0.26)
                                    : (n ? 0.34 : 0.16))
    }
    // Its label: the tone's colour, lightened until it reads (4.5:1) on the strongest tint.
    function checkedText(tone) {
        const on = Qt.tint(bg, checkedFill("hover", tone))
        let c = Qt.color(toneBase(tone))
        for (let i = 0; i < 8 && contrast(c, on) < 4.5; ++i) c = Qt.tint(c, Qt.rgba(1, 1, 1, 0.25))
        return c
    }
    readonly property color good: "#46A758"
    readonly property color scrim: highContrast ? "#EB0B0D11" : "#CC0B0D11"

    // Translucent white fills over the dark UI, by role.
    // No fill, for a fill that fades: Qt mixes each channel on its own, so a wash of white fading to "transparent" (clear
    // black) would turn grey on the way.
    readonly property color clear: Qt.rgba(1, 1, 1, 0)
    readonly property color fillSubtle: Qt.rgba(1, 1, 1, 0.08)    // quiet resting tiles, row hover
    readonly property color fillControl: Qt.rgba(1, 1, 1, 0.10)   // resting buttons, tab hover
    readonly property color fillSelected: Qt.rgba(1, 1, 1, 0.16)  // selected while focus is elsewhere; hover
    readonly property color fillStrong: Qt.rgba(1, 1, 1, 0.24)    // button hover, focused quiet tile
    readonly property color track: Qt.rgba(1, 1, 1, 0.25)         // empty part of progress bars
    readonly property color trackLit: Qt.rgba(1, 1, 1, 0.5)   // the seek bar piece of the selected chapter
    readonly property color trackOnArt: Qt.rgba(0.5, 0.5, 0.5, 0.6)    // mid grey: black vanished on dark art, white on light; this shows on both
    // Notices floating over artwork (top left of Home): dark glass that
    // still shows on a dark backdrop.
    readonly property color glass: Qt.rgba(surfaceHi.r, surfaceHi.g, surfaceHi.b, 0.78)
    readonly property color hairline: outline        // thin borders on dark panels
    readonly property color inkOnLight: Qt.rgba(0, 0, 0, 0.6)     // secondary text on a lit (light) pill
    readonly property color dimVideo: "#99000000"                  // over the video, under a dialog
    readonly property color textShadow: "#60000000"                // raised text over artwork
    // The page background, see-through: bars and badges over content.
    function panel(alpha) { return Qt.rgba(bg.r, bg.g, bg.b, alpha) }

    // The library's categories (grid tabs, search filters, Move to), without "All".
    readonly property var categories: [{ k: "movies", t: qsTr("Movies") }, { k: "shows", t: qsTr("Series") },
                                       { k: "other", t: qsTr("Other") }]
    readonly property var allCategories: [{ k: "all", t: qsTr("All") }].concat(categories)
    // Home's tabs: Favorites first (when asked for), then All and the categories.
    function homeCategories(favorites) {
        return (favorites ? [{ k: "favorites", t: qsTr("Favorites") }] : [])
            .concat(allCategories)
    }

    // A metadata line (e.g. "2020 · 1h 25m · ★ 6.6 · Drama") as styled text:
    // the parts in the text colour, only the rating in the accent.
    function escapeHtml(s) { return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
    // The dot between the parts of a metadata line, with the same room on both sides everywhere. A part that has dots
    // of its own ("2010 · 2h 28m", as the library writes it) gets the same room, so no pair of neighbours sits closer.
    readonly property string metaSep: "&nbsp;&nbsp;&nbsp;·&nbsp;&nbsp;&nbsp;"
    // A piece of a styled line in the dim text colour.
    function mute(s) { return "<font color=\"" + textDim + "\">" + escapeHtml(s) + "</font>" }
    function metaPart(s) { return escapeHtml(s).split(" · ").join(metaSep) }
    function metaLine(first, rating, last) {
        const p = []
        if (first) p.push(metaPart(first))
        if (rating > 0) p.push("<font color=\"" + accent + "\">★ " + rating.toFixed(1) + "</font>")
        if (last) p.push(metaPart(last))
        return p.join(metaSep)
    }

    // The line under the logo for an episode, as StyledText: "S1:E3  Title
    // · ★ 7.8 · 12 Oct 1978 · 45m" (the rating only when there is one).
    function episodeLine(ep) {
        if (!ep) return ""
        let head = escapeHtml(ep.code || "")
        if (ep.episodeTitle) head += "&nbsp;&nbsp;" + escapeHtml(ep.episodeTitle)
        return [head,
            ep.rating > 0 ? "<font color=\"" + accent + "\">★ " + ep.rating.toFixed(1) + "</font>" : "",
            metaPart(episodeFacts(ep))].filter(function(s) { return s !== "" }).join(metaSep)
    }

    readonly property string font: "Inter"
    // --- Type ---
    // Five roles, each a Deck pixel size: caption 13, body 16, title 22, page 32, display 46. Weight, tracking and colour
    // go with the role (DESIGN.md, Typography).
    // Interface size (Settings → Appearance): a step (-0.1 to +0.2) from the base the viewing distance gives (1.0, 1.1 from
    // the couch), see DisplayInfo::textScaleFor. Main sets textScale. A role takes a share of that growth: small text all of it, since it is read from a
    // distance, big text less, since it is already big.
    property real textScale: 1.0
    function fs(v, share) { return Math.round(px(v) * Math.pow(textScale, share === undefined ? 1 : share)) }
    readonly property int fontCaption: fs(13)             // help lines, hints, badges, timecodes, metadata, caps labels
    readonly property int fontBody: fs(16)                // buttons, rows, values, descriptions, tabs
    readonly property int fontTitle: fs(22, 0.75)         // dialog, pane and section titles
    readonly property int fontPage: fs(32, 0.5)           // page titles (Settings, Search, Artwork, …)
    readonly property int fontDisplay: fs(46, 0.5)        // names without a logo, big digits
    // Letter spacing for all-caps labels, which read cramped without it.
    readonly property real capsSpacing: px(1)
    // Text roles (Label's `role`): size, weight, tracking and default colour, as Material's type scale. A screen picks a
    // role instead of setting the font by hand; colour and weight may still be set where a state needs it.
    readonly property var type: ({
        display: { size: fontDisplay, weight: Font.Bold, spacing: displaySpacing(fontDisplay), color: text },
        page: { size: fontPage, weight: Font.Bold, spacing: displaySpacing(fontPage), color: text },
        title: { size: fontTitle, weight: Font.DemiBold, spacing: displaySpacing(fontTitle), color: text },
        body: { size: fontBody, weight: Font.Normal, spacing: 0, color: text },
        caption: { size: fontCaption, weight: Font.Normal, spacing: 0, color: textDim },
        caps: { size: fontCaption, weight: Font.DemiBold, spacing: capsSpacing, color: textDim }
    })
    // Large text reads too loose at Inter's default spacing: tighten it by
    // 2% of the size (Inter's own size-specific tracking is about -0.02 em
    // from 22 px up). Body and smaller text stay at 0.
    function displaySpacing(size) { return -0.02 * size }

    // --- Space ---
    // Space follows type, more gently, in three tiers. `growth` is how much body text has grown over the Deck's 16 px
    // (screen scale × text size); a tier takes a share k of that growth: 1 + k × (growth - 1).
    //   pad:   inside a control (a button, a row, a chip, an icon's gap): k = 0.2, nearly static.
    //   gap:   between a title and its text, between rows, cards and columns: k = 0.6.
    //   space: page gutters, dialog padding, hero margins: k = 1, as much as the type.
    // Values are written on a 2 px grid (never 3 or 9) and come out as whole, even pixels, so halves (centring) stay
    // whole. `px()` stays for sizes that only follow the screen: covers, icons, bars, radii.
    readonly property real growth: scale * textScale
    function even(v) { return v <= 0 ? 0 : Math.max(2, 2 * Math.round(v / 2)) }
    function pad(v) { return even(v * (1 + 0.2 * (growth - 1))) }
    function gap(v) { return even(v * (1 + 0.6 * (growth - 1))) }
    function space(v) { return even(v * (1 + (growth - 1))) }
    // A control is a line of body text with pad(12) above and below: 44 px on the Deck, taller as the text grows.
    readonly property int lineBody: even(fontBody * 1.25)
    readonly property int controlH: lineBody + 2 * pad(12)
    // Tab pills and notice pills: a line of body text in a smaller pill than a button.
    readonly property int tabH: lineBody + 2 * pad(10)
    readonly property int pillH: lineBody + 2 * pad(6)
    // A badge or a count chip: a line of caption text in a pill.
    readonly property int chipH: even(fontCaption * 1.7)

    // TV safe area: 5% at the sides (Android TV's overscan margin) and 60 pt of 1080 at top and bottom (tvOS). Backdrops and video still fill the screen; text and controls stay in. Main sets it from Settings → Appearance.
    property real safeX: 0
    property real safeY: 0
    readonly property int gutter: even(Math.max(space(48), safeX))
    // Where content starts below the top edge. Button hints stay at the edge: on-demand help, not content.
    readonly property int edgeTop: even(Math.max(space(32), safeY))
    // Corner radii (Material 3's shape scale, from the sizes the app already used). A pill is height / 2.
    readonly property var shape: ({ xs: px(4), sm: px(8), md: px(12), lg: px(16) })
    readonly property int radius: shape.sm
    // Covers and artwork: a hint of rounding. Their rings and hold outlines sit 3 px outside, at this + 3.
    readonly property int coverRadius: shape.xs
    // The focused row of a list (Settings, panels, pickers): a fill, with the text left as it is. High contrast adds a light 2 px ring inside its edge, since the fill alone is faint. A row selected while focus is elsewhere, and a hovered one, stay dimmer than the focused row.
    readonly property color fillRow: Qt.rgba(1, 1, 1, 0.14)
    // Hover, a click's focus and a press are state layers of the text colour (focus by keys is fillRow).
    readonly property color fillRowSelected: layered("transparent", surfaceInk, "clickFocus")
    readonly property color fillRowHover: layered("transparent", surfaceInk, "hover")
    readonly property color fillRowPressed: layered(fillRow, surfaceInk, "pressed")
    readonly property color ringRow: Qt.rgba(textDim.r, textDim.g, textDim.b, 0.8)
    readonly property int ringRowWidth: highContrast ? even(px(2)) : 0
    // Settings rows get more room on bigger screens: 0 compact (a handheld), 1 comfortable (a TV up to about 1080p), 2 roomy (above). Main sets it.
    property int density: 0
    function densityFor(handheld, scale) { return handheld ? 0 : scale < 1.6 ? 1 : 2 }
    readonly property int formRowMin: controlH + pad([8, 16, 24][density])   // a row's least height
    readonly property int formRowPad: pad([10, 14, 18][density])             // above and below its label and help
    readonly property int formRowSpacing: pad([2, 4, 4][density])            // between label and help
    readonly property int navRowH: controlH + pad([2, 10, 16][density])      // a Settings category
    readonly property int anim: 90   // focus and state changes: quick enough to keep up with the D-pad
    // Durations in ms, named by what the motion is for (as Material 3 names its springs); two intents may share a value.
    // Leaving is quicker than arriving; small things are quicker than surfaces. `feedback` is `anim`. The Home backdrop
    // and title timeline has its own beats (below).
    readonly property var dur: ({
        feedback: 90,      // colour or opacity on focus, hover, press
        exitQuick: 100,    // small things leaving (a badge, a popup)
        exit: 120,         // surfaces leaving (a dialog, a panel, a page's content)
        enterQuick: 150,   // small things arriving or shifting
        enter: 180,        // surfaces arriving (a page, a dialog, the player's controls)
        change: 200,       // part of a screen changing in place (a size, a margin, a small fade)
        cursor: 120,       // the highlight moving in a list of rows
        cursorWide: 200,   // the highlight moving over covers or chapters
        scroll: 150,       // a view scrolling to the focus
        slide: 220,        // content swapped sideways (a tab, a season)
        travel: 250,       // a bar or card sliding into place
        fade: 250,         // a whole layer fading
        fadeSlow: 300,     // a big layer fading (the backdrop)
        travelSlow: 300,   // layout moving (the grid, Home's hero)
        entrance: 450,     // a page's hero arriving (the title page)
        stagger: 60,       // the step between parts that arrive one after another
        spin: 900,         // one turn of a spinner, one sweep of a shine
        pulse: 1400        // one breath of a placeholder
    })
    // How long A (or a press) is held to open a title's menu instead of the title.
    readonly property int holdTime: 550
    // The hold ring starts after this, so a tap does not flash it; a mouse click lasts longer than a key tap, so it waits longer.
    readonly property int ringDelay: 150
    readonly property int mouseRingDelay: 300
    // The mouse's hint bar waits for the pointer to rest on an item this long before it shows; after the pointer has left
    // every item for the grace time it waits again (crossing the gap between two tiles does not).
    readonly property int mouseHintDelay: 700
    readonly property int mouseHintGrace: 400
    // How long ◀▶ is held on the seek bar before it scrubs. Longer than a gamepad's repeat delay (380 ms), so one repeat cannot start it.
    readonly property int scrubDelay: 450
    // Player volume goes past 100% (mpv boosts quiet files). Every volume bar and ▲▼ step uses this as the top.
    readonly property int maxVolume: 130
    // Settings → Reduce motion: things that travel change in place. move(ms) is the duration for motion that travels, 0 when reduced.
    property bool reduceMotion: false
    function move(ms) { return reduceMotion ? 0 : ms }
    // Material 3 spring tokens (stiffness, damping ratio) for `Spring`. Spatial motion (size, position, scale) may overshoot a
    // little; effects (opacity, color) never do. Damping 0.9 is the calm default: a list must not wobble. `spatialFast` is
    // the playful one, for small things that answer a press.
    readonly property var spatial: ({ stiffness: 380, damping: 0.9 })
    readonly property var spatialFast: ({ stiffness: 800, damping: 0.6 })
    readonly property var spatialSlow: ({ stiffness: 200, damping: 0.9 })
    readonly property var effects: ({ stiffness: 1600, damping: 1 })
    readonly property var effectsFast: ({ stiffness: 3800, damping: 1 })
    // Modals, counted as they are asked for (Modal keeps them): one that opens as another closes takes its place
    // without a fade, so the backdrop stays up.
    property int modalsOpen: 0
    property double modalClosedAt: 0
    // Confident arrival for entrances (close to cubic-bezier(0.16, 1, 0.3, 1)).
    readonly property int enterEasing: Easing.OutQuint
    // One timeline for content that changes together (Home's backdrop and its title text). Focus feedback stays separate and immediate (anim).
    readonly property int beatOut: 120
    readonly property int beatIn: 300
    readonly property int beatSettle: 650

    // Stable colour for title cards without artwork.
    function tint(str) {
        let h = 0
        for (let i = 0; i < str.length; ++i)
            h = (h * 31 + str.charCodeAt(i)) % 360
        return Qt.hsla(h / 360, 0.45, 0.28, 1)
    }

    // The width a cover's picture is decoded at: a little over its size on screen, in whole pixels. Every Image of one
    // picture must ask the very same size to share it (ArtKeeper), and compiled and plain QML turn 172.5 into a pixel
    // differently, so it is never fractional.
    function coverDecodeWidth(shown, devicePixelRatio) { return Math.ceil(shown * 1.15 * devicePixelRatio) }

    // Keeps a ListModel of {uid} in step with a JS array. Delegates read their data by index, so when only values change the view keeps its delegates, focus and scroll. Titles that come or go (a filter) are inserted or removed alone, so the covers that stay are not rebuilt (they would blink); another order rewrites the keys in place. Returns true when the model changed.
    function syncKeys(model, arr, keyFn) {
        return syncKeyList(model, arr.map(keyFn))
    }
    // The same from the keys alone (a CardList has them without converting its cards).
    // A whole new list (another tab): one reset is cheaper than matching a thousand keys, and the view starts at the top anyway.
    function resetKeyList(model, want) {
        model.clear()
        model.append(want.map(function(u) { return { uid: u } }))
    }
    // Another tab's titles in the same grid: the rows are rewritten in place, so the covers on screen are given new titles
    // instead of being made again, and the rest comes or goes in one step (a thousand single steps froze the slide).
    function replaceKeyList(model, want) {
        const both = Math.min(model.count, want.length)
        for (let i = 0; i < both; ++i) model.setProperty(i, "uid", want[i])
        if (model.count > both) model.remove(both, model.count - both)
        else if (want.length > both) model.append(want.slice(both).map(function(u) { return { uid: u } }))
    }
    function syncKeyList(model, want) {
        const have = []
        for (let i = 0; i < model.count; ++i) have.push(model.get(i).uid)
        if (have.length === want.length && have.every(function(u, i) { return u === want[i] }))
            return false
        const inHave = new Set(have), inWant = new Set(want)
        const kept = have.filter(function(u) { return inWant.has(u) })
        const stays = want.filter(function(u) { return inHave.has(u) })
        if (kept.length === stays.length && kept.every(function(u, i) { return u === stays[i] })) {
            // Same order: take out what went, then put each new title in its place.
            for (let i = have.length - 1; i >= 0; --i)
                if (!inWant.has(have[i])) model.remove(i)
            for (let i = 0; i < want.length; ++i)
                if (i >= model.count || model.get(i).uid !== want[i]) model.insert(i, { uid: want[i] })
            return true
        }
        for (let i = 0; i < want.length; ++i) {
            if (i >= model.count) model.append({ uid: want[i] })
            else if (model.get(i).uid !== want[i]) model.setProperty(i, "uid", want[i])
        }
        if (model.count > want.length) model.remove(want.length, model.count - want.length)
        return true
    }
    // syncKeys for a view: after a rebuild the view keeps its place, by key, or by position when that key is gone.
    function syncView(view, model, arr, keyFn) { return syncViewKeys(view, model, arr.map(keyFn)) }
    function syncViewKeys(view, model, want) {
        const was = view.currentIndex
        const keep = was >= 0 && was < model.count ? model.get(was).uid : ""
        if (!syncKeyList(model, want)) return false
        const at = keep === "" ? -1 : want.indexOf(keep)
        view.currentIndex = want.length === 0 ? -1 : at >= 0 ? at : Math.max(0, Math.min(was, want.length - 1))
        return true
    }
    // A grid or list starts again from its first title, at once (not scrolled there): after a filter or a sort, where the old place means nothing.
    function toStart(view) {
        atOnce(view, function() {
            view.currentIndex = view.count > 0 ? 0 : -1
            view.contentY = view.originY - view.topMargin
        })
    }
    // Runs f with the view's glide off. A FocusList says so with `jumping`, which keeps its duration bound to Reduce motion.
    function atOnce(view, f) {
        if (view.jumping !== undefined) {
            view.jumping = true
            f()
            view.jumping = false
            return
        }
        const duration = view.highlightMoveDuration
        view.highlightMoveDuration = 0
        f()
        view.highlightMoveDuration = duration
    }
    // Shows tile `index` `at` pixels from the list's left, clamped to its ends, at once. positionViewAtIndex ignores the list's margins, so it cannot be used.
    function placeAt(list, index, tileW, count, at) {
        atOnce(list, function() {
            list.currentIndex = index
            const step = tileW + list.spacing
            const span = count * step - list.spacing
            list.contentX = Math.max(-list.leftMargin, Math.min(index * step - at, span + list.rightMargin - list.width))
        })
    }
    function cardKey(c) { return c.type + ":" + c.id }
    // The value after (dir 1) or before (dir -1) `value` in `list`, wrapping:
    // what ◀ ▶ does on a setting.
    function cycle(list, value, dir) {
        let i = list.indexOf(value)
        return list[(i + dir + list.length) % list.length]
    }

    // One typed character that starts a search: a letter or a digit. Cased scripts by their case; scripts without case
    // (Chinese, Japanese, Korean) by their blocks, as this JavaScript has no Unicode letter class.
    function startsSearch(t) {
        if (t.length !== 1) return false
        const c = t.charCodeAt(0)
        return t.toLowerCase() !== t.toUpperCase() || (t >= "0" && t <= "9") || (c >= 0x3041 && c <= 0x9fff && c !== 0x30fb)
            || (c >= 0xac00 && c <= 0xd7a3) || (c >= 0xf900 && c <= 0xfaff)
    }

    // A count in a narrow column: 999, 57k, 1.2M, 99M (one decimal below 10M).
    function shortCount(n) {
        if (n < 1000) return String(n)
        if (Math.round(n / 1000) < 1000) return Math.round(n / 1000) + "k"
        const m = n / 1000000
        return (m < 9.95 ? String(Math.round(m * 10) / 10) : String(Math.round(m))) + "M"
    }

    function formatSize(bytes) {
        if (bytes >= 1073741824) return (bytes / 1073741824).toFixed(1) + " GB"
        if (bytes >= 1048576) return Math.round(bytes / 1048576) + " MB"
        return Math.max(1, Math.round(bytes / 1024)) + " KB"
    }

    // "1978-10-12" → "12 Oct 1978" (empty for a missing or partial date).
    function formatDate(iso) {
        if (!iso || iso.length < 10) return ""
        const d = Date.fromLocaleString(Qt.locale("C"), iso.slice(0, 10), "yyyy-MM-dd")
        return isNaN(d.getTime()) ? "" : d.toLocaleDateString(Qt.locale(), "d MMM yyyy")
    }
    // An episode's date and runtime: "12 Oct 1978 · 7m".
    function joinFacts(list) { return list.filter(function(s) { return !!s }).join(" · ") }
    // A movie's version, on its tile: "1080p · 14.0 GB", and under it "2h 31m · Extended". The cut can be long and explains
    // the length, so it isn't on the first line, where it would push the size out.
    function versionTitle(v) {
        const known = v.quality || v.edition
        return joinFacts([known ? v.quality : v.code, v.bytes > 0 ? formatSize(v.bytes) : ""]) || v.code || ""
    }
    function versionFacts(v) { return joinFacts([v.runtime, v.edition]) }
    // In the list of what to delete, the drive matters too.
    function versionChoice(v) {
        return joinFacts([versionTitle(v), v.drive || qsTr("Internal"), v.hidden ? qsTr("Hidden") : "", v.edition])
    }
    function episodeFacts(ep) {
        if (!ep) return ""
        return [formatDate(ep.airDate), ep.runtime || ""].filter(function(s) { return s !== "" }).join(" · ")
    }

    // The same time in words, for a screen reader: "1 hour, 2 minutes, 3 seconds".
    function spokenTime(sec) {
        sec = Math.floor(sec > 0 ? sec : 0)
        const h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60), s = sec % 60
        const parts = []
        if (h > 0) parts.push((h === 1 ? qsTr("%1 hour") : qsTr("%1 hours")).arg(h))
        if (m > 0) parts.push((m === 1 ? qsTr("%1 minute") : qsTr("%1 minutes")).arg(m))
        if (s > 0 || parts.length === 0) parts.push((s === 1 ? qsTr("%1 second") : qsTr("%1 seconds")).arg(s))
        return parts.join(", ")
    }

    function formatTime(sec) {
        if (!(sec > 0)) sec = 0
        sec = Math.floor(sec)
        let h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60), s = sec % 60
        const mm = (h > 0 && m < 10 ? "0" : "") + m
        return (h > 0 ? h + ":" : "") + mm + ":" + (s < 10 ? "0" : "") + s
    }
}
