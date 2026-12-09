import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Keyboard.js" as K
Rectangle {
    id: btn
    property string text: ""
    property bool primary: false
    property bool ghost: false
    property bool danger: false
    property bool icon: false
    property string glyph: ""
    // A Lucide name from IconData.js; drawn before the text with the design's 7px gap.
    property string iconName: ""
    // A chevron (or any icon) after the text: the design's dropdown buttons.
    property string trailingIcon: ""
    // Hover tooltip, for icon-only buttons.
    property string tip: ""
    // Long labels (a file name in the source button) elide in the middle.
    property int maxTextWidth: 0
    // Font-size override: 0 means Theme.fsBody, the normal button size. Narrow
    // containers (the 100px rail's account block) need a smaller size for a short
    // label, and changing VButton globally would resize every button, so this is per
    // instance.
    property int fontSize: 0
    signal clicked()

    implicitWidth: icon ? Theme.ctlHeight : (Math.min(label.implicitWidth, maxTextWidth > 0 ? maxTextWidth : label.implicitWidth)
        + (iconName.length ? 25 : 0) + (trailingIcon.length ? 19 : 0) + 32)
    implicitHeight: Theme.ctlHeight
    // Lumivo controls: a soft rectangle, never a pill.
    radius: Math.min(8, height / 2)
    // Internal visual state (not part of the component's API).
    QtObject {
        id: vis
        readonly property bool hot: hover.hovered && btn.enabled
        readonly property color dangerTint: Qt.rgba(Theme.err.r, Theme.err.g, Theme.err.b, 0.16)
    }
    // Primary: a solid accent block. Secondary: a filled surface. Ghost: no fill.
    color: primary ? (enabled ? Theme.accent : Theme.card3)
         : danger && vis.hot ? vis.dangerTint
         : ghost ? (vis.hot ? Theme.tint(0.06) : "transparent")
         : (vis.hot ? Theme.tint(0.11) : Theme.tint(0.07))
    border.width: 0
    Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast); easing.type: Easing.OutCubic } }
    // A disabled button reads as such while keeping disabled primary labels legible.
    opacity: enabled ? 1.0 : (primary ? 0.78 : 0.45)
    scale: tap.pressed ? 0.98 : 1.0
    Behavior on scale { NumberAnimation { duration: Theme.d(Theme.durFast); easing.type: Easing.OutCubic } }
    // A primary button lifts by a pixel under the pointer.
    transform: Translate {
        y: btn.primary && vis.hot && !tap.pressed ? -1 : 0
        Behavior on y { NumberAnimation { duration: Theme.d(180); easing.type: Easing.OutCubic } }
    }

    // The Midnight accent: a primary button is the gradient.
    VAccentFill {
        anchors.fill: parent
        radius: parent.radius
        visible: btn.primary && btn.enabled && Theme.accentGradient
    }
    // Hover brightening for the primary block.
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        visible: btn.primary && btn.enabled
        color: Qt.rgba(1, 1, 1, 0.12)
        opacity: vis.hot ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durFast); easing.type: Easing.OutCubic } }
    }
    // Inner highlight: a 1px lit line along the top edge of the primary block.
    Rectangle {
        visible: btn.primary && btn.enabled
        anchors.top: parent.top
        anchors.topMargin: 1
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: parent.radius * 0.6
        anchors.rightMargin: parent.radius * 0.6
        height: 1
        color: Qt.rgba(1, 1, 1, Theme.light ? 0.30 : 0.24)
    }

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 7
        VIcon {
            visible: btn.iconName.length > 0
            anchors.verticalCenter: parent.verticalCenter
            name: btn.iconName
            color: label.color
        }
        Text {
            id: label
            visible: text.length > 0
            width: Math.max(0, Math.min(implicitWidth, btn.maxTextWidth > 0 ? btn.maxTextWidth : implicitWidth,
                btn.width - 24 - (btn.iconName.length ? 25 : 0) - (btn.trailingIcon.length ? 19 : 0)))
            elide: Text.ElideMiddle
            anchors.verticalCenter: parent.verticalCenter
            text: btn.glyph.length > 0 ? btn.glyph + (btn.text.length > 0 ? "  " + btn.text : "") : btn.text
            color: btn.primary ? (btn.enabled ? (Theme.accentWhite ? Theme.accentInk : "#FFFFFF") : Theme.t3)
                 : btn.danger && vis.hot ? Theme.err
                 : btn.ghost ? (vis.hot ? Theme.accent : Qt.tint(Theme.t2, Qt.alpha(Theme.accent, 0.55)))
                 : Theme.t1
            Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
            font.family: Theme.fontUi
            font.pixelSize: btn.fontSize > 0 ? btn.fontSize : Theme.fsBody
            font.weight: btn.primary ? Font.DemiBold : Font.Medium
            font.variableAxes: btn.primary ? Theme.axesDemiBold : Theme.axesMedium
        }
        VIcon {
            visible: btn.trailingIcon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            name: btn.trailingIcon
            size: 12
            color: btn.primary ? label.color : Theme.t3
        }
    }
    ToolTip.visible: (tip.length > 0 || label.truncated) && hover.hovered
    ToolTip.delay: 500
    ToolTip.text: tip.length > 0 ? tip : label.text
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    // A tap takes no focus, so a text field being edited never saw editingFinished
    // and its onEdited value was lost when the button acted (PS5 address, screen
    // crop). Finish that edit first, as a focus change would.
    function finishTextEdit() {
        const field = btn.Window.activeFocusItem
        if (field !== btn && K.isTextInput(field)) field.focus = false
    }
    function activate() { btn.finishTextEdit(); btn.clicked() }
    // longPressThreshold 0: a click held before release still counts (it was
    // dropped after the platform long-press time, ~0.8 s).
    TapHandler { id: tap; gesturePolicy: TapHandler.WithinBounds; longPressThreshold: 0; onTapped: btn.activate() }

    // Keyboard and screen readers: Tab reaches the button, Space/Enter press it,
    // and Narrator reads its label (or its tooltip for icon-only buttons).
    // Accepting Space/Enter as ShortcutOverride keeps the window's shortcuts
    // (Space = play/pause) off them while the button has focus.
    activeFocusOnTab: enabled
    Accessible.role: Accessible.Button
    Accessible.name: text.length > 0 ? text : tip
    Accessible.description: text.length > 0 ? tip : ""
    Accessible.onPressAction: btn.activate()
    Keys.onShortcutOverride: event => event.accepted = K.isActivateKey(event)
    Keys.onPressed: event => K.activate(event, () => btn.activate())
    VFocusRing {}
}
