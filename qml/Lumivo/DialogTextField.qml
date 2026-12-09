// Shared dialog presentation: a filled field with an accent bar along the bottom.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: box
    property string placeholder: ""
    property alias text: field.text
    property alias validator: field.validator
    property alias echoMode: field.echoMode
    function focusEditor() {
        field.forceActiveFocus()
        field.selectAll()
    }
    signal edited(string text)
    // Every keystroke. editingFinished alone needs Enter or a focus change: typing a
    // value and clicking Connect (which takes no focus) or closing the dialog lost it.
    signal typed(string text)
    implicitHeight: 32
    radius: 8
    bottomLeftRadius: 0
    bottomRightRadius: 0
    color: field.activeFocus ? Theme.tint(0.07) : fieldHover.hovered ? Theme.tint(0.065) : Theme.tint(0.05)
    border.width: 0
    Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast); easing.type: Easing.OutCubic } }
    HoverHandler { id: fieldHover }
    // Bottom bar: stroke at rest, an accent bar grows from the centre on hover and focus.
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 2
        color: Theme.stroke2
    }
    VAccentFill {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        height: 2
        width: field.activeFocus ? parent.width : fieldHover.hovered ? parent.width * 0.5 : 0
        visible: width > 0.5
        opacity: field.activeFocus ? 1 : 0.7
        Behavior on width { NumberAnimation { duration: Theme.d(220); easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durFast) } }
    }
    TextInput {
        id: field
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 1
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.t1
        selectionColor: Qt.alpha(Theme.accent, 0.45)
        selectedTextColor: Theme.t1
        font.family: Theme.fontUi
        font.pixelSize: Theme.fsBody
        selectByMouse: true
        onEditingFinished: box.edited(text)
        onTextEdited: box.typed(text)
    }
    Text {
        anchors.verticalCenter: field.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: 12
        visible: field.text.length === 0
        text: box.placeholder
        color: Theme.t3
        font.family: Theme.fontUi
        font.pixelSize: Theme.fsBody
    }
}
