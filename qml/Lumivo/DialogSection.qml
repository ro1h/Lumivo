// Shared dialog presentation: a section heading led by a small accent dot.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

RowLayout {
    property string text: ""
    Layout.fillWidth: true
    Layout.topMargin: 14
    Layout.bottomMargin: 4
    spacing: 8
    VAccentFill {
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: 6
        implicitHeight: 6
        radius: 3
    }
    VEyebrow { text: parent.text }
    Item { Layout.fillWidth: true }
}
