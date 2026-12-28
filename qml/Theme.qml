pragma Singleton
import QtQuick

QtObject {
    property real scale: 1.0
    function px(v) { return Math.round(v * scale) }

    // QML takes "onSurface" for a signal handler, so it is surfaceInk.
    readonly property color surfaceContainerLowest: "#0B0D11"
    readonly property color surfaceContainerLow: "#161A21"
    readonly property color surfaceContainerHigh: "#222833"
    readonly property color surfaceContainerHighest: Qt.tint(surfaceContainerHigh, Qt.rgba(1, 1, 1, 0.08))
    readonly property color surfaceInk: "#F2F4F7"
    readonly property color surfaceInkVariant: highContrast ? surfaceInk : "#A3ACB9"
    readonly property color outline: Qt.rgba(1, 1, 1, highContrast ? 0.28 : 0.12)
    readonly property color primary: accentEntry(accentName).c
    readonly property color primaryInk: contrast(accentInk, primary) >= contrast("white", primary) ? accentInk : "white"
    readonly property color error: "#E5484D"
    function stateOpacity(look) {
        return look === "hover" ? 0.08 : look === "clickFocus" || look === "pressed" || look === "pointerPressed" ? 0.10
             : look === "dragged" ? 0.16 : 0
    }
    // Qt.tint would mix in the black of a transparent base.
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
    property bool highContrast: false
    readonly property color textDim: surfaceInkVariant
    readonly property color textSoft: highContrast ? text : "#BEC5CF"
    // 5.4:1 on bg, 4.8:1 on surface.
    readonly property color textFaint: highContrast ? "#BEC5CF" : "#7E8796"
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
    readonly property color accentInk: "#1A1205"
    readonly property color accentText: primaryInk

    function luminance(c) {
        const col = Qt.color(c)
        function ch(v) { return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * ch(col.r) + 0.7152 * ch(col.g) + 0.0722 * ch(col.b)
    }
    function contrast(a, b) {
        let la = luminance(a), lb = luminance(b)
        return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05)
    }
    readonly property color danger: error
    readonly property color dangerFill: "#D13438"    // white label at 4.9:1
    // Pressed is a step darker, or lighter where the label would fall under 4.5:1. tst_theme checks every accent.
    function toneRoles(tone) {
        const c = tone === "accent" ? accent : tone === "danger" ? dangerFill : text
        const on = tone === "accent" ? accentText : tone === "danger" ? "white" : bg
        const darker = Qt.tint(c, Qt.rgba(0, 0, 0, 0.15))
        return { container: c, on: on, rest: tone === "danger" ? danger : text,
                 pressed: contrast(on, darker) >= 4.5 ? darker : Qt.tint(c, Qt.rgba(1, 1, 1, 0.2)) }
    }
    function checkedTone(tone) { return tone === "danger" || tone === "accent" ? tone : "neutral" }
    function toneBase(tone) { return tone === "danger" ? danger : tone === "accent" ? accent : text }
    function checkedFill(look, tone) {
        const a = Qt.color(toneBase(tone))
        const n = checkedTone(tone) === "neutral"
        return Qt.rgba(a.r, a.g, a.b, look === "disabled" ? (n ? 0.12 : 0.08)
                                    : look === "hover" || look === "pointerPressed" || look === "clickFocus" ? (n ? 0.42 : 0.26)
                                    : (n ? 0.34 : 0.16))
    }
    function checkedText(tone) {
        const on = Qt.tint(bg, checkedFill("hover", tone))
        let c = Qt.color(toneBase(tone))
        for (let i = 0; i < 8 && contrast(c, on) < 4.5; ++i) c = Qt.tint(c, Qt.rgba(1, 1, 1, 0.25))
        return c
    }
    readonly property color good: "#46A758"
    readonly property color scrim: highContrast ? "#EB0B0D11" : "#CC0B0D11"

    // Not "transparent": that is clear black, and a fade to it turns grey.
    readonly property color clear: Qt.rgba(1, 1, 1, 0)
    readonly property color fillSubtle: Qt.rgba(1, 1, 1, 0.08)
    readonly property color fillControl: Qt.rgba(1, 1, 1, 0.10)
    readonly property color fillSelected: Qt.rgba(1, 1, 1, 0.16)
    readonly property color fillStrong: Qt.rgba(1, 1, 1, 0.24)
    readonly property color track: Qt.rgba(1, 1, 1, 0.25)
    readonly property color trackLit: Qt.rgba(1, 1, 1, 0.5)
    readonly property color trackOnArt: Qt.rgba(0.5, 0.5, 0.5, 0.6)    // mid grey shows on both dark and light art
    readonly property color glass: Qt.rgba(surfaceHi.r, surfaceHi.g, surfaceHi.b, 0.78)
    readonly property color hairline: outline
    readonly property color inkOnLight: Qt.rgba(0, 0, 0, 0.6)
    readonly property color dimVideo: "#99000000"
    readonly property color textShadow: "#60000000"
    function panel(alpha) { return Qt.rgba(bg.r, bg.g, bg.b, alpha) }

    readonly property var categories: [{ k: "movies", t: qsTr("Movies") }, { k: "shows", t: qsTr("Series") },
                                       { k: "other", t: qsTr("Other") }]
    readonly property var allCategories: [{ k: "all", t: qsTr("All") }].concat(categories)
    function countText(section, n) {
        switch (section) {
        case "movies": return n === 1 ? qsTr("1 movie") : qsTr("%1 movies").arg(n)
        case "shows": return n === 1 ? qsTr("1 series") : qsTr("%1 series").arg(n)
        }
        return n === 1 ? qsTr("1 other video") : qsTr("%1 other videos").arg(n)
    }
    function showName(show) {
        switch (show) {
        case "unwatched": return qsTr("Unwatched")
        case "watched": return qsTr("Watched")
        case "favorites": return qsTr("Favorites")
        }
        return qsTr("All")
    }
    function underName(minutes) { return minutes === 40 ? qsTr("Shorts") : qsTr("Under %1 min").arg(minutes) }
    // Its own name, else one made from its filters.
    function tabName(tab) {
        if (tab.id === "all") return qsTr("All")
        if (tab.name) return tab.name
        const o = tab.opts || {}, parts = []
        function few(list) { return list.length > 2 ? list[0] + " +" + (list.length - 1) : list.join(", ") }
        if (o.show) parts.push(showName(o.show))
        if (o.genres && o.genres.length > 0) parts.push(few(o.genres))
        if (o.decades && o.decades.length > 0) parts.push(few(o.decades.map(function(d) { return d + "s" })))
        if (o.under > 0) parts.push(underName(o.under))
        return parts.length > 0 ? parts.join(", ") : qsTr("New collection")
    }

    function escapeHtml(s) { return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
    readonly property string metaSep: "&nbsp;&nbsp;&nbsp;·&nbsp;&nbsp;&nbsp;"
    function mute(s) { return "<font color=\"" + textDim + "\">" + escapeHtml(s) + "</font>" }
    function metaPart(s) { return escapeHtml(s).split(" · ").join(metaSep) }
    function metaLine(first, rating, last) {
        const p = []
        if (first) p.push(metaPart(first))
        if (rating > 0) p.push("<font color=\"" + accent + "\">★ " + rating.toFixed(1) + "</font>")
        if (last) p.push(metaPart(last))
        return p.join(metaSep)
    }

    function episodeLine(ep) {
        if (!ep) return ""
        let head = escapeHtml(ep.code || "")
        if (ep.episodeTitle) head += "&nbsp;&nbsp;" + escapeHtml(ep.episodeTitle)
        return [head,
            ep.rating > 0 ? "<font color=\"" + accent + "\">★ " + ep.rating.toFixed(1) + "</font>" : "",
            metaPart(episodeFacts(ep))].filter(function(s) { return s !== "" }).join(metaSep)
    }

    readonly property string font: "Inter"
    // Small text takes all of the growth, big text less (DESIGN.md, Typography).
    property real textScale: 1.0
    function fs(v, share) { return Math.round(px(v) * Math.pow(textScale, share === undefined ? 1 : share)) }
    readonly property int fontCaption: fs(13)
    readonly property int fontBody: fs(16)
    readonly property int fontTitle: fs(22, 0.75)
    readonly property int fontPage: fs(32, 0.5)
    readonly property int fontDisplay: fs(46, 0.5)
    readonly property real capsSpacing: px(1)
    readonly property var type: ({
        display: { size: fontDisplay, weight: Font.Bold, spacing: displaySpacing(fontDisplay), color: text },
        page: { size: fontPage, weight: Font.Bold, spacing: displaySpacing(fontPage), color: text },
        title: { size: fontTitle, weight: Font.DemiBold, spacing: displaySpacing(fontTitle), color: text },
        body: { size: fontBody, weight: Font.Normal, spacing: 0, color: text },
        caption: { size: fontCaption, weight: Font.Normal, spacing: 0, color: textDim },
        caps: { size: fontCaption, weight: Font.DemiBold, spacing: capsSpacing, color: textDim }
    })
    // Large text reads too loose at Inter's default: -0.02 em from 22 px up.
    function displaySpacing(size) { return -0.02 * size }

    // pad (inside a control) grows least, space (gutters) as much as the type. All whole, even pixels. `px()` only
    // follows the screen.
    readonly property real growth: scale * textScale
    function even(v) { return v <= 0 ? 0 : Math.max(2, 2 * Math.round(v / 2)) }
    function pad(v) { return even(v * (1 + 0.2 * (growth - 1))) }
    function gap(v) { return even(v * (1 + 0.6 * (growth - 1))) }
    function space(v) { return even(v * (1 + (growth - 1))) }
    readonly property int lineBody: even(fontBody * 1.25)
    readonly property int controlH: lineBody + 2 * pad(12)
    readonly property int tabH: lineBody + 2 * pad(10)
    readonly property int pillH: lineBody + 2 * pad(6)
    readonly property int chipH: even(fontCaption * 1.7)

    // 5% at the sides (Android TV) and 60 of 1080 at top and bottom (tvOS).
    property real safeX: 0
    property real safeY: 0
    readonly property int gutter: even(Math.max(space(48), safeX))
    readonly property int hintStrip: px(60)
    readonly property int edgeTop: even(Math.max(space(32), safeY))
    readonly property var shape: ({ xs: px(4), sm: px(8), md: px(12), lg: px(16) })
    readonly property int radius: shape.sm
    readonly property int coverRadius: shape.xs
    // High contrast adds a ring: the fill alone is faint.
    readonly property color fillRow: Qt.rgba(1, 1, 1, 0.14)
    readonly property color fillRowSelected: layered("transparent", surfaceInk, "clickFocus")
    readonly property color fillRowHover: layered("transparent", surfaceInk, "hover")
    readonly property color fillRowPressed: layered(fillRow, surfaceInk, "pressed")
    readonly property color ringRow: Qt.rgba(textDim.r, textDim.g, textDim.b, 0.8)
    readonly property int ringRowWidth: highContrast ? even(px(2)) : 0
    property int density: 0
    function densityFor(handheld, scale) { return handheld ? 0 : scale < 1.6 ? 1 : 2 }
    readonly property int formRowMin: controlH + pad([8, 16, 24][density])
    readonly property int formRowPad: pad([10, 14, 18][density])
    readonly property int formRowSpacing: pad([2, 4, 4][density])
    readonly property int navRowH: controlH + pad([2, 10, 16][density])
    readonly property int anim: 90
    readonly property var dur: ({
        feedback: 90,
        exitQuick: 100,
        exit: 120,
        enterQuick: 150,
        enter: 180,
        change: 200,
        cursor: 120,
        cursorWide: 200,
        scroll: 150,
        slide: 220,
        travel: 250,
        fade: 250,
        fadeSlow: 300,
        travelSlow: 300,
        entrance: 450,
        stagger: 60,
        spin: 900,
        pulse: 1400
    })
    readonly property int holdTime: 550
    // So a tap does not flash it; a mouse click lasts longer than a key tap.
    readonly property int ringDelay: 150
    readonly property int mouseRingDelay: 300
    readonly property int mouseHintDelay: 700
    readonly property int mouseHintGrace: 400
    // Longer than a gamepad's repeat delay (380 ms), so one repeat cannot start it.
    readonly property int scrubDelay: 450
    // mpv boosts quiet files past 100%.
    readonly property int maxVolume: 130
    property bool reduceMotion: false
    function move(ms) { return reduceMotion ? 0 : ms }
    // Material 3's springs. Damping 0.9: a list must not wobble.
    readonly property var spatial: ({ stiffness: 380, damping: 0.9 })
    readonly property var spatialFast: ({ stiffness: 800, damping: 0.6 })
    readonly property var spatialSlow: ({ stiffness: 200, damping: 0.9 })
    readonly property var effects: ({ stiffness: 1600, damping: 1 })
    readonly property var effectsFast: ({ stiffness: 3800, damping: 1 })
    // One that opens as another closes takes its place without a fade.
    property int modalsOpen: 0
    property double modalClosedAt: 0
    readonly property int enterEasing: Easing.OutQuint
    readonly property int beatOut: 120
    readonly property int beatIn: 300
    readonly property int beatSettle: 650

    function tint(str) {
        let h = 0
        for (let i = 0; i < str.length; ++i)
            h = (h * 31 + str.charCodeAt(i)) % 360
        return Qt.hsla(h / 360, 0.45, 0.28, 1)
    }

    // Never fractional: compiled and plain QML round 172.5 differently, and ArtKeeper needs the very same size.
    function coverDecodeWidth(shown, devicePixelRatio) { return Math.ceil(shown * 1.15 * devicePixelRatio) }

    // Only what changed: covers that are made again blink.
    function syncKeys(model, arr, keyFn) {
        return syncKeyList(model, arr.map(keyFn))
    }
    // Another tab: one reset is cheaper than matching a thousand keys.
    function resetKeyList(model, want) {
        model.clear()
        model.append(want.map(function(u) { return { uid: u } }))
    }
    // Rewritten in place: a thousand single steps froze the slide.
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
    function syncView(view, model, arr, keyFn) { return syncViewKeys(view, model, arr.map(keyFn)) }
    function syncViewKeys(view, model, want) {
        const was = view.currentIndex
        const keep = was >= 0 && was < model.count ? model.get(was).uid : ""
        if (!syncKeyList(model, want)) return false
        const at = keep === "" ? -1 : want.indexOf(keep)
        view.currentIndex = want.length === 0 ? -1 : at >= 0 ? at : Math.max(0, Math.min(was, want.length - 1))
        return true
    }
    function toStart(view) {
        atOnce(view, function() {
            view.currentIndex = view.count > 0 ? 0 : -1
            view.contentY = view.originY - view.topMargin
        })
    }
    // A FocusList has `jumping`, which keeps its duration bound to Reduce motion.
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
    // positionViewAtIndex ignores the list's margins.
    function placeAt(list, index, tileW, count, at) {
        atOnce(list, function() {
            list.currentIndex = index
            const step = tileW + list.spacing
            const span = count * step - list.spacing
            list.contentX = Math.max(-list.leftMargin, Math.min(index * step - at, span + list.rightMargin - list.width))
        })
    }
    function cardKey(c) { return c.type + ":" + c.id }
    function cycle(list, value, dir) {
        let i = list.indexOf(value)
        return list[(i + dir + list.length) % list.length]
    }

    // By blocks for scripts without case: this JavaScript has no Unicode letter class.
    function startsSearch(t) {
        if (t.length !== 1) return false
        const c = t.charCodeAt(0)
        return t.toLowerCase() !== t.toUpperCase() || (t >= "0" && t <= "9") || (c >= 0x3041 && c <= 0x9fff && c !== 0x30fb)
            || (c >= 0xac00 && c <= 0xd7a3) || (c >= 0xf900 && c <= 0xfaff)
    }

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

    function formatDate(iso) {
        if (!iso || iso.length < 10) return ""
        const d = Date.fromLocaleString(Qt.locale("C"), iso.slice(0, 10), "yyyy-MM-dd")
        return isNaN(d.getTime()) ? "" : d.toLocaleDateString(Qt.locale(), "d MMM yyyy")
    }
    function joinFacts(list) { return list.filter(function(s) { return !!s }).join(" · ") }
    // The cut can be long: on the first line it would push the size out.
    function versionTitle(v) {
        const known = v.quality || v.edition
        return joinFacts([known ? v.quality : v.code, v.bytes > 0 ? formatSize(v.bytes) : ""]) || v.code || ""
    }
    function versionFacts(v) { return joinFacts([v.runtime, v.edition]) }
    function versionChoice(v) {
        return joinFacts([versionTitle(v), v.drive || qsTr("Internal"), v.hidden ? qsTr("Hidden") : "", v.edition])
    }
    function episodeFacts(ep) {
        if (!ep) return ""
        return [formatDate(ep.airDate), ep.runtime || ""].filter(function(s) { return s !== "" }).join(" · ")
    }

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
