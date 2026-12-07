import QtQuick

// The way in from a phone: the code, three lines and the state, with typing as the other way.
Row {
    id: pp
    property string site
    property Item below
    property alias typeButton: ppBtn
    signal typeIt()
    spacing: Theme.gap(24)
    // Only the panel on screen builds its code: both bind to the same address.
    QrView { id: pqr; path: pp.visible ? qr.pathData(phoneEntry.url) : ""; modules: pp.visible ? qr.modules(phoneEntry.url) : 0 }
    // The steps start level with the top of the code and the button sits level with its bottom.
    Item {
        width: Math.max(psteps.implicitWidth, ppBtn.implicitWidth)
        height: Math.max(pqr.height, psteps.implicitHeight + Theme.gap(16) + ppBtn.height)
        Column {
            id: psteps
            spacing: Theme.pad(8)
            Repeater {
                model: [qsTr("1. Scan the code with your phone"), qsTr("2. Paste the key from %1").arg(pp.site), qsTr("3. Send. It appears here")]
                // Tabular figures give every number the same width, so the text after them lines up.
                Text { required property string modelData; text: modelData; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.fontBody; font.features: { "tnum": 1 } }
            }
            Row {
                spacing: Theme.pad(10)
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Theme.even(Theme.px(10)); height: width; radius: width / 2; color: Theme.accent }
                Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Waiting for your phone, on the same Wi-Fi…"); color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.fontCaption }
            }
        }
        Button { id: ppBtn; anchors.bottom: parent.bottom; text: qsTr("Type it here instead"); onActivated: pp.typeIt(); KeyNavigation.down: pp.below }
    }
}
