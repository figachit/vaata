pragma Singleton
import QtQuick

QtObject {
    // UI scale relative to the Deck's 1280x800 screen; set by Main.qml.
    property real scale: 1.0
    function px(v) { return Math.round(v * scale) }

    readonly property color bg: "#0B0D11"
    readonly property color surface: "#161A21"
    readonly property color surfaceHi: "#222833"
    readonly property color text: "#F2F4F7"
    // High contrast (Settings, Appearance): each text level steps up one, lines and the focus ring get stronger, shading over art darker.
    property bool highContrast: false
    readonly property color textDim: highContrast ? text : "#A3ACB9"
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
    readonly property color accent: accentEntry(accentName).c
    // Text on accent-coloured surfaces: whichever of dark or white has the
    // higher contrast with the accent (dark for all the current accents).
    readonly property color accentInk: "#1A1205"
    readonly property color accentText: contrast(accentInk, accent) >= contrast("white", accent) ? accentInk : "white"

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
    readonly property color danger: "#E5484D"        // red text and icons
    readonly property color dangerFill: "#D13438"    // filled buttons: white label at 4.9:1
    readonly property color good: "#46A758"
    readonly property color scrim: highContrast ? "#EB0B0D11" : "#CC0B0D11"

    // Translucent white fills over the dark UI, by role.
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
    readonly property color hairline: Qt.rgba(1, 1, 1, highContrast ? 0.28 : 0.12)      // thin borders on dark panels
    readonly property color inkOnLight: Qt.rgba(0, 0, 0, 0.6)     // secondary text on a lit (light) pill
    readonly property color dimVideo: "#99000000"                  // over the video, under a dialog
    readonly property color textShadow: "#60000000"                // raised text over artwork
    // The page background, see-through: bars and badges over content.
    function panel(alpha) { return Qt.rgba(bg.r, bg.g, bg.b, alpha) }

    // The library's categories (grid tabs, search filters, Move to), without "All".
    readonly property var categories: [{ k: "movies", t: qsTr("Movies") }, { k: "shows", t: qsTr("Series") },
                                       { k: "other", t: qsTr("Other") }]
    readonly property var allCategories: [{ k: "all", t: qsTr("All") }].concat(categories)
    // Home's tabs: Favorites first while there are any, All (unless hidden), then the categories.
    function homeCategories(favorites, hideAll) {
        return (favorites ? [{ k: "favorites", t: qsTr("Favorites") }] : [])
            .concat(hideAll ? [] : [{ k: "all", t: qsTr("All") }])
            .concat(categories)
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
    readonly property int radius: px(8)
    // Covers and artwork: a hint of rounding. Their rings and hold outlines sit 3 px outside, at this + 3.
    readonly property int coverRadius: px(4)
    // The focused row of a list (Settings, panels, pickers): a fill, with the text left as it is. High contrast adds a light 2 px ring inside its edge, since the fill alone is faint. A row selected while focus is elsewhere, and a hovered one, stay dimmer than the focused row.
    readonly property color fillRow: Qt.rgba(1, 1, 1, 0.14)
    readonly property color fillRowSelected: fillSubtle
    readonly property color fillRowHover: Qt.rgba(1, 1, 1, 0.05)
    readonly property color ringRow: Qt.rgba(textDim.r, textDim.g, textDim.b, 0.8)
    readonly property int ringRowWidth: highContrast ? even(px(2)) : 0
    // Settings rows get more room on bigger screens: 0 compact (a handheld), 1 comfortable (a TV up to about 1080p), 2 roomy (above). Main sets it.
    property int density: 0
    function densityFor(handheld, scale) { return handheld ? 0 : scale < 1.6 ? 1 : 2 }
    readonly property int formRowMin: controlH + pad([8, 16, 24][density])   // a row's least height
    readonly property int formRowPad: pad([10, 14, 18][density])             // above and below its label and help
    readonly property int formRowSpacing: pad([2, 4, 4][density])            // between label and help
    readonly property int navRowH: controlH + pad([2, 10, 16][density])      // a Settings category
    readonly property int anim: 160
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

    // Keeps a ListModel of {uid} in step with a JS array. Delegates read their data by index, so when only values change the view keeps its delegates, focus and scroll. Returns true when the model was rebuilt.
    function syncKeys(model, arr, keyFn) {
        let same = model.count === arr.length
        for (let i = 0; same && i < arr.length; ++i)
            if (model.get(i).uid !== keyFn(arr[i])) same = false
        if (same)
            return false
        model.clear()
        // One append for all rows: views then rebuild once, not per row.
        model.append(arr.map(function(c) { return { uid: keyFn(c) } }))
        return true
    }
    // syncKeys for a view: after a rebuild the view keeps its place, by key, or by position when that key is gone.
    function syncView(view, model, arr, keyFn) {
        const was = view.currentIndex
        const keep = was >= 0 && was < model.count ? model.get(was).uid : ""
        if (!syncKeys(model, arr, keyFn)) return false
        let at = -1
        for (let j = 0; keep !== "" && at < 0 && j < arr.length; ++j)
            if (keyFn(arr[j]) === keep) at = j
        view.currentIndex = arr.length === 0 ? -1 : at >= 0 ? at : Math.max(0, Math.min(was, arr.length - 1))
        return true
    }
    // Shows tile `index` `at` pixels from the list's left, clamped to its ends, at once. positionViewAtIndex ignores the list's margins, so it cannot be used.
    function placeAt(list, index, tileW, count, at) {
        const duration = list.highlightMoveDuration
        list.highlightMoveDuration = 0
        list.currentIndex = index
        const step = tileW + list.spacing
        const span = count * step - list.spacing
        list.contentX = Math.max(-list.leftMargin, Math.min(index * step - at, span + list.rightMargin - list.width))
        list.highlightMoveDuration = duration
    }
    function cardKey(c) { return c.type + ":" + c.id }
    // The value after (dir 1) or before (dir -1) `value` in `list`, wrapping:
    // what ◀ ▶ does on a setting.
    function cycle(list, value, dir) {
        let i = list.indexOf(value)
        return list[(i + dir + list.length) % list.length]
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
    function episodeFacts(ep) {
        if (!ep) return ""
        return [formatDate(ep.airDate), ep.runtime || ""].filter(function(s) { return s !== "" }).join(" · ")
    }

    function formatTime(sec) {
        if (!(sec > 0)) sec = 0
        sec = Math.floor(sec)
        let h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60), s = sec % 60
        const mm = (h > 0 && m < 10 ? "0" : "") + m
        return (h > 0 ? h + ":" : "") + mm + ":" + (s < 10 ? "0" : "") + s
    }
}
