import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Window {
    id: root
    readonly property int screenH: (root.screen && root.screen.height > 0) ? root.screen.height : 1080
    readonly property int searchAnchorY: Math.max(80, Math.round(screenH * 0.25))

    // Equal block & inline padding around the search pill
    readonly property int panelPad: 0
    readonly property int searchHeight: 90
    readonly property int searchRadius: Math.round((searchHeight + panelPad * 2) / 2)

    readonly property int rowHeight: 80
    readonly property int rowSpacing: 8
    readonly property int maxVisibleRows: 6

    readonly property int maxListHeight: maxVisibleRows * rowHeight + (maxVisibleRows - 1) * rowSpacing + 16
    readonly property int visibleRowCount: Math.min(results.length, maxVisibleRows)
    readonly property int activeListHeight: results.length === 0
        ? 0
        : Math.min(maxListHeight, visibleRowCount * rowHeight + Math.max(0, visibleRowCount - 1) * rowSpacing + 16)

    width: 960
    height: searchAnchorY + searchHeight + panelPad * 2 + maxListHeight + 24
    visible: false
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"

    property var pal: backend.currentPalette()
    property var results: []
    property int selectedIndex: 0
    property bool dropdownShown: false

    readonly property int panelBaseY: searchPanel.y + searchPanel.height + 16
    readonly property int slideOffset: 18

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
                backend.launch(root.results[0].exec)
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

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 32
                anchors.rightMargin: 24
                spacing: 20

                Text {
                    text: "⌕"
                    color: queryInput.activeFocus ? root.accentColor : root.mutedColor
                    font.pixelSize: 56
                }

                TextField {
                    id: queryInput
                    Layout.fillWidth: true
                    placeholderText: "Search apps…"
                    color: root.fgColor
                    placeholderTextColor: root.mutedColor
                    selectedTextColor: root.fgColor
                    selectionColor: root.itemActiveBg
                    font.pixelSize: 30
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
                                backend.launch(root.results[root.selectedIndex].exec)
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
                    visible: queryInput.text.length > 0
                    width: 48
                    height: 48
                    radius: 24
                    color: clearArea.containsMouse ? root.itemHoverBg : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "×"
                        color: root.mutedColor
                        font.pixelSize: 28
                    }

                    MouseArea {
                        id: clearArea
                        anchors.fill: parent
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
            anchors.margins: 8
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
                    anchors.leftMargin: 12
                    anchors.rightMargin: 28
                    spacing: 18

                    Rectangle {
                        width: 64
                        height: 64
                        radius: 99
                        color: root.panelBg || "transparent"

                        Image {
                            id: appIcon
                            anchors.centerIn: parent
                            width: 44
                            height: 44
                            source: "image://theme/" + encodeURIComponent(modelData.icon || "")
                            cache: true
                            asynchronous: false
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: appIcon.status !== Image.Ready
                            text: (modelData.name || "?").slice(0, 1).toUpperCase()
                            color: root.accentColor
                            font.pixelSize: 26
                            font.bold: true
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: modelData.name
                            color: isSelected ? root.fgColor : root.mutedColor
                            font.pixelSize: 28
                            font.weight: Font.Medium
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        Text {
                            text: modelData.exec
                            color: root.mutedColor
                            font.pixelSize: 16
                            font.italic: true
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                    }

                    Text {
                        visible: isSelected
                        text: "↵"
                        color: root.accentColor
                        font.pixelSize: 28
                    }
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: root.selectedIndex = index
                    onClicked: backend.launch(modelData.exec)
                }
            }
        }
    }
}
