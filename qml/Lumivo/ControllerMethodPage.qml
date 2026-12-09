import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts

ColumnLayout {
    id: page

    objectName: "controller-panel-method-page"
    property var bridge: null
    property var input: null
    property bool xbox: false
    property bool captureOnly: true
    readonly property bool keyboard: xbox
        ? (input?.xboxKeyboardEnabled ?? input?.keyboardEnabled) === true
        : (input?.ps5KeyboardEnabled ?? input?.keyboardEnabled) === true
    readonly property var control: (xbox ? bridge?.xboxControl : captureOnly ? bridge?.ps5Control : bridge?.ps5) || ({})
    readonly property string padName: control.pad || (control.controller ? qsTr("Controller detected") : "")
    readonly property string padDetail: padName.length > 0 && !xbox
        ? qsTr("%1 · %2").arg(padName).arg(control.gyro === true ? qsTr("gyro") : qsTr("no gyro"))
        : padName
    readonly property bool defaultProfile: !input?.profile || input.profile === "Default"
    property bool showDefaultHint: false
    property bool padMapOpen: false
    property int padMapSource: -1
    signal methodPicked()

    ConsolePadLabels { id: padLabels; xbox: page.xbox }
    // Same order and bits as GamepadButtonMap::identity(). Source 15 is SDL Misc1.
    readonly property var defaultPadMap: [
        1, 2, 4, 8,
        8192, 32768, 4096,
        1024, 2048, 256, 512,
        64, 128, 16, 32,
        0, 0, 0, 0, 0,
        16384,
        0, 0, 0, 0, 0
    ]
    readonly property int touchpadBit: 16384
    readonly property var padMap: {
        const saved = bridge && bridge.gamepadButtonMap
        return saved && saved.length === 26 ? saved : defaultPadMap
    }
    readonly property bool extraKeyIsTouchpad: padMap.length > 15 && padMap[15] === touchpadBit
    readonly property var padSources: [
        xbox ? "A" : qsTr("Bottom button"), xbox ? "B" : qsTr("Right button"),
        xbox ? "X" : qsTr("Left button"), xbox ? "Y" : qsTr("Top button"),
        xbox ? "View" : qsTr("Back"), xbox ? "Xbox" : qsTr("Guide"),
        xbox ? "Menu" : qsTr("Start"),
        qsTr("Left stick click"), qsTr("Right stick click"),
        xbox ? "LB" : qsTr("Left shoulder"), xbox ? "RB" : qsTr("Right shoulder"),
        qsTr("D-pad up"), qsTr("D-pad down"), qsTr("D-pad left"), qsTr("D-pad right"),
        qsTr("Extra button"),
        qsTr("Right paddle 1"), qsTr("Left paddle 1"), qsTr("Right paddle 2"), qsTr("Left paddle 2"),
        qsTr("Touchpad"),
        qsTr("Extra button 2"), qsTr("Extra button 3"), qsTr("Extra button 4"), qsTr("Extra button 5"), qsTr("Extra button 6")
    ]
    readonly property var padTargetItems: {
        const names = padLabels.names
        const items = [{bit: 0, label: qsTr("Don't forward")}]
        for (let action = 0; action < 16; ++action)
            items.push({bit: 1 << action, label: names[action]})
        return items
    }
    readonly property string touchpadSourceText: {
        const names = []
        for (let i = 0; i < padMap.length && i < padSources.length; ++i)
            if (padMap[i] === touchpadBit) names.push(padSources[i])
        return qsTr("Touchpad buttons: %1").arg(names.length ? names.join("\u3001") : qsTr("Not mapped")) // ideographic comma separator
    }
    function assignPad(source, target) {
        if (bridge && bridge.setGamepadButton) bridge.setGamepadButton(source, target)
    }
    function padTargetLabel(bit) {
        const choice = padTargetItems.find(item => item.bit === bit)
        return choice ? choice.label : qsTr("Don't forward")
    }

    spacing: 12

    function pick(keyboardMode) {
        if (!input) return
        input.keyboardEnabled = keyboardMode
        showDefaultHint = keyboardMode && defaultProfile
        methodPicked()
    }

    component MethodCard: AbstractButton {
        id: choice
        property string description: ""
        property string iconName: ""
        property bool chosen: false
        readonly property bool emphasized: chosen || activeFocus

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        padding: 12
        implicitHeight: Math.max(72, contentItem.implicitHeight + topPadding + bottomPadding)
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Accessible.name: text
        Accessible.description: description
        Keys.onReturnPressed: clicked()

        background: Rectangle {
            radius: Theme.rCard
            color: choice.chosen ? Theme.accentSoft : choice.hovered ? Theme.card3 : Theme.card2
            border.width: choice.emphasized ? 2 : 1
            border.color: choice.emphasized ? Theme.accent : Theme.stroke2
        }

        contentItem: RowLayout {
            spacing: 10

            VIcon {
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 2
                name: choice.iconName
                size: 20
                color: choice.chosen ? Theme.accent : Theme.t2
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 5

                Text {
                    Layout.fillWidth: true
                    text: choice.text
                    color: Theme.t1
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsBody
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                }
                Text {
                    Layout.fillWidth: true
                    text: choice.description
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsSmall
                    wrapMode: Text.Wrap
                }
            }

            VIcon {
                Layout.alignment: Qt.AlignTop
                visible: choice.chosen
                name: "check"
                color: Theme.accent
            }
        }
    }

    MethodCard {
        objectName: "controller-panel-method-physical"
        enabled: !!page.input
        text: qsTr("Physical controller")
        description: qsTr("Use a controller on this PC, including virtual controllers created by streaming apps.")
        iconName: "gamepad"
        chosen: !page.keyboard
        onClicked: page.pick(false)
    }

    MethodCard {
        objectName: "controller-panel-method-keyboard"
        enabled: !!page.input
        text: qsTr("Keyboard & mouse")
        description: qsTr("Use a keyboard and mouse as a controller, with editable bindings and aim settings.")
        iconName: "sliders"
        chosen: page.keyboard
        onClicked: page.pick(true)
    }

    Rectangle {
        objectName: "controller-panel-physical-pad"
        Layout.fillWidth: true
        visible: !page.keyboard
        implicitHeight: deviceInfo.implicitHeight + 24
        color: Theme.card2
        radius: Theme.rCard
        border.width: 1
        border.color: Theme.stroke2
        RowLayout {
            id: deviceInfo
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 10
            VIcon { name: "gamepad"; color: Theme.t2 }
            Text {
                Layout.fillWidth: true
                text: page.padDetail || qsTr("No controller detected")
                color: Theme.t1
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsBody
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
        }
    }

    Rectangle {
        id: gyroAimCard
        objectName: "controller-panel-gyro-aim"
        Layout.fillWidth: true
        visible: !page.keyboard && !page.xbox && !!page.bridge
        implicitHeight: gyroCol.implicitHeight + 24
        color: Theme.card2
        radius: Theme.rCard
        border.width: 1
        border.color: Theme.stroke2
        readonly property var cfg: page.bridge?.ps5GyroAim ?? ({})
        readonly property int mode: Number(cfg.mode ?? 0)
        readonly property bool activeMode: mode > 0

        ColumnLayout {
            id: gyroCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 10

            // Title on its own line, the two calibration buttons under it: side by
            // side they ran past the panel's right edge.
            Text {
                Layout.fillWidth: true
                text: qsTr("Gyro Aiming (Map to Right Stick)")
                color: Theme.t1
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsBody
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
            }
            Flow {
                Layout.fillWidth: true
                spacing: 8
                ControllerPanelButton {
                    objectName: "controller-panel-gyro-l2-cal"
                    text: qsTr("L2 Auto-Calibrate")
                    enabled: page.control.gyro === true
                    onClicked: page.bridge?.ps5L2AutoCalibrate?.()
                }
                ControllerPanelButton {
                    objectName: "controller-panel-gyro-cal"
                    text: qsTr("Still Calibration")
                    enabled: page.control.gyro === true
                    onClicked: page.bridge?.ps5Calibrate?.()
                }
            }

            Text {
                id: l2CalStatusText
                objectName: "controller-panel-gyro-cal-status"
                Layout.fillWidth: true
                property string statusStr: String(gyroAimCard.cfg.calStatus ?? "")
                visible: statusStr.length > 0
                text: statusStr
                color: Theme.accent
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsSmall
                wrapMode: Text.WordWrap
            }

            VRow {
                label: qsTr("Activation Mode")
                VSelect {
                    id: gyroModeBox
                    objectName: "controller-panel-gyro-mode"
                    implicitWidth: 168
                    readonly property var modeOptions: [
                        { id: "0", label: qsTr("Close") },
                        { id: "1", label: qsTr("Hold L2 only") },
                        { id: "3", label: qsTr("Hold L2 to aim or R2 to fire") }
                    ]
                    value: {
                        const m = String(gyroAimCard.mode)
                        const hit = modeOptions.find(o => o.id === m)
                        return hit ? hit.label : qsTr("Close")
                    }
                    options: modeOptions
                    onPicked: id => page.bridge?.ps5GyroAimSet?.("mode", Number(id))
                }
            }

            VRow {
                visible: gyroAimCard.activeMode
                label: qsTr("Horizontal sensitivity")
                RowLayout {
                    spacing: 8
                    VSlider {
                        id: gyroSensX
                        objectName: "controller-panel-gyro-sens-x"
                        Layout.preferredWidth: 120
                        from: 0.2; to: 8.0; stepSize: 0.1
                        valueFromModel: true
                        value: Number(gyroAimCard.cfg.sensX ?? 1.5)
                        defaultValue: 1.5
                        resettable: true
                        live: false
                        onMoved: v => page.bridge?.ps5GyroAimSet?.("sensX", v)
                    }
                    VSliderValue {
                        Layout.minimumWidth: 44
                        text: Number(gyroSensX.displayedValue).toFixed(2) + "×"
                        slider: gyroSensX
                    }
                }
            }

            VRow {
                visible: gyroAimCard.activeMode
                label: qsTr("Vertical sensitivity")
                RowLayout {
                    spacing: 8
                    VSlider {
                        id: gyroSensY
                        Layout.preferredWidth: 120
                        from: 0.2; to: 8.0; stepSize: 0.1
                        valueFromModel: true
                        value: Number(gyroAimCard.cfg.sensY ?? 1.8)
                        defaultValue: 1.8
                        resettable: true
                        live: false
                        onMoved: v => page.bridge?.ps5GyroAimSet?.("sensY", v)
                    }
                    VSliderValue {
                        Layout.minimumWidth: 44
                        text: Number(gyroSensY.displayedValue).toFixed(2) + "×"
                        slider: gyroSensY
                    }
                }
            }

            VRow {
                visible: gyroAimCard.activeMode
                label: qsTr("In-Game Deadzone Compensation")
                RowLayout {
                    spacing: 8
                    VSlider {
                        id: gyroDz
                        Layout.preferredWidth: 120
                        from: 0.0; to: 0.30; stepSize: 0.01
                        valueFromModel: true
                        value: Number(gyroAimCard.cfg.deadzone ?? 0.12)
                        defaultValue: 0.12
                        resettable: true
                        live: false
                        onMoved: v => page.bridge?.ps5GyroAimSet?.("deadzone", v)
                    }
                    VSliderValue {
                        Layout.minimumWidth: 44
                        text: Math.round(gyroDz.displayedValue * 100) + "%"
                        slider: gyroDz
                    }
                }
            }

            VRow {
                visible: gyroAimCard.activeMode
                label: qsTr("Response Curve Inversion")
                RowLayout {
                    spacing: 8
                    VSlider {
                        id: gyroCurve
                        Layout.preferredWidth: 120
                        from: 0.8; to: 2.6; stepSize: 0.05
                        valueFromModel: true
                        value: Number(gyroAimCard.cfg.curve ?? 1.0)
                        defaultValue: 1.0
                        resettable: true
                        live: false
                        onMoved: v => page.bridge?.ps5GyroAimSet?.("curve", v)
                    }
                    VSliderValue {
                        Layout.minimumWidth: 44
                        text: Number(gyroCurve.displayedValue).toFixed(2)
                        slider: gyroCurve
                    }
                }
            }

            VRow {
                visible: gyroAimCard.activeMode
                label: qsTr("Anti-Jitter Threshold")
                RowLayout {
                    spacing: 8
                    VSlider {
                        id: gyroTight
                        Layout.preferredWidth: 120
                        from: 0.0; to: 0.08; stepSize: 0.002
                        valueFromModel: true
                        value: Number(gyroAimCard.cfg.tightening ?? 0.0)
                        defaultValue: 0.0
                        resettable: true
                        live: false
                        onMoved: v => page.bridge?.ps5GyroAimSet?.("tightening", v)
                    }
                    VSliderValue {
                        Layout.minimumWidth: 44
                        text: Number(gyroTight.displayedValue).toFixed(3)
                        slider: gyroTight
                    }
                }
            }

            VRow {
                visible: gyroAimCard.activeMode
                label: qsTr("Gravity Projection (Player Space)")
                VSwitch {
                    checked: gyroAimCard.cfg.playerSpace !== false
                    onToggled: on => page.bridge?.ps5GyroAimSet?.("playerSpace", on)
                }
            }

            VRow {
                visible: gyroAimCard.activeMode
                label: qsTr("Invert Y-axis")
                VSwitch {
                    checked: gyroAimCard.cfg.invertY === true
                    onToggled: on => page.bridge?.ps5GyroAimSet?.("invertY", on)
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        objectName: "controller-panel-default-binding-hint"
        visible: page.keyboard && page.showDefaultHint && page.defaultProfile
        text: qsTr("Default bindings are active. Edit them under Bindings.")
        color: Theme.t2
        font.family: Theme.fontUi
        font.pixelSize: Theme.fsSmall
        wrapMode: Text.Wrap
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.minimumHeight: Theme.rowMinHeight
        visible: page.keyboard
        spacing: 10

        Text {
            Layout.fillWidth: true
            text: qsTr("Profile")
            color: Theme.t1
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsBody
        }
        Basic.ComboBox {
            id: profiles
            objectName: "controller-panel-method-profile"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            implicitHeight: Theme.ctlHeight
            model: page.input?.profiles || []
            currentIndex: model.indexOf(page.input?.profile || "")
            Accessible.name: qsTr("Profile")
            onActivated: page.input?.selectProfile(currentText)
            background: Rectangle {
                radius: Theme.rCtl
                color: Theme.card2
                border.width: 1
                border.color: profiles.activeFocus ? Theme.accent : Theme.stroke2
            }
            contentItem: Text {
                leftPadding: 10
                rightPadding: Theme.ctlHeight
                text: profiles.displayText === "Default" ? qsTr("Default") : profiles.displayText
                textFormat: Text.PlainText
                color: Theme.t1
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsBody
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
            }
            indicator: VIcon {
                x: profiles.width - width - 10
                y: (profiles.height - height) / 2
                name: "down"
                color: Theme.t2
            }
            popup: Popup {
                y: profiles.height
                width: profiles.width
                padding: 4
                implicitHeight: Math.min(220, contentItem.implicitHeight + padding * 2)
                background: Rectangle { radius: Theme.rCtl; color: Theme.popover; border.color: Theme.stroke2 }
                contentItem: ListView {
                    clip: true
                    implicitHeight: contentHeight
                    model: profiles.popup.visible ? profiles.delegateModel : null
                    currentIndex: profiles.highlightedIndex
                    ScrollBar.vertical: VScrollBar {}
                }
            }
            delegate: ItemDelegate {
                required property string modelData
                required property int index
                width: ListView.view ? ListView.view.width : profiles.width
                highlighted: index === profiles.highlightedIndex
                contentItem: Text {
                    text: modelData === "Default" ? qsTr("Default") : modelData
                    textFormat: Text.PlainText
                    color: Theme.t1
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsBody
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle { radius: Theme.rCtl; color: highlighted ? Theme.card3 : "transparent" }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.minimumHeight: Theme.rowMinHeight
        visible: page.keyboard
        spacing: 10

        Text {
            Layout.fillWidth: true
            text: qsTr("Also forward a controller")
            color: Theme.t1
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsBody
            wrapMode: Text.Wrap
        }

        VSwitch {
            objectName: "controller-panel-method-mix-physical"
            checked: page.input?.tuning?.mixPhysical !== false
            activeFocusOnTab: true
            border.width: activeFocus ? 1 : 0
            border.color: Theme.accent
            Accessible.role: Accessible.CheckBox
            Accessible.name: qsTr("Also forward a controller")
            Accessible.checked: checked
            onToggled: on => page.input?.setTuning("mixPhysical", on)
        }
    }

    ColumnLayout {
        objectName: "controller-panel-pad-map"
        Layout.fillWidth: true
        visible: !page.keyboard
        spacing: 8

        Text {
            Layout.fillWidth: true
            text: qsTr("Custom buttons")
            color: Theme.t1
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsBody
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
        Text {
            Layout.fillWidth: true
            text: qsTr("A third-party controller with no touchpad can use its extra button or a paddle as the touchpad click. Other buttons can be changed too.")
            color: Theme.t2
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsSmall
            wrapMode: Text.Wrap
        }
        Text {
            objectName: "controller-panel-touchpad-sources"
            Layout.fillWidth: true
            text: page.touchpadSourceText
            color: Theme.t1
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsSmall
            wrapMode: Text.Wrap
        }
        ControllerPanelButton {
            objectName: "controller-panel-touchpad-from-extra"
            Layout.fillWidth: true
            text: page.extraKeyIsTouchpad ? qsTr("Unmap the extra button from the touchpad") : qsTr("Map the extra button to the touchpad")
            onClicked: page.assignPad(15, page.extraKeyIsTouchpad ? 0 : page.touchpadBit)
        }
        ControllerPanelButton {
            objectName: "controller-panel-pad-map-reset"
            Layout.fillWidth: true
            ghost: true
            text: qsTr("Restore default buttons")
            onClicked: page.bridge && page.bridge.resetGamepadButtonMap && page.bridge.resetGamepadButtonMap()
        }
        ControllerPanelButton {
            objectName: "controller-panel-pad-map-more"
            Layout.fillWidth: true
            ghost: true
            text: page.padMapOpen ? qsTr("Hide all buttons") : qsTr("Customize all buttons")
            onClicked: page.padMapOpen = !page.padMapOpen
        }
        ColumnLayout {
            Layout.fillWidth: true
            visible: page.padMapOpen
            spacing: 4
            Repeater {
                model: page.padSources.length
                delegate: RowLayout {
                    required property int index
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        Layout.fillWidth: true
                        text: page.padSources[index]
                        color: Theme.t1
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsSmall
                        elide: Text.ElideRight
                    }
                    ControllerPanelButton {
                        objectName: "controller-panel-pad-source-" + index
                        text: page.padTargetLabel(page.padMap[index] || 0)
                        onClicked: {
                            page.padMapSource = index
                            padTargetMenu.openAt(this, "down")
                        }
                    }
                }
            }
        }
    }

    VMenu {
        id: padTargetMenu
        objectName: "controller-panel-pad-target-menu"
        title: page.padMapSource >= 0 ? page.padSources[page.padMapSource] : ""
        items: page.padTargetItems
        onPicked: (index, item) => page.assignPad(page.padMapSource, item.bit)
    }
}
