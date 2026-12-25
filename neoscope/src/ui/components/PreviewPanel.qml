import QtQuick
import QtQuick.Layouts

// Declarative preview/details slot for the selected result.
// Data comes from backend.previewForResult(result).
Rectangle {
    id: panel

    property var preview: ({ visible: false, title: "", body: "", lines: [], kv: [], image: "", format: "" })
    property var actions: []

    property int rowRadius: 0

    signal actionActivated(var action)

    readonly property bool hasPreview: !!(preview && preview.visible)
    readonly property var extraActions: (actions || []).filter(function(a) {
        return a && a.id !== "activate" && a.id !== "activate-secondary" && a.id !== "launch"
    })
    readonly property bool hasExtraActions: extraActions.length > 0

    visible: hasPreview || hasExtraActions
    width: parent ? parent.width : 0
    height: visible ? contentCol.implicitHeight + Math.round(24 * Theme.uiScale) : 0
    radius: rowRadius
    color: Theme.panelBg
    border.width: 1
    border.color: Theme.border

    ColumnLayout {
        id: contentCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Math.round(14 * Theme.uiScale)
        spacing: Math.round(6 * Theme.uiScale)

        Text {
            visible: !!(panel.preview && panel.preview.title)
            text: panel.preview && panel.preview.title ? panel.preview.title : ""
            color: Theme.fg
            font.pixelSize: Math.round(18 * Theme.uiScale)
            font.bold: true
            elide: Text.ElideRight
            Layout.fillWidth: true
        }

        Image {
            visible: !!(panel.preview && panel.preview.image)
            source: {
                if (!panel.preview || !panel.preview.image) return ""
                const img = String(panel.preview.image)
                if (img.indexOf("/") === 0) return "file://" + img
                if (img.indexOf("file:") === 0 || img.indexOf("qrc:") === 0 || img.indexOf("image:") === 0) return img
                return "image://theme/" + img
            }
            fillMode: Image.PreserveAspectFit
            sourceSize.width: Math.round(160 * Theme.uiScale)
            sourceSize.height: Math.round(160 * Theme.uiScale)
            Layout.preferredWidth: Math.round(120 * Theme.uiScale)
            Layout.preferredHeight: Math.round(120 * Theme.uiScale)
        }

        Text {
            visible: !!(panel.preview && panel.preview.body)
            text: panel.preview && panel.preview.body ? panel.preview.body : ""
            color: Theme.muted
            font.pixelSize: Math.round(14 * Theme.uiScale)
            wrapMode: Text.Wrap
            textFormat: (panel.preview && panel.preview.format === "markdown") ? Text.MarkdownText : Text.PlainText
            Layout.fillWidth: true
        }

        Repeater {
            model: (panel.preview && panel.preview.kv) ? panel.preview.kv : []
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: Math.round(8 * Theme.uiScale)
                Text {
                    text: String(modelData.k || modelData.key || "")
                    color: Theme.muted
                    font.pixelSize: Math.round(13 * Theme.uiScale)
                    Layout.preferredWidth: Math.round(140 * Theme.uiScale)
                    elide: Text.ElideRight
                }
                Text {
                    text: String(modelData.v || modelData.value || "")
                    color: Theme.fg
                    font.pixelSize: Math.round(13 * Theme.uiScale)
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
        }

        Repeater {
            model: (panel.preview && panel.preview.lines) ? panel.preview.lines : []
            delegate: Text {
                required property var modelData
                text: String(modelData)
                color: Theme.fg
                font.pixelSize: Math.round(14 * Theme.uiScale)
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
        }

        Flow {
            visible: panel.extraActions.length > 0
            Layout.fillWidth: true
            spacing: Math.round(8 * Theme.uiScale)
            Repeater {
                model: panel.extraActions
                delegate: Rectangle {
                    required property var modelData
                    radius: Math.round(8 * Theme.uiScale)
                    color: actionChipMouse.containsMouse ? Theme.itemHoverBg : Theme.surface
                    border.width: 1
                    border.color: Theme.border
                    implicitWidth: actionLabel.implicitWidth + Math.round(14 * Theme.uiScale)
                    implicitHeight: actionLabel.implicitHeight + Math.round(8 * Theme.uiScale)
                    Text {
                        id: actionLabel
                        anchors.centerIn: parent
                        text: String((modelData.combo || "")) + (modelData.label ? "  " + modelData.label : "")
                        color: Theme.muted
                        font.pixelSize: Math.round(12 * Theme.uiScale)
                    }
                    MouseArea {
                        id: actionChipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.actionActivated(modelData)
                    }
                }
            }
        }
    }
}
