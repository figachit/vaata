import QtQuick
import QtQuick.Shapes

// Vector icons drawn with Qt Quick Shapes, so they render the same on every
// system (font glyphs like ⌕ or ⚙ are missing from many fonts).
// Paths use a 24×24 grid; `stroke` parts are outlined, `fill` parts filled.
Item {
    id: root
    property string name
    property color color: Theme.text
    property real size: Theme.px(22)
    implicitWidth: size
    implicitHeight: size

    // Gear outline generated once: 8 teeth around a ring.
    readonly property string gearPath: {
        var p = [], teeth = 8, rOut = 10.2, rIn = 7.6
        for (var i = 0; i < teeth; ++i) {
            var a = i * 2 * Math.PI / teeth
            var w = Math.PI / teeth
            var pts = [[rIn, a - w * 0.62], [rOut, a - w * 0.34], [rOut, a + w * 0.34], [rIn, a + w * 0.62]]
            for (var k = 0; k < pts.length; ++k) {
                var x = 12 + pts[k][0] * Math.cos(pts[k][1]), y = 12 + pts[k][0] * Math.sin(pts[k][1])
                p.push((p.length === 0 ? "M" : "L") + x.toFixed(2) + " " + y.toFixed(2))
            }
        }
        return p.join(" ") + " Z M15 12 A3 3 0 1 1 9 12 A3 3 0 1 1 15 12 Z"
    }
    readonly property string speaker: "M3 9.2 L7 9.2 L12 5 L12 19 L7 14.8 L3 14.8 Z"
    readonly property string replayArc: "M12 4.5 A7.5 7.5 0 1 1 4.5 12 M12 4.5 L15 1.8 M12 4.5 L15 7.2"

    readonly property var icons: ({
        "search":     { s: "M17 10.5 A6.5 6.5 0 1 1 4 10.5 A6.5 6.5 0 1 1 17 10.5 Z M15.4 15.4 L20.5 20.5" },
        "settings":   { s: gearPath },
        "back":       { s: "M20 12 L4.5 12 M11 5.5 L4.5 12 L11 18.5" },
        "close":      { s: "M6 6 L18 18 M18 6 L6 18" },
        "play":       { f: "M7 4.2 L19.5 12 L7 19.8 Z" },
        "pause":      { f: "M6 4.5 L10 4.5 L10 19.5 L6 19.5 Z M14 4.5 L18 4.5 L18 19.5 L14 19.5 Z" },
        "replay":     { s: replayArc, label: "10" },
        "forward":    { s: replayArc, label: "10", mirror: true },
        "restart":    { s: replayArc },
        "chapterPrev":{ s: "M18 6 L12 12 L18 18 M11 6 L5 12 L11 18" },
        "chapterNext":{ s: "M6 6 L12 12 L6 18 M13 6 L19 12 L13 18" },
        "nextEpisode":{ f: "M5 5 L15.5 12 L5 19 Z M17 5 L19.5 5 L19.5 19 L17 19 Z" },
        "subtitles":  { s: "M3.5 5.5 L20.5 5.5 L20.5 18.5 L3.5 18.5 Z M7 12.5 L10.5 12.5 M13 12.5 L17 12.5 M7 15.5 L14.5 15.5" },
        "audio":      { s: "M4 10 L4 14 M8 7 L8 17 M12 4 L12 20 M16 7.5 L16 16.5 M20 10.5 L20 13.5" },
        "volume":     { f: speaker, s: "M15.5 9 A4 4 0 0 1 15.5 15 M18 6.2 A8 8 0 0 1 18 17.8" },
        "volumeLow":  { f: speaker, s: "M15.5 9 A4 4 0 0 1 15.5 15" },
        "mute":       { f: speaker, s: "M15.5 9.5 L20.5 14.5 M20.5 9.5 L15.5 14.5" },
        "check":      { s: "M5 12.5 L10 17.5 L19 7" },
        "heart":      { f: "M12 20 C6 15.5 3 12.3 3 8.8 A4.4 4.4 0 0 1 12 7 A4.4 4.4 0 0 1 21 8.8 C21 12.3 18 15.5 12 20 Z" },
        "edit":       { s: "M4 20 L4.5 16 L15.5 5 L19 8.5 L8 19.5 Z M13.5 7 L17 10.5" },
        "keyboard":   { s: "M3 6.5 L21 6.5 L21 17.5 L3 17.5 Z M6.5 10 L7 10 M10 10 L10.5 10 M13.5 10 L14 10 M17 10 L17.5 10 M8 14 L16 14" },
        "image":      { s: "M3.5 5 L20.5 5 L20.5 19 L3.5 19 Z M3.5 16 L9 10.5 L14 15.5 L16.5 13 L20.5 17 M17 9 A1.5 1.5 0 1 1 14 9 A1.5 1.5 0 1 1 17 9 Z" },
        "film":       { s: "M3.5 5 L20.5 5 L20.5 19 L3.5 19 Z M7.5 5 L7.5 19 M16.5 5 L16.5 19 M3.5 9.7 L7.5 9.7 M3.5 14.3 L7.5 14.3 M16.5 9.7 L20.5 9.7 M16.5 14.3 L20.5 14.3" },
        "more":       { f: "M5 10.5 A1.5 1.5 0 1 1 5 13.5 A1.5 1.5 0 1 1 5 10.5 Z M12 10.5 A1.5 1.5 0 1 1 12 13.5 A1.5 1.5 0 1 1 12 10.5 Z M19 10.5 A1.5 1.5 0 1 1 19 13.5 A1.5 1.5 0 1 1 19 10.5 Z" },
        "hide":       { s: "M2.5 12 C5 7.5 8.5 5.5 12 5.5 C15.5 5.5 19 7.5 21.5 12 C19 16.5 15.5 18.5 12 18.5 C8.5 18.5 5 16.5 2.5 12 Z M14.8 12 A2.8 2.8 0 1 1 9.2 12 A2.8 2.8 0 1 1 14.8 12 Z M4 20 L20 4" },
        "sliders":    { s: "M4 7 L20 7 M4 17 L20 17 M9 4.5 L9 9.5 M15 14.5 L15 19.5" },
        "autoplay":   { s: "M20 12 A8 8 0 1 1 15.5 4.8 M15.5 1.5 L15.5 4.8 L12.2 4.8", f: "M10 8.5 L15.5 12 L10 15.5 Z" },
        "stopAfter":  { s: "M20 12 A8 8 0 1 1 15.5 4.8 M15.5 1.5 L15.5 4.8 L12.2 4.8", f: "M9.5 9.5 L14.5 9.5 L14.5 14.5 L9.5 14.5 Z" },
        "grid":       { s: "M4 4 L10 4 L10 10 L4 10 Z M14 4 L20 4 L20 10 L14 10 Z M4 14 L10 14 L10 20 L4 20 Z M14 14 L20 14 L20 20 L14 20 Z" },
        "clock":      { s: "M21 12 A9 9 0 1 1 3 12 A9 9 0 1 1 21 12 Z M12 7 L12 12 L15.5 14" },
        "fullscreen": { s: "M4 9 L4 4 L9 4 M15 4 L20 4 L20 9 M20 15 L20 20 L15 20 M9 20 L4 20 L4 15" },
    })
    readonly property var def: icons[name] || ({})
    function has(n) { return icons[n] !== undefined }

    Shape {
        width: 24
        height: 24
        scale: root.size / 24
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        transform: Scale { origin.x: 12; xScale: root.def.mirror ? -1 : 1 }

        ShapePath {
            strokeColor: root.def.s ? root.color : "transparent"
            strokeWidth: 2
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.def.s || "" }
        }
        ShapePath {
            strokeColor: "transparent"
            strokeWidth: 0
            fillColor: root.def.f ? root.color : "transparent"
            PathSvg { path: root.def.f || "" }
        }
    }
    Text {
        visible: !!root.def.label
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.size * 0.04
        text: root.def.label || ""
        color: root.color
        font.family: Theme.font
        font.pixelSize: root.size * 0.34
        font.weight: Font.Bold
    }
}
