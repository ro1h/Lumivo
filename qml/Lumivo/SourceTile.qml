// A home-page source tile: icon plate, title, subtitle and a chevron in one row.
// Hover: the tile lifts, a soft spotlight follows the pointer, the icon plate fills
// with the accent (gradient in Midnight) and the chevron slides forward. Press: scale.
// Keyboard: Tab focus with an accent ring, Return / Enter / Space activates.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: tile
    property string glyph
    property string title
    property string subtitle
    property bool compact: false
    property bool showTag: false
    property string tagText: ""
    signal activated()

    readonly property bool hot: hover.hovered || activeFocus
    implicitHeight: compact ? 58 : 76
    radius: Theme.rCard
    color: hot ? Theme.card2 : Theme.card
    Behavior on color { ColorAnimation { duration: Theme.d(Theme.durNormal) } }
    border.width: 1
    border.color: activeFocus ? Theme.accent
                : hover.hovered ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.42) : Theme.stroke
    Behavior on border.color { ColorAnimation { duration: Theme.d(Theme.durNormal) } }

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

    // Lift and press, on the tile's own transform so layouts keep its slot.
    transform: Translate { y: tile.hot ? -3 : 0; Behavior on y { NumberAnimation { duration: Theme.d(480); easing.bezierCurve: Theme.spring } } }
    scale: tap.pressed ? 0.975 : 1
    Behavior on scale { NumberAnimation { duration: Theme.d(420); easing.bezierCurve: Theme.spring } }

    // Pointer spotlight.
    Item {
        anchors.fill: parent
        anchors.margins: 1
        clip: true
        Image {
            readonly property real sz: tile.height * 3.2
            x: hover.point.position.x - sz / 2
            y: hover.point.position.y - sz / 2
            width: sz; height: sz
            source: Theme.accentWhite ? "intro-classic-glow-white.png" : "intro-classic-glow-amber.png"
            asynchronous: true
            opacity: hover.hovered ? 0.22 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durNormal) } }
            visible: opacity > 0.01
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: tile.compact ? 10 : 14
        anchors.rightMargin: tile.compact ? 10 : 14
        spacing: tile.compact ? 10 : 14

        Item {
            implicitWidth: tile.compact ? 36 : 44
            implicitHeight: implicitWidth
            Rectangle {
                anchors.fill: parent
                radius: width * 0.3
                color: Theme.tint(0.06)
                border.width: 1
                border.color: Theme.stroke
            }
            VAccentFill {
                anchors.fill: parent
                radius: width * 0.3
                opacity: tile.hot ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durNormal) } }
            }
            VIcon {
                anchors.centerIn: parent
                name: tile.glyph
                size: tile.compact ? 16 : 19
                color: tile.hot ? Theme.accentInk : Theme.t1
                Behavior on color { ColorAnimation { duration: Theme.d(Theme.durNormal) } }
                rotation: tile.hot ? -6 : 0
                Behavior on rotation { NumberAnimation { duration: Theme.d(480); easing.bezierCurve: Theme.spring } }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 3
            Text {
                id: titleText
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                text: tile.title
                color: Theme.t1
                font.family: Theme.fontUi
                font.pixelSize: tile.compact ? Theme.fsBody : 15
                font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
            }
            Text {
                id: subText
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                text: tile.subtitle
                color: Theme.t3
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsSmall
            }
        }

        VTag {
            visible: tile.showTag
            text: tile.tagText
            kind: "acc"
        }

        VIcon {
            name: "right"
            size: 15
            color: tile.hot ? Theme.accent : Theme.t3
            Behavior on color { ColorAnimation { duration: Theme.d(Theme.durNormal) } }
            opacity: tile.hot ? 1 : 0.6
            transform: Translate { x: tile.hot ? 3 : 0; Behavior on x { NumberAnimation { duration: Theme.d(480); easing.bezierCurve: Theme.spring } } }
        }
    }

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    ToolTip.visible: hover.hovered && (titleText.truncated || subText.truncated)
    ToolTip.text: titleText.text + " · " + subText.text
    TapHandler { id: tap; onTapped: tile.activated() }
}
