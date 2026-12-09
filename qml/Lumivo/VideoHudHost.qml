// SPDX-License-Identifier: GPL-3.0-only
// Host-owned loading and compatibility only. All subtitle/HUD drawing is external.
import QtQuick

Item {
    id: root
    property url source: ""
    property bool active: false
    property var hudState: ({})
    readonly property int hudApiVersion: 1
    readonly property bool ready: loader.status === Loader.Ready && compatible && loader.item !== null
    readonly property bool hasContent: ready && loader.item !== null && loader.item.hasContent === true
    readonly property string errorText: !active ? ""
        : String(source).length === 0 ? qsTr("HUD display package is not installed; check GameSub/ui/Hud.qml")
        : loader.status === Loader.Error ? qsTr("Failed to load the HUD display package; check GameSub/ui/Hud.qml")
        : incompatibility
    signal loadFailed(string message)
    property bool compatible: false
    property string incompatibility: ""
    enabled: false
    focus: false
    activeFocusOnTab: false
    // The owner may disable enhancement on failure. Notify after bindings settle.
    function reportFailure() { if (errorText) loadFailed(errorText) }
    onErrorTextChanged: if (errorText) Qt.callLater(reportFailure)

    Loader {
        id: loader
        objectName: "videoHudLoader"
        anchors.fill: parent
        active: root.active && String(root.source).length > 0
        source: root.source
        visible: root.ready
        onStatusChanged: {
            if (status !== Loader.Ready) {
                root.compatible = false
                root.incompatibility = ""
            }
        }
        onLoaded: {
            root.compatible = item.hudApiVersion === root.hudApiVersion
                && item.hudState !== undefined && typeof item.hasContent === "boolean"
            root.incompatibility = root.compatible ? ""
                : qsTr("HUD display package API is incompatible; install a version supporting HUD API %1").arg(root.hudApiVersion)
        }
    }
    Binding {
        target: root.ready ? loader.item : null
        property: "hudState"
        value: root.hudState
        when: root.ready
    }
}
