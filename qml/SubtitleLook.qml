import QtQuick

// The subtitle Appearance settings as rows for a panel page: size, line spacing, position, color, background and
// "Use my style". Shared by the player's Subtitles panel and a trailer's.
QtObject {
    id: root

    readonly property var colors: [
        { name: qsTr("White"), value: "#FFFFFFFF" }, { name: qsTr("Yellow"), value: "#FFFFE14D" },
        { name: qsTr("Cyan"), value: "#FF7FE6FF" }, { name: qsTr("Green"), value: "#FF9BF29B" },
        { name: qsTr("Gray"), value: "#FFC8C8C8" },
    ]
    readonly property list<string> backgrounds: [qsTr("Outline"), qsTr("Box"), qsTr("None")]
    function colorIndex() {
        for (let i = 0; i < colors.length; ++i) if (colors[i].value === settings.subColor) return i
        return 0
    }
    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }
    // The one line the parent page shows next to its Appearance row.
    function summary() { return Math.round(settings.subScale * 100) + "% · " + colors[colorIndex()].name }

    function styleValue(key) {
        switch (key) {
        case "size": return Math.round(settings.subScale * 100) + "%"
        case "leading": return settings.subLeading.toFixed(2)
        case "pos": return settings.subLift + "%"
        case "color": return colors[colorIndex()].name
        case "bg": return backgrounds[settings.subBackground] || backgrounds[0]
        }
        return ""
    }
    function adjust(key, dir) {
        switch (key) {
        case "size": settings.subScale = Math.round(clamp(settings.subScale + dir * 0.1, 0.5, 2.5) * 10) / 10; break
        case "leading": settings.subLeading = Math.round(clamp(settings.subLeading + dir * 0.05, 1.0, 2.0) * 100) / 100; break
        case "pos": settings.subLift = clamp(settings.subLift + dir, 0, 50); break
        case "color": settings.subColor = colors[(colorIndex() + dir + colors.length) % colors.length].value; break
        case "bg": settings.subBackground = (settings.subBackground + dir + 3) % 3; break
        case "place": settings.subStandardPlacement = !settings.subStandardPlacement; break
        }
    }
    readonly property var rows: {
        const keys = [["size", qsTr("Size")], ["leading", qsTr("Line spacing")], ["pos", qsTr("Position")], ["color", qsTr("Color")],
                    ["bg", qsTr("Background")], ["place", qsTr("Use my style")]]
        let r = keys.map(function(k) {
            if (k[0] === "place") return { id: "place", label: k[1], toggle: function() { return settings.subStandardPlacement } }   // a switch
            return { id: k[0], label: k[1], adjustable: true, value: function() { return root.styleValue(k[0]) } }
        })
        r.push({ id: "reset", label: qsTr("Reset to defaults") })
        return r
    }
    // `mpv` also gets its delay back to 0 (the font is chosen in Settings only).
    function reset(mpv) {
        mpv.setProp("sub-delay", 0)
        settings.subScale = 1.0; settings.subLift = 7
        settings.subLeading = 1.4
        settings.subColor = "#FFFFFFFF"; settings.subBackground = 0
        settings.subStandardPlacement = false
    }
}
