import QtQuick
import Kinazala

// How subtitles look, from the Subtitles settings: for the player and for a trailer's captions. It sets mpv's options
// now and again whenever one of the settings changes.
QtObject {
    id: root
    property MpvItem mpv

    // Plain-text subtitles (SRT): the chosen font, a thin soft outline with a light shadow, and the chosen line height. Styled (ASS) subtitles keep their look.
    //
    // libass sizes lines by the font's own line box, which differs per font. The box is worked out from the wanted letter size, so every font shows at the same size and line height.
    readonly property var fonts: ({
        dejavu: { family: "DejaVu Sans", box: 1.164 },
        sans: { family: "sans-serif", box: 1.164 },   // whatever the system's sans is (DejaVu Sans in the Flatpak)
        inter: { family: "Inter Medium", box: 1.210 },
        serif: { family: "Liberation Serif", box: 1.107 },
        mono: { family: "DejaVu Sans Mono", box: 1.164 },
    })
    readonly property real em: 29   // letter size at 720 lines, scaled to the picture
    function apply() {
        if (!mpv) return
        let f = fonts[settings.subFont] || fonts.dejavu
        mpv.setProp("sub-font", f.family)
        mpv.setProp("sub-font-size", em * f.box)
        // libass adds this between line boxes, in the same 720-line units,
        // and doesn't scale it with sub-scale, so it's scaled here.
        mpv.setProp("sub-line-spacing", (settings.subLeading - f.box) * em * settings.subScale)
        mpv.setProp("sub-blur", 0.25)
        mpv.setProp("sub-border-color", "#E6000000")
        mpv.setProp("sub-shadow-color", "#80000000")
        // No margin of its own: the Position setting is the height above the bottom edge (0 is the edge itself, also on a TV).
        mpv.setProp("sub-margin-y", 0)
        mpv.setProp("sub-scale", settings.subScale)
        mpv.setProp("sub-pos", 100 - settings.subLift)
        // "strip" drops the file's own positions and styles, so these settings apply to every subtitle.
        mpv.setProp("sub-ass-override", settings.subStandardPlacement ? "strip" : "scale")
        mpv.setProp("sub-color", settings.subColor)
        if (settings.subBackground === 1) {
            mpv.setProp("sub-border-style", "background-box")
            mpv.setProp("sub-back-color", "#B0000000")
            mpv.setProp("sub-shadow-offset", 0)
        } else if (settings.subBackground === 2) {
            mpv.setProp("sub-border-style", "outline-and-shadow")
            mpv.setProp("sub-border-size", 0)
            mpv.setProp("sub-shadow-offset", 1.5)
        } else {
            mpv.setProp("sub-border-style", "outline-and-shadow")
            mpv.setProp("sub-border-size", 2.2)
            mpv.setProp("sub-shadow-offset", 1)
        }
    }

    onMpvChanged: apply()
    property Connections watch: Connections {
        target: settings
        function onSubScaleChanged() { root.apply() }
        function onSubFontChanged() { root.apply() }
        function onSubLeadingChanged() { root.apply() }
        function onSubLiftChanged() { root.apply() }
        function onSubStandardPlacementChanged() { root.apply() }
        function onSubColorChanged() { root.apply() }
        function onSubBackgroundChanged() { root.apply() }
    }
}
