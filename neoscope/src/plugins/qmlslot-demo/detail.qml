import QtQuick
import QtQuick.Layouts

// Example detail slot (api 3). Read-only context injected by core:
// result, payload, themePal, uiScale. Display-only.
Rectangle {
    id: root

    property var result: ({})
    property var payload: ({})
    property var themePal: ({})
    property real uiScale: 1

    readonly property string payloadText: payload && payload.text ? String(payload.text) : ""

    implicitHeight: Math.round(96 * uiScale)
    radius: Math.round(20 * uiScale)
    color: themePal && themePal.surface ? themePal.surface : "#24283b"
    border.width: 1
    border.color: themePal && themePal.accent ? themePal.accent : "#7aa2f7"

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Math.round(16 * uiScale)
        spacing: Math.round(6 * uiScale)

        Text {
            text: "QML detail slot (example)"
            color: root.themePal && root.themePal.muted ? root.themePal.muted : "#888888"
            font.pixelSize: Math.round(13 * root.uiScale)
        }

        Text {
            text: root.payloadText
            color: root.themePal && root.themePal.fg ? root.themePal.fg : "#ffffff"
            font.pixelSize: Math.round(20 * root.uiScale)
            font.bold: true
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }
}
