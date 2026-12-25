pragma Singleton

import QtQuick

// Shared palette + scale for the overlay components. Main.qml pushes the
// live values in (onPalChanged / onUiScaleChanged); everything else reads
// them from here instead of having them plumbed through every component.
QtObject {
    id: theme

    property var pal: ({
        "bg": "#1e1e2e",
        "surface": "#2a2b3d",
        "fg": "#cdd6f4",
        "muted": "#7f849c",
        "accent": "#89b4fa",
        "border": "#45475a"
    })
    property real uiScale: 1

    // Palette roles
    readonly property color panelBg: pal.bg
    readonly property color fieldBg: pal.surface
    readonly property color surface: pal.surface
    readonly property color fg: pal.fg
    readonly property color fgColor: pal.fg
    readonly property color muted: pal.muted
    readonly property color mutedColor: pal.muted
    readonly property color accentColor: pal.accent
    readonly property color border: Qt.rgba(pal.border.r, pal.border.g, pal.border.b, 0.45)
    readonly property color borderColor: Qt.rgba(pal.border.r, pal.border.g, pal.border.b, 0.45)

    // Detect dark vs light from panel background luminance
    readonly property real bgLuminance: 0.2126 * panelBg.r + 0.7152 * panelBg.g + 0.0722 * panelBg.b
    readonly property bool isDarkTheme: bgLuminance < 0.5

    // Active/hovered item: lighter on dark themes, darker on light themes
    readonly property color itemActiveBg: isDarkTheme
        ? Qt.tint(panelBg, Qt.rgba(1, 1, 1, 0.13))
        : Qt.tint(panelBg, Qt.rgba(0, 0, 0, 0.09))

    readonly property color itemHoverBg: isDarkTheme
        ? Qt.tint(panelBg, Qt.rgba(1, 1, 1, 0.07))
        : Qt.tint(panelBg, Qt.rgba(0, 0, 0, 0.045))

    function withAlpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a)
    }
}
