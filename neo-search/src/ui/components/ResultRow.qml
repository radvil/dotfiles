import QtQuick
import QtQuick.Layouts

// One result entry: icon (or first-letter fallback), title/subtitle,
// and the activation hint for the selected row.
Rectangle {
    id: row

    property var entry: ({})
    property bool isSelected: false
    property int rowHeight: 0
    property int rowRadius: 0

    signal activated(var entry)
    signal hovered()

    width: ListView.view ? ListView.view.width : 0
    height: rowHeight
    radius: rowRadius
    color: isSelected
        ? Theme.itemActiveBg
        : (rowMouse.containsMouse ? Theme.itemHoverBg : Theme.panelBg)

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Math.round(12 * Theme.uiScale)
        anchors.rightMargin: Math.round(28 * Theme.uiScale)
        spacing: Math.round(18 * Theme.uiScale)

        Rectangle {
            width: Math.round(64 * Theme.uiScale)
            height: Math.round(64 * Theme.uiScale)
            radius: 99
            color: Theme.panelBg || "transparent"

            Image {
                id: appIcon
                anchors.centerIn: parent
                width: Math.round(44 * Theme.uiScale)
                height: Math.round(44 * Theme.uiScale)
                source: "image://theme/" + encodeURIComponent((row.entry && row.entry.icon) || "")
                cache: true
                asynchronous: false
            }

            Text {
                anchors.centerIn: parent
                visible: appIcon.status !== Image.Ready
                text: ((row.entry && row.entry.title) || "?").slice(0, 1).toUpperCase()
                color: Theme.accentColor
                font.pixelSize: Math.round(26 * Theme.uiScale)
                font.bold: true
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                text: (row.entry && row.entry.title) || ""
                color: row.isSelected ? Theme.fgColor : Theme.mutedColor
                font.pixelSize: Math.round(28 * Theme.uiScale)
                font.weight: Font.Medium
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            Text {
                text: (row.entry && row.entry.subtitle) || ""
                color: Theme.mutedColor
                font.pixelSize: Math.round(16 * Theme.uiScale)
                font.italic: true
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
        }

        Text {
            visible: row.isSelected
            text: "↵"
            color: Theme.accentColor
            font.pixelSize: Math.round(28 * Theme.uiScale)
        }
    }

    MouseArea {
        id: rowMouse
        anchors.fill: parent
        hoverEnabled: true
        onEntered: row.hovered()
        onClicked: row.activated(row.entry)
    }
}
