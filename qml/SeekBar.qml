import QtQuick

// The seek bar: where playback is, what a held ◀▶ or the mouse is pointing
// at (a bubble with the time), and a click or drag seeks.
FocusScope {
    id: barZone
    property var overlay        // the Osd: mpv, seekPreview, endPreview(), activity()
    property var bar             // its bottom block: dur, pos
    property Item timesRow       // the times above it
    x: Theme.gutter
    y: barZone.timesRow.height + Theme.px(8)
    width: parent.width - Theme.gutter * 2
    height: Theme.even(Theme.px(30))
    activeFocusOnTab: true

    // For a screen reader: where playback is, in words, and a step either way as ◀▶ do (one press, then release to jump).
    Accessible.role: Accessible.Slider
    Accessible.name: qsTr("Seek")
    Accessible.description: qsTr("%1 of %2").arg(Theme.spokenTime(barZone.bar.pos)).arg(Theme.spokenTime(barZone.bar.dur))
    Accessible.focusable: true
    Accessible.onIncreaseAction: barZone.step(1)
    Accessible.onDecreaseAction: barZone.step(-1)
    function step(dir) {
        barZone.overlay.seekKey(dir, false, 10)
        barZone.overlay.seekRelease()
    }

    Item {
        id: track
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        readonly property bool lit: barZone.activeFocus || seekMouse.hovering
        // Whole, even pixels, so the bar and its pieces centre on whole pixels.
        height: Theme.even(lit ? Theme.px(6) : Theme.px(4))
        readonly property real frac: barZone.bar.dur > 0 ? Math.min(1, barZone.bar.pos / barZone.bar.dur) : 0
        readonly property int gap: Theme.even(Theme.px(2))
        readonly property int lift: Theme.even(Theme.px(4))
        readonly property var chapters: barZone.overlay.mpv ? barZone.overlay.mpv.chapters : []
        // The bar is one piece per chapter, cut by a small gap at each chapter start (and at each mark). A gap is left out where its piece
        // would be too narrow, so a very short chapter, or very many, never turn the bar into dust.
        // Chapter starts, and the overlay's marks (the found intro and credits), in order.
        readonly property var times: chapters.map(function(c) { return c.time }).concat(barZone.overlay.marks || []).sort(function(p, q) { return p - q })
        readonly property var pieces: {
            let w = Math.round(width), dur = barZone.bar.dur, min = Theme.px(8) + gap, cuts = [], last = 0
            for (let i = 0; dur > 0 && i < times.length; ++i) {
                if (times[i] <= 1 || times[i] >= dur) continue
                let x = Math.round(w * times[i] / dur)
                if (x - last >= min && w - x >= min) { cuts.push(x); last = x }
            }
            let out = [], a = 0
            for (let k = 0; k <= cuts.length; ++k) { const e = k < cuts.length ? cuts[k] : w; out.push({ a: a, b: e }); a = e }
            return out
        }
        // The piece the selected chapter tile starts in (-1 when the strip isn't being used).
        readonly property int selected: {
            let c = barZone.overlay.chapterFocus, dur = barZone.bar.dur
            if (c < 0 || c >= chapters.length || dur <= 0) return -1
            let x = Math.round(width * chapters[c].time / dur)
            for (let k = 0; k < pieces.length; ++k) if (x < pieces[k].b) return k
            return pieces.length - 1
        }
        Repeater {
            model: track.pieces
            Item {
                id: piece
                required property var modelData
                required property int index
                readonly property bool sel: index === track.selected
                readonly property int x0: modelData.a + (index > 0 ? track.gap / 2 : 0)
                readonly property int x1: modelData.b - (index < track.pieces.length - 1 ? track.gap / 2 : 0)
                readonly property int h: track.height + (sel ? track.lift : 0)
                x: x0
                width: x1 - x0
                height: h
                y: Math.round((track.height - h) / 2)
                // While a chapter tile is selected, its piece grows and brightens.
                Rectangle {
                    anchors.fill: parent
                    radius: 0
                    color: piece.sel ? Theme.trackLit : Theme.track
                    Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
                }
                // White at rest; the accent while the bar is focused (or hovered), when it is the thing being used.
                Rectangle {
                    width: Math.max(0, Math.min(parent.width, Math.round(track.width * track.frac) - piece.x0))
                    height: parent.height
                    radius: 0
                    visible: width > 0
                    color: track.lit ? Theme.accent : Theme.text
                    Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
                }
            }
        }
        Rectangle {
            readonly property real d: Theme.even(barZone.activeFocus ? Theme.px(22) : Theme.px(16))
            x: Math.round(parent.width * track.frac - d / 2)
            anchors.verticalCenter: parent.verticalCenter
            width: d; height: d; radius: d / 2
            color: Theme.text
            border.width: barZone.activeFocus ? Theme.px(3) : 0
            border.color: Theme.accent
        }
        // While scrubbing: the target time, with how far it jumps beside
        // it in a quieter tone. With a mouse over the bar (not pressed):
        // the time under the pointer. A small single-line pill.
        Rectangle {
            id: bubble
            readonly property bool scrubbing: barZone.overlay.seekPreview >= 0
            readonly property bool hovering: !scrubbing && seekMouse.hovering && barZone.bar.dur > 0
            readonly property real at: scrubbing ? barZone.overlay.seekPreview : barZone.bar.dur * Math.max(0, Math.min(1, seekMouse.mouseX / track.width))
            visible: scrubbing || hovering
            readonly property real cx: scrubbing ? parent.width * track.frac : seekMouse.mouseX
            x: Math.max(0, Math.min(parent.width - width, Math.round(cx - width / 2)))
            // Centred 30 px above the bar's middle, level with the times
            // at its ends (whatever the bar's own height, focused or not).
            y: Math.round(track.height / 2 - Theme.px(30) - height / 2)
            width: bubbleRow.implicitWidth + Theme.px(20)
            height: Theme.px(30)
            radius: height / 2
            color: Theme.panel(0.9)
            border.width: 1
            border.color: Theme.hairline
            Row {
                id: bubbleRow
                anchors.centerIn: parent
                spacing: Theme.pad(8)
                Label {
                    role: "body"
                    anchors.verticalCenter: parent.verticalCenter
                    text: Theme.formatTime(bubble.at)
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
                Label {
                    role: "caption"
                    anchors.verticalCenter: parent.verticalCenter
                    visible: bubble.scrubbing
                    // (Only while scrubbing: it needn't follow playback, four times a second, otherwise.)
                    readonly property real d: bubble.scrubbing && barZone.overlay.mpv ? barZone.overlay.seekPreview - barZone.overlay.mpv.position : 0
                    text: (d >= 0 ? "+" : "−") + Theme.formatTime(Math.abs(d))
                    font.features: { "tnum": 1 }
                }
            }
        }
        // Click or drag to seek; the video jumps on release.
        TapArea {
            id: seekMouse
            anchors { fill: parent; topMargin: -Theme.px(12); bottomMargin: -Theme.px(12) }
            function frac(m) { return Math.max(0, Math.min(1, m.x / track.width)) }
            onPressed: (m) => { barZone.forceActiveFocus(); barZone.overlay.seekPreview = barZone.bar.dur * frac(m); barZone.overlay.activity() }
            onPositionChanged: (m) => { if (pressed) { barZone.overlay.seekPreview = barZone.bar.dur * frac(m); barZone.overlay.activity() } }
            onReleased: (m) => { barZone.overlay.seekPreview = barZone.bar.dur * frac(m); barZone.overlay.mpv.seek(barZone.overlay.seekPreview, true); barZone.overlay.endPreview(true) }
            onCanceled: barZone.overlay.endPreview(false)
        }
    }
}
