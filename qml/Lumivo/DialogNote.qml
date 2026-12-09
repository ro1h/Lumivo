// Shared dialog presentation: a quiet note with a warm leading bar.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    property string text: ""
    Layout.fillWidth: true
    Layout.topMargin: 8
    implicitHeight: noteText.implicitHeight + 18
    radius: 8
    color: Qt.alpha(Theme.warn, 0.07)
    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: 6
        width: 2
        radius: 1
        color: Qt.alpha(Theme.warn, 0.55)
    }
    Text {
        id: noteText
        anchors.fill: parent
        anchors.margins: 9
        anchors.leftMargin: 16
        text: parent.text
        color: Theme.t2
        font.family: Theme.fontUi
        font.pixelSize: Theme.fsSmall
        wrapMode: Text.WordWrap
    }
}
