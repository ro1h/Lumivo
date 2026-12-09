// Professional-view audioCol controls; settings remain in the shared bridge.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects

ColumnLayout {
    id: audioCol
    Layout.fillWidth: true
    spacing: 6
    VGroup {
        VRow {
            label: qsTr("Volume")
            value: Math.round(lumivo.volume * 100) + "%"
            VSlider {
                implicitWidth: 150
                from: 0; to: lumivo.maximumVolume; value: lumivo.volume; inputScale: 100
                defaultValue: 1
                onMoved: value => lumivo.volume = value
            }
        }
        VRow {
            label: qsTr("Mute")
            VSwitch {
                checked: lumivo.muted
                onToggled: checked => lumivo.muted = checked
            }
        }
        VRow {
            visible: lumivo.sourceKind === "capture"
            label: qsTr("Local audio monitoring")
            hint: qsTr("When off, recording and replay still receive audio; capture sound is not played locally.")
            VSwitch {
                objectName: "pro-capture-audio-monitor"
                checked: lumivo.preferences.captureAudioMonitor !== false
                onToggled: v => lumivo.setPreference("captureAudioMonitor", v)
            }
        }
        VRow {
            label: qsTr("Audio sync")
            hint: lumivo.audioSyncMode === 0 ? (lumivo.audioSyncLive ? qsTr("Estimated compensation ") + lumivo.audioCompensationMs.toFixed(0) + " ms" : qsTr("Auto estimate · applies to live capture card / PS5 input"))
                  : lumivo.audioSyncMode === 1 ? qsTr("Manual offset · applies to live input") : qsTr("No compensation")
            VSeg {
                options: [{ id: "0", label: qsTr("Auto estimate") }, { id: "1", label: qsTr("Manual") }, { id: "2", label: qsTr("Off", "off") }]
                current: String(lumivo.audioSyncMode)
                onPicked: id => lumivo.audioSyncMode = Number(id)
            }
        }
        VRow {
            label: qsTr("Audio offset")
            hint: qsTr("Positive delays audio, negative advances audio (Manual mode only)")
            value: lumivo.audioOffsetMs + " ms"
            VSlider {
                implicitWidth: 150
                center: true
                from: -250; to: 250; value: lumivo.audioOffsetMs; enabledControl: lumivo.audioSyncMode === 1
                onMoved: value => lumivo.audioOffsetMs = Math.round(value)
            }
        }
        VRow {
            label: qsTr("Output Device & Channels")
            hint: lumivo.audioOutputStatus || qsTr("Choose audio device, force stereo downmix, or HDMI passthrough")
            VButton {
                objectName: "pro-audio-more"
                text: qsTr("More Audio Settings…")
                ghost: true
                onClicked: lumivo.openAudioDialog()
            }
        }
    }
    VEyebrow { text: qsTr("Audio tracks") }
    Text {
        visible: lumivo.audioTracks.length === 0
        text: qsTr("This source has no selectable audio tracks.")
        color: Theme.t3
        font.family: Theme.fontUi
        font.pixelSize: Theme.fsSmall
    }
    Repeater {
        model: lumivo.audioTracks
        delegate: Rectangle {
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: 44
            radius: 12
            color: Theme.card2
            border.width: 1
            border.color: lumivo.selectedAudioTrack === modelData.index ? Theme.accent : Theme.stroke
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 12
                VEqBars {
                    active: lumivo.selectedAudioTrack === modelData.index && lumivo.running && !lumivo.paused
                    opacity: lumivo.selectedAudioTrack === modelData.index ? 1 : 0.6
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: modelData.label
                        color: Theme.t1
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                    }
                    Text {
                        text: modelData.channels > 0 ? modelData.channels + qsTr(" ch") : ""
                        color: Theme.t3
                        font.family: Theme.fontUi
                        font.pixelSize: 11
                    }
                }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: lumivo.selectedAudioTrack = modelData.index }
        }
    }
}
