import QtQuick

Row {
    id: pp
    property string site
    property Item below
    property alias typeButton: ppBtn
    signal typeIt()
    spacing: Theme.gap(24)
    // Both bind to the same address: only the one on screen builds its code.
    QrView { id: pqr; path: pp.visible ? qr.pathData(phoneEntry.url) : ""; modules: pp.visible ? qr.modules(phoneEntry.url) : 0 }
    Item {
        width: Math.max(psteps.implicitWidth, ppBtn.implicitWidth)
        height: Math.max(pqr.height, psteps.implicitHeight + Theme.gap(16) + ppBtn.height)
        Column {
            id: psteps
            spacing: Theme.pad(8)
            Repeater {
                model: [qsTr("1. Scan the code with your phone"), qsTr("2. Paste the key from %1").arg(pp.site), qsTr("3. Send. It appears here")]
                Label { required property string modelData; text: modelData; color: Theme.text; role: "body"; font.features: { "tnum": 1 } }
            }
            Row {
                spacing: Theme.pad(10)
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Theme.even(Theme.px(10)); height: width; radius: width / 2; color: Theme.accent }
                Label { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Waiting for your phone, on the same Wi-Fi…"); color: Theme.textDim; role: "caption" }
            }
        }
        Button { id: ppBtn; anchors.bottom: parent.bottom; text: qsTr("Type it here instead"); onActivated: pp.typeIt(); KeyNavigation.down: pp.below }
    }
}
