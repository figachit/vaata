import QtQuick
import QtQuick.Templates as T

// `look` is "disabled", "pressed", "pointerPressed", "focus" (keys), "hover", "clickFocus" (a click or tap) or
// "rest". The gallery pins one with `previewState`.
T.AbstractButton {
    id: base
    // For a dialog or keyboard that keeps the focus itself.
    property bool selected: false
    property bool holdsFocus: activeFocus
    property bool pointer: true
    property bool keyHeldDown: false
    property string previewState: ""
    readonly property bool keyLit: (holdsFocus && !keyInjector.mouseActive) || selected
    readonly property bool clickLit: holdsFocus && !keyLit
    // Qt's hover stays on after a tap on the Deck.
    readonly property bool hoverLook: hovered && app.hoverAt(base)
    readonly property string look: previewState !== "" ? previewState
                                 : !enabled ? "disabled"
                                 : keyHeldDown || (down && keyLit) ? "pressed"
                                 : down ? "pointerPressed"
                                 : keyLit ? "focus"
                                 : hoverLook ? "hover"
                                 : clickLit ? "clickFocus"
                                 : "rest"
    readonly property real stateLayer: Theme.stateOpacity(look)
    readonly property bool isPressed: look === "pressed" || look === "pointerPressed"
    hoverEnabled: true
    padding: 0
    Accessible.role: Accessible.Button
    HoverHandler { cursorShape: base.enabled && base.pointer ? Qt.PointingHandCursor : Qt.ArrowCursor }
}
