import QtQuick
import QtQuick.Layouts

// Dropdown results list with reveal/collapse motion. Positioning and
// sizing inputs come from Main.qml (which owns the screen/flip math).
Rectangle {
    id: panel

    property var results: []
    property int selectedIndex: 0
    property int panelY: 0
    property int listHeight: 0
    property int slideOffset: 0
    property int rowHeight: 0
    property int rowSpacing: 0
    property int rowRadius: 0
    property int slotGeneration: 0

    signal entryActivated(var entry)
    signal entryHovered(int index)

    // Collapse instantly (hidden/empty list).
    function collapse() {
        dropdownReveal.stop()
        opacity = 0
        y = panelY + slideOffset
    }

    // First results: slide + fade in.
    function reveal() {
        opacity = 0
        y = panelY + slideOffset
        dropdownReveal.restart()
    }

    // Results already visible: snap open, keep position.
    function snapOpen() {
        dropdownReveal.stop()
        opacity = 1
        y = panelY
    }

    visible: results.length > 0
    x: 0
    y: panelY + slideOffset
    opacity: 0
    width: parent ? parent.width : 0
    height: listHeight
    radius: rowRadius
    color: Theme.panelBg
    clip: true

    Behavior on height {
        NumberAnimation {
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    // Keeps the panel anchored to the search bar when the list
    // flips above it and its height animates.
    Behavior on y {
        NumberAnimation {
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    ParallelAnimation {
        id: dropdownReveal

        NumberAnimation {
            target: panel
            property: "opacity"
            from: 0
            to: 1
            duration: 270
            easing.type: Easing.OutCubic
        }

        NumberAnimation {
            target: panel
            property: "y"
            from: panel.panelY + panel.slideOffset
            to: panel.panelY
            duration: 270
            easing.type: Easing.OutCubic
        }
    }

    ListView {
        id: resultsList
        anchors.fill: parent
        anchors.margins: Math.round(8 * Theme.uiScale)
        clip: true
        spacing: panel.rowSpacing
        model: panel.results
        currentIndex: panel.selectedIndex
        highlightMoveDuration: 100

        delegate: ResultRow {
            entry: modelData
            isSelected: index === panel.selectedIndex
            rowHeight: panel.rowHeight
            rowRadius: panel.rowRadius
            slotGeneration: panel.slotGeneration
            onActivated: (entry) => panel.entryActivated(entry)
            onHovered: panel.entryHovered(index)
        }
    }
}
