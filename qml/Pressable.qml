import QtQuick
import QtQuick.Templates as T

// The base of every pressable control (Button, KeyCap, FieldAction): it decides which state is drawn and nothing else, so
// a custom control writes only its look, never its own state logic. Build on Button first (a tone covers most needs);
// build on Pressable when the shape is truly different, and add it to the gallery in every state.
//
// `look` is one of: "disabled", "pressed" (held by the keys, or by the pointer while focused), "pointerPressed" (held by
// the pointer elsewhere), "focus" (keys or controller), "hover" (the real pointer only), "clickFocus" (focused by a click
// or tap) and "rest". The gallery pins one with `previewState`. Focus by keys is the full look; a click leaves a faint one.
T.AbstractButton {
    id: base
    // Drawn as focused while keys are handled elsewhere (a dialog or keyboard that keeps the focus itself).
    property bool selected: false
    // Whether this control holds the focus. A control inside a list does not (the list keeps it): it says so here.
    property bool holdsFocus: activeFocus
    // The hand cursor: off for a row that only selects.
    property bool pointer: true
    // Held down with Return or Enter (A): pressed, as a click or Space shows it. The subclass sets it.
    property bool keyHeldDown: false
    property string previewState: ""
    // The full focus look: focused by keys or the controller (not by a click or a tap), or drawn as focused.
    readonly property bool keyLit: (holdsFocus && !keyInjector.mouseActive) || selected
    // Focused by a click or a tap: a faint fill, so what A or Space would press stays visible.
    readonly property bool clickLit: holdsFocus && !keyLit
    // Qt's hover stays on after a tap on the Deck (Steam turns taps into clicks that jump the pointer): ask where the
    // pointer really is.
    readonly property bool hoverLook: hovered && app.hoverAt(base)
    readonly property string look: previewState !== "" ? previewState
                                 : !enabled ? "disabled"
                                 : keyHeldDown || (down && keyLit) ? "pressed"
                                 : down ? "pointerPressed"
                                 : keyLit ? "focus"
                                 : hoverLook ? "hover"
                                 : clickLit ? "clickFocus"
                                 : "rest"
    // The Material state layer for this look (0 at rest and for focus): the share of the content colour to lay over
    // the fill, with Theme.layered.
    readonly property real stateLayer: Theme.stateOpacity(look)
    // Either kind of press, for a look that treats them alike.
    readonly property bool isPressed: look === "pressed" || look === "pointerPressed"
    hoverEnabled: true
    padding: 0
    Accessible.role: Accessible.Button
    HoverHandler { cursorShape: base.enabled && base.pointer ? Qt.PointingHandCursor : Qt.ArrowCursor }
}
