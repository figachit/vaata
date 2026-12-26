import QtQuick

Rectangle {
    id: kp
    property string label
    property string secret
    property string note   // in place of the key and its button
    property Item below
    property alias changeButton: kpBtn
    signal change()
    function masked(key) {
        const groups = Math.min(3, Math.ceil(Math.max(0, key.length - 4) / 4))
        let g = []
        for (let i = 0; i < groups; ++i) g.push("••••")
        return g.concat(key.slice(-4)).join(" ")
    }
    width: parent.width
    height: kpCol.implicitHeight + 2 * Theme.pad(20)
    radius: Theme.shape.lg
    color: Qt.rgba(Theme.good.r, Theme.good.g, Theme.good.b, 0.12)
    border.width: Theme.even(Theme.px(2))
    border.color: Theme.good
    Column {
        id: kpCol
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.pad(20) }
        spacing: Theme.gap(10)
        Row {
            spacing: Theme.pad(10)
            Icon { name: "check"; color: Theme.good; size: Theme.px(24) }
            Label { anchors.verticalCenter: parent.verticalCenter; text: kp.label; color: Theme.good; role: "body"; font.weight: Font.DemiBold }
        }
        Text {   // own font: a key is read character by character
            visible: kp.note === ""
            width: parent.width
            elide: Text.ElideRight
            text: kp.masked(kp.secret)
            color: Theme.textDim
            font.family: "monospace"
            font.pixelSize: Theme.fontBody
        }
        Label { visible: kp.note !== ""; role: "body"; width: parent.width; text: kp.note; wrapMode: Text.Wrap }
        Button { id: kpBtn; visible: kp.note === ""; text: qsTr("Use a different key"); KeyNavigation.down: kp.below; onActivated: kp.change() }
    }
}
