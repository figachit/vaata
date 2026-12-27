import QtQuick

Button {
    id: pill
    property alias label: pill.text
    property string count: ""
    property int news: 0
    property bool sel: false
    property bool lit: false
    property bool selFill: true
    property bool pressedLook: false
    readonly property real radius: height / 2

    quiet: true
    checkable: false
    checked: sel && selFill
    selected: lit
    dimRest: !sel
    down: pressed || pressedLook
    focusPolicy: Qt.NoFocus
    // A ListView gives its current delegate the focus: the row takes it back, or the button takes Space.
    onFocusChanged: if (focus) focus = false
    sidePadding: Theme.pad(14)
    implicitHeight: Theme.lineBody + 2 * Theme.pad(10)
    Accessible.role: Accessible.PageTab
    Accessible.name: count !== "" ? text + ", " + count : text
    Accessible.selected: sel

    trailing: Component {
        Rectangle {
            visible: pill.count !== ""
            height: Theme.chipH
            width: pill.count === "" ? 0 : Math.max(height, chipText.implicitWidth + 2 * Theme.pad(8))
            radius: height / 2
            opacity: pill.look === "disabled" ? 0.38 : 1
            color: pill.news > 0 ? Theme.accent : pill.solid ? Theme.bg : pill.sel ? Theme.text : Theme.textDim
            Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
            CapText {
                id: chipText
                anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
                text: pill.count
                color: pill.news > 0 ? Theme.accentText : pill.solid ? Theme.text : Theme.bg
                Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
                role: "caption"
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }
}
