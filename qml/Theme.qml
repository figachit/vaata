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
    readonly property color textFaint: "#6B7380"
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
    // Text on accent-coloured surfaces: dark on light accents, white otherwise.
    readonly property color accentText: (0.299 * accent.r + 0.587 * accent.g + 0.114 * accent.b) > 0.62
                                        ? "#1A1205" : "#FFFFFF"
    readonly property color danger: "#E5484D"
    readonly property color good: "#46A758"
    readonly property color scrim: "#CC0B0D11"

    readonly property string font: "Inter"
    readonly property int fontSmall: px(13)
    readonly property int fontBody: px(16)
    readonly property int fontTitle: px(22)
    readonly property int fontHero: px(40)

    readonly property int gutter: px(48)
    readonly property int radius: px(8)
    readonly property int anim: 160
    // Settings → Reduce motion: things that slide, pop or grow change in
    // place instead; fades and feedback stay. move(ms) is the duration for
    // motion that travels, 0 when reduced.
    property bool reduceMotion: false
    function move(ms) { return reduceMotion ? 0 : ms }
    // Confident arrival for entrances (close to cubic-bezier(0.16, 1, 0.3, 1)).
    readonly property int enterEasing: Easing.OutQuint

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
        for (var k = 0; k < arr.length; ++k)
            model.append({ uid: keyFn(arr[k]) })
        return true
    }
    function cardKey(c) { return c.type + ":" + c.id }

    function formatSize(bytes) {
        if (bytes >= 1073741824) return (bytes / 1073741824).toFixed(1) + " GB"
        if (bytes >= 1048576) return Math.round(bytes / 1048576) + " MB"
        return Math.max(1, Math.round(bytes / 1024)) + " KB"
    }

    function formatTime(sec) {
        if (!(sec > 0)) sec = 0
        sec = Math.floor(sec)
        var h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60), s = sec % 60
        var mm = (h > 0 && m < 10 ? "0" : "") + m
        return (h > 0 ? h + ":" : "") + mm + ":" + (s < 10 ? "0" : "") + s
    }
}
