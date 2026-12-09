import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Keyboard.js" as K
Rectangle {
    id: sw
    property bool checked: false
    signal toggled(bool checked)
    width: Theme.switchWidth
    height: Theme.switchHeight
    // A rounded-rectangle track with a rounded-square knob.
    radius: 6
    // A disabled switch reads as such (callers may still set their own opacity).
    opacity: enabled ? 1 : 0.4
    color: checked ? Theme.accent : Theme.tint(Theme.light ? 0.16 : 0.12)
    Behavior on color { ColorAnimation { duration: Theme.d(180); easing.type: Easing.OutCubic } }
    // The Midnight accent: the on track is the gradient, faded in and out with
    // the colour.
    VAccentFill {
        anchors.fill: parent
        radius: parent.radius
        visible: Theme.accentGradient && opacity > 0
        opacity: sw.checked ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.d(180); easing.type: Easing.OutCubic } }
    }
    // Off: a faint inner edge keeps the empty track readable on any card.
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: "transparent"
        border.width: 1
        border.color: Theme.tint(Theme.light ? 0.10 : 0.06)
        opacity: sw.checked ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.d(180) } }
    }

    Rectangle {
        id: knob
        width: tap.pressed ? Theme.switchKnob + 3 : Theme.switchKnob
        height: Theme.switchKnob
        radius: 4
        color: sw.checked || Theme.light ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.86)
        border.width: sw.checked ? 0 : 1
        border.color: Qt.rgba(0, 0, 0, 0.12)
        anchors.verticalCenter: parent.verticalCenter
        x: sw.checked ? (parent.width - width - 3) : 3
        Behavior on x { NumberAnimation { duration: Theme.d(180); easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: Theme.d(150); easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Theme.d(180) } }
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    // Controlled: owners bind checked to their model and write the new value back in
    // onToggled. Assigning checked here destroyed that binding, so a value changed
    // elsewhere (a preset, another page) no longer moved the switch (GitHub #29).
    function toggle() { sw.toggled(!sw.checked) }
    TapHandler { id: tap; gesturePolicy: TapHandler.WithinBounds; longPressThreshold: 0; onTapped: sw.toggle() }

    // Keyboard and screen readers: Tab reaches it, Space/Enter toggle it, and
    // Narrator reads the enclosing row's label and the on/off state.
    activeFocusOnTab: enabled
    Accessible.role: Accessible.CheckBox
    Accessible.name: K.rowLabel(sw)
    Accessible.checkable: true
    Accessible.checked: checked
    Accessible.onToggleAction: sw.toggle()
    Accessible.onPressAction: sw.toggle()
    Keys.onShortcutOverride: event => event.accepted = K.isActivateKey(event)
    Keys.onPressed: event => K.activate(event, () => sw.toggle())
    VFocusRing {}
}
