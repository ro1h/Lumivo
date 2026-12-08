// Professional-view reusable presentation component.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects

ColumnLayout {
    id: presentationRows
    readonly property var profileTools: ("nvidiaVrrProfile" in lumivo) ? lumivo.nvidiaVrrProfile : null
    Layout.fillWidth: true
    spacing: 0
    VRow {
        label: qsTr("显示同步")
        // The explanation is long; keep it under the row so a short option strip
        // does not squeeze it into a narrow column beside the control.
        hintBelow: true
        hint: qsTr("自动（推荐）：不撕裂，也不等待垂直同步，每次刷新显示最新一帧，延迟最低 · 垂直同步：每帧都等到刷新才显示，比自动多等最多一个刷新 · 允许撕裂：可能出现撕裂线")
        VSeg {
            objectName: "presentation-display-sync"
            options: [{ id: "0", label: qsTr("允许撕裂") }, { id: "1", label: qsTr("垂直同步") }, { id: "2", label: qsTr("自动") }]
            current: String(lumivo.displaySync)
            onPicked: id => lumivo.displaySync = Number(id)
        }
    }
    // 可变刷新 (G-SYNC / FreeSync): the switch greys when the monitor cannot
    // do it. The state is read on events only; 刷新显示器状态 in the 信号
    // card asks the driver again.
    VRow {
        label: qsTr("可变刷新")
        hint: lumivo.vrrHint
        VSwitch {
            objectName: "presentation-vrr"
            enabled: lumivo.vrrState >= 2
            opacity: enabled ? 1 : 0.5
            checked: lumivo.variableRefresh
            onToggled: checked => lumivo.variableRefresh = checked
        }
    }
    // The NVIDIA driver profile only exists on an NVIDIA GPU (the check below is
    // the primary-GPU vendor); on AMD or Intel its 检查 could only fail.
    NvidiaVrrProfileRow { backend: lumivo.nvidiaLowLatencyAvailable === true ? presentationRows.profileTools : null }
    VRow {
        label: qsTr("输出上限")
        enabled: !lumivo.presentationOwned
        hint: lumivo.presentationStatus
        VSeg {
            objectName: "presentation-output-rate"
            options: [{ id: "0", label: qsTr("关闭", "off") }, { id: "1", label: qsTr("跟随显示器") }, { id: "2", label: qsTr("自定义") }]
            current: String(lumivo.outputRateMode)
            onPicked: id => lumivo.outputRateMode = Number(id)
        }
    }
    VRow {
        label: qsTr("自定义上限")
        enabled: !lumivo.presentationOwned
        visible: lumivo.outputRateMode === 2
        RowLayout {
            spacing: 6
            DialogHost.VTextField {
                objectName: "presentation-custom-fps"
                implicitWidth: 90
                text: lumivo.outputCustomFps.toFixed(3)
                onEdited: text => { const v = Number(text); if (isFinite(v)) lumivo.outputCustomFps = v }
            }
            Text { text: "FPS"; color: Theme.t3; font.family: Theme.fontUi; font.pixelSize: 11 }
        }
    }
}
