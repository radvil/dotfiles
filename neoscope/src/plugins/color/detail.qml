import QtQuick
import QtQuick.Layouts

// Color plugin detail-slot demo (task C2): enlarged swatch for the
// selected format row. Display-only; context props are injected by
// Main.qml (result/payload/themePal/uiScale) per the QML-slot ADR.
Rectangle {
    id: detail

    property var result: ({})
    property var payload: ({})
    property var themePal: ({})
    property real uiScale: 1

    readonly property string colorValue: payload && payload.value ? String(payload.value) : ""
    readonly property bool isHex: colorValue.charAt(0) === "#"

    implicitHeight: Math.round(120 * uiScale)
    radius: Math.round(24 * uiScale)
    color: themePal && themePal.surface ? themePal.surface : "#24283b"
    border.width: 1
    border.color: themePal && themePal.border ? themePal.border : "#45475a"

    RowLayout {
        anchors.fill: parent
        anchors.margins: Math.round(16 * uiScale)
        spacing: Math.round(16 * uiScale)

        Rectangle {
            width: Math.round(72 * uiScale)
            height: Math.round(72 * uiScale)
            radius: Math.round(16 * uiScale)
            color: detail.isHex ? detail.colorValue
                : (detail.themePal && detail.themePal.border ? detail.themePal.border : "#45475a")
            border.width: 1
            border.color: detail.themePal && detail.themePal.border ? detail.themePal.border : "#45475a"
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Math.round(4 * uiScale)

            Text {
                text: detail.result && detail.result.title ? String(detail.result.title) : ""
                color: detail.themePal && detail.themePal.fg ? detail.themePal.fg : "#ffffff"
                font.pixelSize: Math.round(20 * uiScale)
                font.bold: true
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            Text {
                text: detail.result && detail.result.subtitle ? String(detail.result.subtitle) : ""
                color: detail.themePal && detail.themePal.muted ? detail.themePal.muted : "#888888"
                font.pixelSize: Math.round(14 * uiScale)
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }
}
