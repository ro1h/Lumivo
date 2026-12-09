import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Keyboard.js" as K
Rectangle {
    id: seg
    property var options: []      // [{ id, label }]
    property string current: ""
    signal picked(string id)

    // Separate chips with small gaps; no shared pill track.
    implicitWidth: segRow.implicitWidth
    implicitHeight: 30
    radius: 8
    color: "transparent"
    border.width: 0

    readonly property int currentIndex: {
        for (var i = 0; i < options.length; ++i)
            if (options[i].id === current) return i
        return -1
    }
    // itemAt() is not a notifying call; reading count re-runs this once the Repeater
    // has built its buttons (otherwise it stays null from the first evaluation).
    readonly property Item currentItem: (segRepeater.count > 0 && currentIndex >= 0) ? segRepeater.itemAt(currentIndex) : null

    // Read by the motion probe (G0.5): where the indicator is, and where it is going.
    readonly property real indicatorX: indicator.x
    readonly property real targetX: currentItem ? segRow.x + currentItem.x : 0

    // The selected chip: a soft accent fill with a crisp accent outline that
    // glides between chips.
    Rectangle {
        id: indicator
        visible: seg.currentItem !== null
        x: seg.currentItem ? segRow.x + seg.currentItem.x : 0
        y: segRow.y
        width: seg.currentItem ? seg.currentItem.width : 0
        height: segRow.height
        radius: 8
        color: Theme.accentSoft
        border.width: 1
        border.color: Qt.alpha(Theme.accent, Theme.light ? 0.55 : 0.6)
        Behavior on x { NumberAnimation { duration: Theme.d(220); easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: Theme.d(220); easing.type: Easing.OutCubic } }
    }

    RowLayout {
        id: segRow
        anchors.centerIn: parent
        spacing: 4
        Repeater {
            id: segRepeater
            model: seg.options
            delegate: Rectangle {
                required property var modelData
                enabled: modelData.disabled !== true
                opacity: enabled ? 1 : 0.4
                implicitWidth: segContent.implicitWidth + 16
                implicitHeight: seg.height > 0 ? seg.height : 30
                radius: 8
                color: chipHover.hovered && seg.current !== modelData.id ? Theme.tint(0.06) : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
                // { id, label, icon? }: the design's List / Node toggle carries icons.
                Row {
                    id: segContent
                    anchors.centerIn: parent
                    spacing: 6
                    VIcon {
                        visible: (modelData.icon || "").length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        name: modelData.icon || ""
                        size: 13
                        color: segLabel.color
                    }
                    Text {
                        id: segLabel
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.label
                        color: seg.current === modelData.id ? Theme.accent : Theme.t2
                        Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        font.weight: Font.Medium
                    }
                }
                HoverHandler { id: chipHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { enabled: parent.enabled; gesturePolicy: TapHandler.WithinBounds; longPressThreshold: 0; onTapped: seg.picked(modelData.id) }
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData.label
                Accessible.checkable: true
                Accessible.checked: seg.current === modelData.id
                Accessible.onPressAction: if (enabled) seg.picked(modelData.id)
            }
        }
    }

    // Keyboard: Tab reaches the group, Left/Right pick the neighbouring enabled
    // option (the window's seek shortcuts wait while it has focus).
    function step(direction) {
        const n = options.length
        if (n === 0) return
        let i = currentIndex < 0 ? (direction > 0 ? -1 : n) : currentIndex
        for (let k = 0; k < n; ++k) {
            i += direction
            if (i < 0 || i >= n) return
            if (options[i].disabled !== true) { picked(options[i].id); return }
        }
    }
    activeFocusOnTab: enabled
    Accessible.role: Accessible.Grouping
    Accessible.name: K.rowLabel(seg)
    Keys.onShortcutOverride: event => {
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) event.accepted = true
    }
    Keys.onLeftPressed: seg.step(-1)
    Keys.onRightPressed: seg.step(1)
    VFocusRing {}
}
