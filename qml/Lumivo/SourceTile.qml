// A home-page source tile in two sizes.
//   big:   a tall card with a gradient icon square on top, the title and one line below.
//   small: a slim row with a round icon, the title and the subtitle.
// Hover brightens the card and outlines it in the accent; press shrinks it a little.
// Keyboard: Tab focus with an accent ring, Return / Enter / Space activates.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: tile
    property string glyph
    property string title
    property string subtitle
    property bool big: false
    property bool compact: false
    property bool showTag: false
    property string tagText: ""
    signal activated()

    readonly property bool hot: hover.hovered || activeFocus
    implicitHeight: big ? (compact ? 104 : 128) : (compact ? 48 : 56)
    radius: big ? 16 : 12
    color: hot ? Theme.tint(0.085) : Theme.tint(0.045)
    Behavior on color { ColorAnimation { duration: Theme.d(160) } }
    border.width: activeFocus ? 2 : 1
    border.color: activeFocus ? Theme.accent
                : hover.hovered ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.5) : Theme.tint(0.07)
    Behavior on border.color { ColorAnimation { duration: Theme.d(160) } }

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: titleText.text
    Accessible.description: subText.text
    Accessible.onPressAction: activated()
    function activationKey(key) { return key === Qt.Key_Return || key === Qt.Key_Enter || key === Qt.Key_Space }
    Keys.onShortcutOverride: event => { if (activationKey(event.key)) event.accepted = true }
    Keys.onPressed: event => {
        if (!activationKey(event.key)) return
        event.accepted = true
        if (!event.isAutoRepeat) activated()
    }

    scale: tap.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: Theme.d(160); easing.type: Easing.OutCubic } }

    // Icon: a gradient square on big tiles, a soft circle on small ones.
    Rectangle {
        id: plate
        x: tile.big ? 16 : 12
        y: tile.big ? 16 : (tile.height - height) / 2
        width: tile.big ? (tile.compact ? 36 : 44) : (tile.compact ? 28 : 32)
        height: width
        radius: tile.big ? 12 : width / 2
        color: tile.big ? Theme.accentFrom : (tile.hot ? Theme.accentSoft : Theme.tint(0.06))
        Rectangle {
            visible: tile.big
            anchors.fill: parent
            radius: parent.radius
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Theme.accentFrom }
                GradientStop { position: 1; color: Theme.accentTo }
            }
        }
        VIcon {
            anchors.centerIn: parent
            name: tile.glyph
            size: tile.big ? 20 : 15
            color: tile.big ? "#FFFFFF" : (tile.hot ? Theme.accent : Theme.t2)
        }
    }

    ColumnLayout {
        x: tile.big ? 16 : plate.x + plate.width + 12
        width: tile.width - x - (tile.big ? 16 : 34)
        y: tile.big ? tile.height - implicitHeight - 16 : (tile.height - implicitHeight) / 2
        spacing: 1
        Text {
            id: titleText
            Layout.fillWidth: true
            text: tile.title
            color: Theme.t1
            font.family: Theme.fontUi
            font.pixelSize: tile.big ? 16 : 14
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            id: subText
            Layout.fillWidth: true
            text: tile.subtitle
            visible: text !== ""
            color: Theme.t3
            font.family: Theme.fontUi
            font.pixelSize: 12
            elide: Text.ElideRight
        }
    }

    VIcon {
        visible: !tile.big
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        name: "right"
        size: 13
        color: tile.hot ? Theme.accent : Theme.t3
    }

    Rectangle {
        visible: tile.showTag
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 10
        implicitWidth: tagLabel.implicitWidth + 12
        implicitHeight: 20
        radius: 6
        color: Theme.accentSoft
        Text {
            id: tagLabel
            anchors.centerIn: parent
            text: tile.tagText
            color: Theme.accent
            font.family: Theme.fontUi
            font.pixelSize: 11
            font.weight: Font.DemiBold
        }
    }

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: tap; onTapped: tile.activated() }
}
