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
    readonly property color textDim: "#A3ACB9"
    // A notch brighter than textDim, for body text read over artwork (a
    // title's description), where the dim grey got lost.
    readonly property color textSoft: "#BEC5CF"
    // 5.4:1 on bg, 4.8:1 on surface: small metadata and captions use it.
    readonly property color textFaint: "#7E8796"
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
        for (var i = 0; i < accents.length; ++i) if (accents[i].k === k) return accents[i]
        return accents[0]
    }
    readonly property color accent: accentEntry(accentName).c
    // Text on accent-coloured surfaces: whichever of dark or white has the
    // higher contrast with the accent (dark for all the current accents).
    readonly property color accentInk: "#1A1205"
    readonly property color accentText: contrast(accentInk, accent) >= contrast("white", accent) ? accentInk : "white"

    // WCAG relative luminance and contrast ratio.
    function luminance(c) {
        var col = Qt.color(c)
        function ch(v) { return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * ch(col.r) + 0.7152 * ch(col.g) + 0.0722 * ch(col.b)
    }
    function contrast(a, b) {
        var la = luminance(a), lb = luminance(b)
        return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05)
    }
    readonly property color danger: "#E5484D"        // red text and icons
    readonly property color dangerFill: "#D13438"    // filled buttons: white label at 4.9:1
    readonly property color good: "#46A758"
    readonly property color scrim: "#CC0B0D11"

    // Translucent white fills over the dark UI, by role.
    readonly property color fillSubtle: Qt.rgba(1, 1, 1, 0.08)    // quiet resting tiles, row hover
    readonly property color fillControl: Qt.rgba(1, 1, 1, 0.10)   // resting buttons, tab hover
    readonly property color fillSelected: Qt.rgba(1, 1, 1, 0.16)  // selected while focus is elsewhere; hover
    readonly property color fillStrong: Qt.rgba(1, 1, 1, 0.24)    // button hover, focused quiet tile
    readonly property color track: Qt.rgba(1, 1, 1, 0.25)         // empty part of progress bars
    readonly property color trackOnArt: Qt.rgba(0, 0, 0, 0.45)    // the same over covers and stills
    // Notices floating over artwork (top left of Home): dark glass that
    // still shows on a dark backdrop.
    readonly property color glass: Qt.rgba(surfaceHi.r, surfaceHi.g, surfaceHi.b, 0.78)
    readonly property color hairline: Qt.rgba(1, 1, 1, 0.12)      // thin borders on dark panels
    readonly property color inkOnLight: Qt.rgba(0, 0, 0, 0.6)     // secondary text on a lit (light) row or pill
    readonly property color dimVideo: "#99000000"                  // over the video, under a dialog
    readonly property color textShadow: "#60000000"                // raised text over artwork
    // The page background, see-through: bars and badges over content.
    function panel(alpha) { return Qt.rgba(bg.r, bg.g, bg.b, alpha) }

    // The library's categories (grid tabs, search filters, Move to), without "All".
    readonly property var categories: [{ k: "movies", t: qsTr("Movies") }, { k: "shows", t: qsTr("Series") },
                                       { k: "other", t: qsTr("Other") }]
    readonly property var allCategories: [{ k: "all", t: qsTr("All") }].concat(categories)

    // A metadata line (e.g. "2020 · 1h 25m · ★ 6.6 · Drama") as styled text:
    // the parts in the text colour, only the rating in the accent.
    function escapeHtml(s) { return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
    function metaLine(first, rating, last) {
        var p = []
        if (first) p.push(escapeHtml(first))
        if (rating > 0) p.push("<font color=\"" + accent + "\">★ " + rating.toFixed(1) + "</font>")
        if (last) p.push(escapeHtml(last))
        return p.join("&nbsp;&nbsp;&nbsp;·&nbsp;&nbsp;&nbsp;")
    }

    // The line under the logo for an episode, as StyledText: "S1:E3  Title
    // · ★ 7.8 · 12 Oct 1978 · 45m" (the rating only when there is one).
    function episodeLine(ep) {
        if (!ep) return ""
        var head = escapeHtml(ep.code || "")
        if (ep.episodeTitle) head += "&nbsp;&nbsp;" + escapeHtml(ep.episodeTitle)
        return [head,
            ep.rating > 0 ? "<font color=\"" + accent + "\">★ " + ep.rating.toFixed(1) + "</font>" : "",
            escapeHtml(episodeFacts(ep))].filter(function(s) { return s !== "" }).join("&nbsp;&nbsp;&nbsp;·&nbsp;&nbsp;&nbsp;")
    }

    readonly property string font: "Inter"
    // Text size on top of the layout's scale: 1 on the Deck, larger on a TV
    // read from across a room (Main sets it from Settings → Text size). On
    // a 1080p TV, Larger puts body text at ~28 px, near tvOS's 29 pt minimum.
    property real textScale: 1.0
    function fs(v) { return Math.round(px(v) * textScale) }
    readonly property int fontCaption: fs(12)   // badges, metadata under covers, timecodes
    readonly property int fontSmall: fs(13)
    readonly property int fontBody: fs(16)
    readonly property int fontTitle: fs(22)
    readonly property int fontPage: fs(32)      // page titles (Settings, Search, Artwork, …)
    // Title names without a logo: at least 1.15× even on the Deck, where the
    // name has to carry the hero the way a logo would; Larger on a TV as is.
    readonly property int fontHero: Math.round(px(40) * Math.max(textScale, 1.15))
    // Letter spacing for all-caps labels, which read cramped without it.
    readonly property real capsSpacing: px(1)
    // Large text reads too loose at Inter's default spacing: tighten it by
    // 2% of the size (Inter's own size-specific tracking is about -0.02 em
    // from 22 px up). Body and smaller text stay at 0.
    function displaySpacing(size) { return -0.02 * size }

    // TV safe area (Apple's tvOS guide: content 60 pt from the top and
    // bottom, 80 pt from the sides of a 1920×1080 picture), for TVs that
    // crop the edges. Main sets it from Settings → Appearance → TV safe area
    // (Auto: on when the picture isn't on the Deck's own screen).
    // Backdrops and video still fill the screen; text and controls keep in.
    property real safeX: 0
    property real safeY: 0
    readonly property int gutter: Math.round(Math.max(px(48), safeX))
    // Where content starts below the top edge. (The button hints along the
    // bottom stay at the edge: they're on-demand help, not content.)
    readonly property int edgeTop: Math.round(Math.max(px(32), safeY))
    readonly property int radius: px(8)
    // Covers, stills and artwork: just a hint of rounding (their rings and
    // hold outlines sit 3 px outside, at this + 3).
    readonly property int coverRadius: px(4)
    readonly property int anim: 160
    // How long A (or a press) is held to open a title's menu instead of the title.
    readonly property int holdTime: 550
    // How long ◀▶ is held on the seek bar before it scrubs instead of jumping
    // 10 s. More than a gamepad's repeat delay (380 ms), so one repeat can't start it.
    readonly property int scrubDelay: 450
    // Player volume goes past 100% (mpv boosts quiet files); every volume
    // bar and the ▲▼ steps use this as their top.
    readonly property int maxVolume: 130
    // Settings → Reduce motion: things that slide, pop or grow change in
    // place instead; fades and feedback stay. move(ms) is the duration for
    // motion that travels, 0 when reduced.
    property bool reduceMotion: false
    function move(ms) { return reduceMotion ? 0 : ms }
    // Confident arrival for entrances (close to cubic-bezier(0.16, 1, 0.3, 1)).
    readonly property int enterEasing: Easing.OutQuint
    // One timeline for content that changes together (Home's backdrop and
    // its title text): out quickly, in at the standard pace, the backdrop
    // settling over the longer one. Focus feedback (zoom, ring) stays
    // separate and immediate (anim).
    readonly property int beatOut: 120
    readonly property int beatIn: 300
    readonly property int beatSettle: 650

    // Stable colour for title cards without artwork.
    function tint(str) {
        var h = 0
        for (var i = 0; i < str.length; ++i)
            h = (h * 31 + str.charCodeAt(i)) % 360
        return Qt.hsla(h / 360, 0.45, 0.28, 1)
    }

    // Keep a ListModel of {uid} in step with a JS array. Delegates read their
    // data from the array by index, so when only values change (metadata
    // streaming in) the view keeps its delegates, focus and scroll position.
    // Returns true when the model had to be rebuilt.
    function syncKeys(model, arr, keyFn) {
        var same = model.count === arr.length
        for (var i = 0; same && i < arr.length; ++i)
            if (model.get(i).uid !== keyFn(arr[i])) same = false
        if (same)
            return false
        model.clear()
        // One append for all rows: views then rebuild once, not per row.
        model.append(arr.map(function(c) { return { uid: keyFn(c) } }))
        return true
    }
    // syncKeys for a view: when the model had to be rebuilt (the view then
    // goes back to its first item), the view keeps its place: on the same
    // title (by key), or at the same position when that title is gone.
    function syncView(view, model, arr, keyFn) {
        var was = view.currentIndex
        var keep = was >= 0 && was < model.count ? model.get(was).uid : ""
        if (!syncKeys(model, arr, keyFn)) return false
        var at = -1
        for (var j = 0; keep !== "" && at < 0 && j < arr.length; ++j)
            if (keyFn(arr[j]) === keep) at = j
        view.currentIndex = arr.length === 0 ? -1 : at >= 0 ? at : Math.max(0, Math.min(was, arr.length - 1))
        return true
    }
    // Shows tile `index` of a horizontal list `at` pixels from its left, as
    // far as the list's ends allow, at once (positionViewAtIndex ignores the
    // list's margins: the tile sat half off screen, then jumped on a move).
    function placeAt(list, index, tileW, count, at) {
        var duration = list.highlightMoveDuration
        list.highlightMoveDuration = 0
        list.currentIndex = index
        var step = tileW + list.spacing
        var span = count * step - list.spacing
        list.contentX = Math.max(-list.leftMargin, Math.min(index * step - at, span + list.rightMargin - list.width))
        list.highlightMoveDuration = duration
    }
    function cardKey(c) { return c.type + ":" + c.id }
    // The value after (dir 1) or before (dir -1) `value` in `list`, wrapping:
    // what ◀ ▶ does on a setting.
    function cycle(list, value, dir) {
        var i = list.indexOf(value)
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
        var d = Date.fromLocaleString(Qt.locale("C"), iso.slice(0, 10), "yyyy-MM-dd")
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
        var h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60), s = sec % 60
        var mm = (h > 0 && m < 10 ? "0" : "") + m
        return (h > 0 ? h + ":" : "") + mm + ":" + (s < 10 ? "0" : "") + s
    }
}
