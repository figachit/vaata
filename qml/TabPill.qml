import QtQuick

// A tab in a row of pills (Home's categories, a show's seasons, Search's filters): a quiet neutral Button, so it has
// every Button state. The selected tab is checked (the white wash) and the others have dim labels; while its row has the
// focus the selected tab is the white pill (`lit`). The row keeps the focus and moves the selection with ◀ ▶, so a tab
// never takes the focus itself. `count` follows the name in a small chip of its own, so "Season 1" and "22" don't read
// as one name.
Button {
    id: pill
    property alias label: pill.text
    property string count: ""
    property int news: 0              // new episodes in this tab: the count chip turns the accent colour
    property bool sel: false
    property bool lit: false
    property bool selFill: true       // the selected tab fills in (Home's: only while browsing)
    // Pressed by a hold area laid over the tab (HoldMouseArea takes the press from the button).
    property bool pressedLook: false
    readonly property real radius: height / 2

    quiet: true
    checkable: false
    checked: sel && selFill
    selected: lit
    dimRest: !sel
    down: pressed || pressedLook
    focusPolicy: Qt.NoFocus
    // A ListView gives its current delegate the focus. The row keeps it instead, so every key reaches the row as on Home's
    // tabs: A and a held Space (which the app turns into A) open the season menu, and the button never takes Space itself.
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
            // Solid and the opposite of its surroundings, so the number reads over any backdrop: grey at rest, white on
            // the selected tab, dark on the lit (white) one. With new episodes: the accent, whatever the tab's state.
            color: pill.news > 0 ? Theme.accent : pill.solid ? Theme.bg : pill.sel ? Theme.text : Theme.textDim
            Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
            CapText {
                id: chipText
                anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
                text: pill.count
                color: pill.news > 0 ? Theme.accentText : pill.solid ? Theme.text : Theme.bg   // 8.5:1 or better on each chip
                Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }
}
