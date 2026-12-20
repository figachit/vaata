import QtQuick

// The app's fade: `Fade on opacity { duration: Theme.dur.fade }` in place of a Behavior with its own NumberAnimation.
// It stays with Reduce motion: a fade carries feedback and moves nothing (DESIGN.md, Reduce motion).
Behavior {
    id: fade
    property int duration: Theme.anim
    property int easing: Easing.Linear   // an Easing type
    NumberAnimation { duration: fade.duration; easing.type: fade.easing }
}
