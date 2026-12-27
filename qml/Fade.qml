import QtQuick

// Stays with Reduce motion: a fade moves nothing (DESIGN.md).
Behavior {
    id: fade
    property int duration: Theme.anim
    property int easing: Easing.Linear
    NumberAnimation { duration: fade.duration; easing.type: fade.easing }
}
