// audio dialog: source/settings logic is owned by this component.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

DialogLayer {
    key: "audio"
    glyph: "music"
    title: qsTr("Audio settings")
    dialogWidth: 560
    actions: [{ label: qsTr("Done"), primary: true }]
    onActionTriggered: dialogHost.close()

    DialogSection { text: qsTr("Audio tracks") }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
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
                implicitHeight: 52
                radius: 12
                color: Theme.card2
                border.width: 1
                border.color: lumivo.selectedAudioTrack === modelData.index ? Theme.accent : Theme.stroke
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12
                    // .trk .bars: the playing track's bars move (M39).
                    VEqBars {
                        objectName: "audio-track-bars-" + modelData.index
                        active: lumivo.selectedAudioTrack === modelData.index && lumivo.running && !lumivo.paused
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
                    VIcon {
                        visible: lumivo.selectedAudioTrack === modelData.index
                        name: "check"
                        color: Theme.accent
                    }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: lumivo.selectedAudioTrack = modelData.index }
            }
        }
    }
    DialogSection { text: qsTr("Output") }
    DialogGroup {
        VRow {
            label: qsTr("Volume")
            value: Math.round(lumivo.volume * 100) + "%"
            VSlider {
                implicitWidth: 170
                from: 0; to: lumivo.maximumVolume; value: lumivo.volume; inputScale: 100
                defaultValue: 1
                onMoved: lumivo.volume = value
            }
        }
        VRow {
            label: qsTr("Mute")
            VSwitch {
                checked: lumivo.muted
                onToggled: checked => lumivo.muted = checked
            }
        }
    }
    DialogGroup {
        visible: lumivo.sourceKind === "capture"
        VRow {
            visible: lumivo.captureAudioInputStatus.length > 0
            label: qsTr("Capture audio input")
            hint: lumivo.captureAudioInputStatus
        }
        VRow {
            label: qsTr("Local audio monitoring")
            hint: qsTr("When off, recording and replay still receive audio; capture sound is not played locally.")
            VSwitch {
                objectName: "audio-capture-monitor"
                checked: lumivo.preferences.captureAudioMonitor !== false
                onToggled: v => lumivo.setPreference("captureAudioMonitor", v)
            }
        }
        VRow {
            label: qsTr("HDMI bitstream passthrough")
            hint: qsTr("Send captured AC-3 / DTS to your receiver. Passthrough takes exclusive control of the output, so other apps cannot play audio through it.")
            VSwitch {
                objectName: "audio-hdmi-passthrough"
                checked: lumivo.preferences.captureHdmiPassthrough === true
                onToggled: v => lumivo.setPreference("captureHdmiPassthrough", v)
            }
        }
    }
    DialogSection { text: qsTr("Audio/video sync") }
    DialogGroup {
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
            label: qsTr("Manual offset")
            hint: qsTr("Negative = sound earlier")
            value: lumivo.audioOffsetMs + " ms"
            VSlider {
                implicitWidth: 170
                center: true
                from: -250; to: 250; value: lumivo.audioOffsetMs; enabledControl: lumivo.audioSyncMode === 1
                onMoved: lumivo.audioOffsetMs = Math.round(value / 10) * 10
            }
        }
        VRow {
            label: qsTr("Current offset")
            hint: qsTr("Audio/video offset measured inside the app, not at the speakers; only for live capture card / PS5 input")
            value: lumivo.audioSkewKnown ? (lumivo.audioSkewMs >= 0 ? "+" : "") + lumivo.audioSkewMs.toFixed(0) + " ms" : qsTr("N/A")
        }
    }
    DialogSection { text: qsTr("Output device") }
    DialogGroup {
        VRow {
            label: qsTr("Output device")
            hint: lumivo.audioOutputStatus
            VSelect {
                objectName: "audio-device"
                implicitWidth: 240
                readonly property string chosen: lumivo.preferences.audioDevice || ""
                value: { const d = lumivo.audioDevices.find(x => x.id === chosen); return d ? d.label : qsTr("Follow the system default") }
                options: lumivo.audioDevices
                onPicked: id => lumivo.setPreference("audioDevice", id)
            }
        }
        VRow {
            label: qsTr("Output channels")
            hint: qsTr("For 5.1 or 7.1 PCM, select the matching speaker layout in Windows.")
            VSeg {
                objectName: "audio-output-layout"
                options: [{ id: "auto", label: qsTr("Auto") }, { id: "stereo", label: qsTr("Stereo") }]
                current: lumivo.preferences.audioForceStereo === true ? "stereo" : "auto"
                onPicked: id => lumivo.setPreference("audioForceStereo", id === "stereo")
            }
        }
    }
    // The list is read when the dialog opens: devices come and go.
    onOpened: lumivo.refreshAudioDevices()
}
