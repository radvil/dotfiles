import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Window {
    id: root
    readonly property int screenW: (root.screen && root.screen.width > 0) ? root.screen.width : 2560
    readonly property int screenH: (root.screen && root.screen.height > 0) ? root.screen.height : 1440

    // Layout was designed at 2560x1440 (uiScale == 1 there, so sizes are
    // unchanged at that resolution); other screens shrink/grow to fit,
    // clamped so the overlay stays usable on very small/large displays.
    readonly property real uiScale: Math.max(0.6, Math.min(1.4, Math.min(screenW / 2560, screenH / 1440)))
    readonly property int searchAnchorY: Math.max(Math.round(80 * uiScale), Math.round(screenH * 0.25))

    // Equal block & inline padding around the search pill
    readonly property int panelPad: 0
    readonly property int searchHeight: Math.round(90 * uiScale)
    readonly property int searchRadius: Math.round((searchHeight + panelPad * 2) / 2)

    readonly property int rowHeight: Math.round(80 * uiScale)
    readonly property int rowSpacing: Math.round(8 * uiScale)
    readonly property int listPad: Math.round(16 * uiScale)
    readonly property int maxVisibleRows: 6

    readonly property int maxListHeight: maxVisibleRows * rowHeight + (maxVisibleRows - 1) * rowSpacing + listPad
    readonly property int visibleRowCount: Math.min(results.length, maxVisibleRows)
    readonly property int activeListHeight: results.length === 0
        ? 0
        : Math.min(maxListHeight, visibleRowCount * rowHeight + Math.max(0, visibleRowCount - 1) * rowSpacing + listPad)

    readonly property int listGap: Math.round(16 * uiScale)
    readonly property int bottomPad: Math.round(24 * uiScale)

    // Fixed window geometry: height never changes while searching, so
    // the compositor cannot reposition the window and the search pill
    // stays put. Result-count animation happens inside resultsPanel.
    readonly property int contentHeight: searchAnchorY + searchHeight + panelPad * 2
        + maxListHeight + bottomPad

    width: Math.round(960 * uiScale)
    height: contentHeight
    // Pin top-center (honored on X11; Wayland may ignore, where the
    // constant size above still guarantees no repositioning).
    x: Math.round((screenW - width) / 2)
    y: 0
    visible: false
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"

    property var pal: backend.currentPalette()
    property var results: []
    property int selectedIndex: 0
    property bool dropdownShown: false

    readonly property int panelBaseY: searchPanel.y + searchPanel.height + listGap
    readonly property int slideOffset: Math.round(18 * uiScale)

    // Palette roles
    readonly property color panelBg: pal.bg
    readonly property color fieldBg: pal.surface
    readonly property color fgColor: pal.fg
    readonly property color mutedColor: pal.muted
    readonly property color accentColor: pal.accent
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

    function refreshTheme() {
        root.pal = backend.currentPalette()
    }

    function resetToEmpty() {
        dropdownReveal.stop()
        queryInput.text = ""
        root.results = []
        root.selectedIndex = 0
        root.dropdownShown = false
        resultsPanel.opacity = 0
        resultsPanel.y = root.panelBaseY + root.slideOffset
    }

    function syncResults(nextResults) {
        const hadResults = root.results.length > 0
        root.results = nextResults
        root.selectedIndex = 0

        if (nextResults.length === 0) {
            dropdownReveal.stop()
            root.results = []
            root.selectedIndex = 0
            root.dropdownShown = false
            resultsPanel.opacity = 0
            resultsPanel.y = root.panelBaseY + root.slideOffset
        } else if (!hadResults && !root.dropdownShown) {
            root.dropdownShown = true
            resultsPanel.opacity = 0
            resultsPanel.y = root.panelBaseY + root.slideOffset
            dropdownReveal.restart()
        } else {
            dropdownReveal.stop()
            resultsPanel.opacity = 1
            resultsPanel.y = root.panelBaseY
        }
    }

    Connections {
        target: backend
        function onPaletteChanged() {
            root.refreshTheme()
        }
        function onVisibilityChanged(vis) {
            root.visible = vis
            if (vis) {
                root.refreshTheme()
                root.resetToEmpty()
                content.opacity = 0
                content.scale = 0.97
                entranceAnim.restart()
                queryInput.forceActiveFocus()
            } else {
                hideDebounce.stop()
                root.resetToEmpty()
            }
        }
        function onQueryInjected(text, submit) {
            queryInput.text = text
            queryInput.cursorPosition = text.length
            root.syncResults(backend.search(text))
            if (submit && root.results.length > 0) {
                backend.launchResult(root.results[0], false)
            }
        }
    }

    Timer {
        id: hideDebounce
        interval: 100
        repeat: false
        onTriggered: {
            if (!root.active && root.visible) {
                root.visible = false
                root.resetToEmpty()
                backend.notifyHidden()
            }
        }
    }

    onActiveChanged: {
        if (!active && visible) {
            hideDebounce.restart()
        } else {
            hideDebounce.stop()
        }
    }

    // Entrance: quick fade + slight scale-up from the top anchor.
    ParallelAnimation {
        id: entranceAnim

        NumberAnimation {
            target: content
            property: "opacity"
            from: 0
            to: 1
            duration: 160
            easing.type: Easing.OutCubic
        }

        NumberAnimation {
            target: content
            property: "scale"
            from: 0.97
            to: 1.0
            duration: 220
            easing.type: Easing.OutCubic
        }
    }

    Item {
        id: content
        anchors.fill: parent
        transformOrigin: Item.Top

    // Search card/panel behind the full-pill search bar (equal block & inline padding)
    Rectangle {
        id: searchPanel
        x: 0
        y: root.searchAnchorY
        width: parent.width
        height: root.searchHeight + root.panelPad * 2
        radius: root.searchRadius
        color: root.panelBg
        border.color: root.borderColor
        border.width: 2

        Rectangle {
            anchors.fill: parent
            anchors.margins: root.panelPad
            radius: Math.round(height / 2)
            color: root.fieldBg
            border.color: queryInput.activeFocus ? root.accentColor : root.borderColor
            border.width: queryInput.activeFocus ? 3 : 2

            Behavior on border.color {
                ColorAnimation {
                    duration: 150
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on border.width {
                NumberAnimation {
                    duration: 150
                    easing.type: Easing.OutCubic
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Math.round(32 * root.uiScale)
                anchors.rightMargin: Math.round(24 * root.uiScale)
                spacing: Math.round(20 * root.uiScale)

                Text {
                    text: "⌕"
                    color: queryInput.activeFocus ? root.accentColor : root.mutedColor
                    font.pixelSize: Math.round(56 * root.uiScale)

                    Behavior on color {
                        ColorAnimation {
                            duration: 150
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                TextField {
                    id: queryInput
                    Layout.fillWidth: true
                    placeholderText: "Search apps…"
                    color: root.fgColor
                    placeholderTextColor: root.mutedColor
                    selectedTextColor: root.fgColor
                    selectionColor: root.itemActiveBg
                    font.pixelSize: Math.round(30 * root.uiScale)
                    background: Item {}

                    onTextChanged: {
                        root.syncResults(backend.search(text))
                    }

                    Keys.onPressed: (event) => {
                        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0

                        if (event.key === Qt.Key_Escape || (ctrl && event.key === Qt.Key_BracketLeft)) {
                            hideDebounce.stop()
                            root.visible = false
                            root.resetToEmpty()
                            backend.notifyHidden()
                            event.accepted = true
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (root.results.length > 0)
                                backend.launchResult(root.results[root.selectedIndex], (event.modifiers & Qt.AltModifier) !== 0)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_N)) {
                            if (root.results.length > 0)
                                root.selectedIndex = (root.selectedIndex + 1) % root.results.length
                            event.accepted = true
                        } else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_P)) {
                            if (root.results.length > 0)
                                root.selectedIndex = (root.selectedIndex - 1 + root.results.length) % root.results.length
                            event.accepted = true
                        } else if (event.key === Qt.Key_Left) {
                            backend.cycleColorscheme(-1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Right) {
                            backend.cycleColorscheme(1)
                            event.accepted = true
                        }
                    }
                }

                Rectangle {
                    opacity: queryInput.text.length > 0 ? 1 : 0
                    visible: opacity > 0
                    width: Math.round(48 * root.uiScale)
                    height: Math.round(48 * root.uiScale)
                    radius: Math.round(24 * root.uiScale)
                    color: clearArea.containsMouse ? root.itemHoverBg : "transparent"

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 120
                            easing.type: Easing.OutCubic
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: root.mutedColor
                        font.pixelSize: Math.round(28 * root.uiScale)
                    }

                    MouseArea {
                        id: clearArea
                        anchors.fill: parent
                        enabled: queryInput.text.length > 0
                        hoverEnabled: true
                        onClicked: {
                            root.resetToEmpty()
                            queryInput.forceActiveFocus()
                        }
                    }
                }
            }
        }
    }

    // Results panel drops strictly below the pinned search card (no borders)
    Rectangle {
        id: resultsPanel
        visible: root.results.length > 0
        x: 0
        y: root.panelBaseY + root.slideOffset
        opacity: 0
        width: parent.width
        height: root.activeListHeight
        radius: root.searchRadius
        color: root.panelBg
        clip: true

        Behavior on height {
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutCubic
            }
        }

        ParallelAnimation {
            id: dropdownReveal

            NumberAnimation {
                target: resultsPanel
                property: "opacity"
                from: 0
                to: 1
                duration: 270
                easing.type: Easing.OutCubic
            }

            NumberAnimation {
                target: resultsPanel
                property: "y"
                from: root.panelBaseY + root.slideOffset
                to: root.panelBaseY
                duration: 270
                easing.type: Easing.OutCubic
            }
        }

        ListView {
            id: resultsList
            anchors.fill: parent
            anchors.margins: Math.round(8 * root.uiScale)
            clip: true
            spacing: root.rowSpacing
            model: root.results
            currentIndex: root.selectedIndex
            highlightMoveDuration: 100

            delegate: Rectangle {
                readonly property bool isSelected: index === root.selectedIndex
                width: ListView.view.width
                height: root.rowHeight
                radius: root.searchRadius
                color: isSelected
                    ? root.itemActiveBg
                    : (rowMouse.containsMouse ? root.itemHoverBg : root.panelBg)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Math.round(12 * root.uiScale)
                    anchors.rightMargin: Math.round(28 * root.uiScale)
                    spacing: Math.round(18 * root.uiScale)

                    Rectangle {
                        width: Math.round(64 * root.uiScale)
                        height: Math.round(64 * root.uiScale)
                        radius: 99
                        color: root.panelBg || "transparent"

                        Image {
                            id: appIcon
                            anchors.centerIn: parent
                            width: Math.round(44 * root.uiScale)
                            height: Math.round(44 * root.uiScale)
                            source: "image://theme/" + encodeURIComponent(modelData.icon || "")
                            cache: true
                            asynchronous: false
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: appIcon.status !== Image.Ready
                            text: (modelData.title || "?").slice(0, 1).toUpperCase()
                            color: root.accentColor
                            font.pixelSize: Math.round(26 * root.uiScale)
                            font.bold: true
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: modelData.title
                            color: isSelected ? root.fgColor : root.mutedColor
                            font.pixelSize: Math.round(28 * root.uiScale)
                            font.weight: Font.Medium
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        Text {
                            text: modelData.subtitle
                            color: root.mutedColor
                            font.pixelSize: Math.round(16 * root.uiScale)
                            font.italic: true
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                    }

                    Text {
                        visible: isSelected
                        text: "↵"
                        color: root.accentColor
                        font.pixelSize: Math.round(28 * root.uiScale)
                    }
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: root.selectedIndex = index
                    onClicked: backend.launchResult(modelData, false)
                }
            }
        }
    }
    }
}
