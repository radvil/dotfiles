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
    property int slotGeneration: 0

    // Generic row decoration from result.ui.row (task B2, validated in A1):
    // badgeTone overrides the badge-text-derived tone; accent paints a left bar.
    readonly property string declaredBadgeTone: (entry && entry.ui && entry.ui.row && entry.ui.row.badgeTone)
        ? String(entry.ui.row.badgeTone).toLowerCase() : ""
    readonly property string rowAccent: (entry && entry.ui && entry.ui.row && entry.ui.row.accent)
        ? String(entry.ui.row.accent) : ""

    signal activated(var entry)
    signal hovered()

    width: ListView.view ? ListView.view.width : 0
    height: rowHeight
    radius: rowRadius
    color: isSelected
        ? Theme.itemActiveBg
        : (rowMouse.containsMouse ? Theme.itemHoverBg : Theme.panelBg)

    // Left accent bar (ui.row.accent), sitting in the layout's left margin
    // so it never displaces or overlaps row content.
    Rectangle {
        visible: row.rowAccent !== ""
        x: Math.round(4 * Theme.uiScale)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round(4 * Theme.uiScale)
        height: Math.max(0, row.rowHeight - Math.round(20 * Theme.uiScale))
        radius: width / 2
        color: row.rowAccent
    }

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

        Rectangle {
            id: badgeChip
            property string badgeText: {
                if (!row.entry) return ""
                if (row.entry.badge) return String(row.entry.badge)
                if (row.entry.badges && row.entry.badges.length > 0) return String(row.entry.badges[0])
                return ""
            }
            property color toneColor: tone === "muted" ? Theme.mutedColor : (tone === "neovim" ? "#7FBF5F" : (tone === "warning" ? "#E8A33D" : Theme.accentColor))
            property string tone: {
                // Declared ui.row.badgeTone wins; unknown tones fall through
                // toneColor to the accent color. Undeclared keeps the
                // built-in badge-text mapping (builtin->muted, neovim->neovim).
                if (row.declaredBadgeTone !== "") return row.declaredBadgeTone
                const t = badgeText.toLowerCase()
                if (t === "builtin") return "muted"
                if (t === "neovim") return "neovim"
                return "accent"
            }
            visible: !!(row.entry && (row.entry.badge || (row.entry.badges && row.entry.badges.length > 0)))
            radius: height / 2
            color: Theme.withAlpha(toneColor, 0.14)
            border.width: 1
            border.color: Theme.withAlpha(toneColor, 0.28)
            implicitWidth: badgeLabel.implicitWidth + Math.round(24 * Theme.uiScale)
            implicitHeight: Math.round(36 * Theme.uiScale)

            Text {
                id: badgeLabel
                anchors.centerIn: parent
                text: badgeChip.badgeText
                color: badgeChip.toneColor
                font.pixelSize: Math.round(16 * Theme.uiScale)
                font.weight: Font.Medium
                font.capitalization: Font.Capitalize
            }
        }

        // Plugin QML row slot (task C3b): optional per-row component.
        // Bounded to visible delegates; only active for plugins that
        // registered a "row" slot. On error falls back to no slot.
        Loader {
            id: rowSlotLoader
            readonly property var rowSlot: (row.entry && row.entry.kind === "plugin" && typeof backend !== "undefined")
                ? backend.uiSlotForResult(row.entry, "row") : ({})
            active: !!(rowSlot && rowSlot.source)
            source: active ? rowSlot.source + "?reload=" + row.slotGeneration : ""
            asynchronous: true
            visible: status === Loader.Ready && item !== null
            Layout.preferredWidth: visible ? Math.round(120 * Theme.uiScale) : 0
            Layout.preferredHeight: visible ? Math.round(44 * Theme.uiScale) : 0

            onLoaded: {
                const slotItem = rowSlotLoader.item
                if (!slotItem)
                    return
                try {
                    slotItem.result = row.entry
                    slotItem.payload = row.entry && row.entry.payload ? row.entry.payload : ({})
                    slotItem.themePal = Theme.pal
                    slotItem.uiScale = Theme.uiScale
                } catch (e) {
                    console.warn("neoscope row slot context failed:", e)
                }
            }
            onStatusChanged: {
                if (status === Loader.Error)
                    console.warn("neoscope row slot failed:", rowSlot.plugin, rowSlot.slot, source)
            }
        }

        Text {
            opacity: row.isSelected ? 1 : 0
            text: "↵"
            color: Theme.accentColor
            font.pixelSize: Math.round(28 * Theme.uiScale)
            Layout.preferredWidth: Math.round(28 * Theme.uiScale)
            horizontalAlignment: Text.AlignHCenter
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
