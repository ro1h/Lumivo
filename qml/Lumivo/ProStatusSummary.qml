// Professional-view reusable presentation component.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects

GridLayout {
    id: summaryRoot
    property bool compact: false
    property int maximumStatusLines: compact ? 1 : (lumivo.runOptions.length > 0 ? 1 : 2)
    columns: compact ? 2 : 1
    columnSpacing: 12
    rowSpacing: 2
    Text {
        objectName: "run-active-options"
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: summaryRoot.compact ? Math.min(implicitWidth, Math.max(0, summaryRoot.width * 0.55)) : -1
        Layout.maximumWidth: summaryRoot.compact ? Math.min(implicitWidth, Math.max(0, summaryRoot.width * 0.55)) : Infinity
        visible: lumivo.runOptions.length > 0
        text: qsTr("Enabled: %1").arg(lumivo.runOptions.join("\uff1b")) // full-width semicolon separator
        color: Theme.t2
        font.family: Theme.fontUi
        font.pixelSize: 11
        wrapMode: Text.NoWrap
        maximumLineCount: 1
        elide: Text.ElideRight
        HoverHandler { id: optionsHover }
        ToolTip.visible: optionsHover.hovered
        ToolTip.delay: 400
        ToolTip.text: text
    }
    ProStatusLight {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: summaryRoot.compact ? Math.max(0, summaryRoot.width * 0.45) : -1
        maximumLines: summaryRoot.maximumStatusLines
    }
}
