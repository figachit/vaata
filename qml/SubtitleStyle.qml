import QtQuick
import Vaata

QtObject {
    id: root
    property MpvItem mpv

    // libass sizes lines by the font's own line box, so the box is worked out from the wanted letter size.
    readonly property var fonts: ({
        dejavu: { family: "DejaVu Sans", box: 1.164 },
        sans: { family: "sans-serif", box: 1.164 },   // the system's sans (DejaVu Sans in the Flatpak)
        inter: { family: "Inter Medium", box: 1.210 },
        serif: { family: "Liberation Serif", box: 1.107 },
        mono: { family: "DejaVu Sans Mono", box: 1.164 },
    })
    readonly property real em: 29   // letter size at 720 lines
    function apply() {
        if (!mpv) return
        let f = fonts[settings.subFont] || fonts.dejavu
        mpv.setProp("sub-font", f.family)
        mpv.setProp("sub-font-size", em * f.box)
        // libass doesn't scale this with sub-scale.
        mpv.setProp("sub-line-spacing", (settings.subLeading - f.box) * em * settings.subScale)
        mpv.setProp("sub-blur", 0.25)
        mpv.setProp("sub-border-color", "#E6000000")
        mpv.setProp("sub-shadow-color", "#80000000")
        mpv.setProp("sub-margin-y", 0)
        mpv.setProp("sub-scale", settings.subScale)
        mpv.setProp("sub-pos", 100 - settings.subLift)
        // "strip" drops the file's own positions and styles.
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
