// The title bar: a full-width strip along the top of the window.
//
//   Left    the Lumivo mark and name (back to Home).
//   Middle  the pages as tabs; a 2 px accent line slides under the current one.
//   Right   playback-bar toggle, controller mapping, the engine dot and the
//           window buttons.
//
// Pinned (the default) it always shows. Unpinned, and in fullscreen, it slides
// away and drops back in when the pointer touches the top edge.
// Dragging the empty part of the bar moves the window; a double click maximizes.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: dockRoot
    z: 40
    anchors.top: parent ? parent.top : undefined
    width: parent ? parent.width : 0
    height: barHeight + 8

    readonly property int barHeight: 44
    required property string currentPage
    signal requestPage(string page)
    property bool maximized: false
    signal requestMinimize()
    signal requestMaximize()
    signal requestClose()
    signal requestMove()
    // The cinema pill's eye: shown on Minimal and in fullscreen, toggles the pill.
    property bool pillToggleVisible: false
    property bool pillHidden: false
    signal requestTogglePill()
    property bool controllerPanelAvailable: false
    property bool controllerPanelOpen: false
    signal requestControllerPanel()

    property bool opened: false
    property bool pinned: false
    // Review: holds one tab's tooltip shown (--tip). Tabs carry their own labels,
    // so this only marks the tab.
    property string forcedTip: ""
    // The bar's top edge, read by the motion probe (G0.5).
    readonly property real barY: bar.y

    readonly property var items: [
        { id: "home", icon: "home", tip: qsTr("Home") },
        { id: "min",  icon: "tv", tip: qsTr("Minimal") },
        { id: "pro",  icon: "sliders", tip: qsTr("Pro mode") },
        { id: "exp",  icon: "upload", tip: qsTr("Export") },
        { id: "set",  icon: "settings", tip: qsTr("Settings") }
    ]

    function open() { retract.stop(); if (!locked) opened = true }
    // Fullscreen lock (Ctrl+L): the pointer no longer brings the bar down.
    property bool locked: false
    Timer {
        id: retract
        interval: 450
        onTriggered: if (!dockRoot.pinned) dockRoot.opened = false
    }

    // A thin strip at the top edge that brings a hidden bar back.
    Item {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 8
        visible: !dockRoot.opened
        HoverHandler { onHoveredChanged: if (hovered) dockRoot.open() }
    }

    Rectangle {
        id: bar
        // Over the picture on the cinema page: cut out of the video window.
        objectName: "videoCover"
        property real coverRadius: 0
        x: 0
        y: dockRoot.opened ? 0 : -dockRoot.barHeight - 2
        width: dockRoot.width
        height: dockRoot.barHeight
        color: Theme.dockBg
        Behavior on y { NumberAnimation { duration: Theme.d(260); easing.type: Easing.OutCubic } }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Theme.tint(0.07)
        }

        // Swallow clicks and wheel events so nothing behind the bar reacts.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            hoverEnabled: true
            onPressed: mouse => mouse.accepted = true
            onWheel: wheel => wheel.accepted = true
            onDoubleClicked: dockRoot.requestMaximize()
        }
        HoverHandler {
            id: barHover
            onHoveredChanged: if (hovered) dockRoot.open(); else retract.restart()
        }
        DragHandler {
            objectName: "dock-move"
            target: null
            grabPermissions: PointerHandler.CanTakeOverFromAnything
            onActiveChanged: if (active) dockRoot.requestMove()
        }

        // --- left: brand ------------------------------------------------------
        Item {
            id: brand
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: brandRow.implicitWidth + 12
            height: 32
            Rectangle {
                anchors.fill: parent
                radius: 8
                color: brandHover.hovered ? Theme.dockHover : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.d(150) } }
            }
            Row {
                id: brandRow
                anchors.centerIn: parent
                spacing: 8
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    source: Theme.markImage
                    width: 20; height: 20
                    sourceSize: Qt.size(64, 64)
                    smooth: true
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: dockRoot.width >= 760
                    text: "Lumivo"
                    color: Theme.t1
                    font.family: Theme.fontDisplay
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }
            }
            HoverHandler { id: brandHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: dockRoot.requestPage("home") }
        }

        // --- middle: page tabs ------------------------------------------------
        Item {
            id: tabs
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: tabRow.implicitWidth

            Row {
                id: tabRow
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                spacing: 2
                Repeater {
                    id: dockItems
                    model: dockRoot.items
                    delegate: Item {
                        id: tab
                        required property var modelData
                        readonly property bool current: dockRoot.currentPage === modelData.id
                        readonly property bool compactTab: dockRoot.width < 760
                        width: tabContent.implicitWidth + 24
                        height: tabRow.height
                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width - 4
                            height: 30
                            radius: 8
                            color: tabHover.hovered && !tab.current ? Theme.dockHover : "transparent"
                            Behavior on color { ColorAnimation { duration: Theme.d(150) } }
                        }
                        Row {
                            id: tabContent
                            anchors.centerIn: parent
                            spacing: 7
                            VIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: tab.modelData.icon
                                size: 14
                                color: tab.current ? Theme.accent : Theme.dockFg
                                opacity: tab.current || tabHover.hovered ? 1 : 0.6
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !tab.compactTab || tab.current
                                text: tab.modelData.tip
                                color: tab.current ? Theme.t1 : Theme.dockFg
                                opacity: tab.current || tabHover.hovered ? 1 : 0.7
                                font.family: Theme.fontUi
                                font.pixelSize: 13
                                font.weight: tab.current ? Font.DemiBold : Font.Medium
                            }
                        }
                        VDot {
                            visible: tab.modelData.id === "exp" && lumivo.exportRunning
                            warn: true
                            x: tab.width - width - 6
                            y: 10
                            width: 6; height: 6; radius: 3
                        }
                        ToolTip.visible: (tabHover.hovered && tab.compactTab && !tab.current) || dockRoot.forcedTip === tab.modelData.id
                        ToolTip.text: tab.modelData.tip
                        ToolTip.delay: 300
                        HoverHandler { id: tabHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: dockRoot.requestPage(tab.modelData.id) }
                        Accessible.role: Accessible.PageTab
                        Accessible.name: tab.modelData.tip
                    }
                }
            }

            // The accent line under the current tab.
            Rectangle {
                id: underline
                readonly property Item target: {
                    for (let i = 0; i < dockItems.count; ++i) {
                        const it = dockItems.itemAt(i)
                        if (it && it.modelData.id === dockRoot.currentPage) return it
                    }
                    return null
                }
                visible: target !== null
                x: target ? target.x + 10 : 0
                width: target ? target.width - 20 : 0
                anchors.bottom: parent.bottom
                height: 2
                radius: 1
                color: Theme.accent
                Behavior on x { NumberAnimation { duration: Theme.d(260); easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: Theme.d(260); easing.type: Easing.OutCubic } }
            }
        }

        // --- right: tools and window buttons ----------------------------------
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            BarButton {
                objectName: "dock-pill-toggle"
                visible: dockRoot.pillToggleVisible
                iconName: dockRoot.pillHidden ? "eye" : "eyeoff"
                tipText: dockRoot.pillHidden ? qsTr("Show playback bar") : qsTr("Hide playback bar")
                onTapped: dockRoot.requestTogglePill()
            }
            ControllerPanelButton {
                objectName: "controller-panel-dock"
                anchors.verticalCenter: parent.verticalCenter
                visible: dockRoot.controllerPanelAvailable
                icon: true
                iconName: "gamepad"
                ghost: !dockRoot.controllerPanelOpen
                tip: qsTr("Controller mapping")
                onClicked: dockRoot.requestControllerPanel()
            }
            Item {
                width: 22
                height: 32
                VDot { anchors.centerIn: parent; off: !lumivo.running; warn: lumivo.captureRecovering }
                ToolTip.visible: dotHover.hovered
                ToolTip.text: lumivo.running ? qsTr("Engine running") : qsTr("Engine idle")
                HoverHandler { id: dotHover }
            }
            Rectangle { width: 1; height: 18; anchors.verticalCenter: parent.verticalCenter; color: Theme.tint(0.1) }
            Repeater {
                model: [
                    { id: "min", icon: "minus", tip: qsTr("Minimize") },
                    { id: "max", icon: "max", tip: dockRoot.maximized ? qsTr("Reset") : qsTr("Maximize") },
                    { id: "close", icon: "x", tip: qsTr("Close") }
                ]
                delegate: BarButton {
                    required property var modelData
                    objectName: "window-" + modelData.id
                    glyph: modelData.id === "max" && dockRoot.maximized ? "restore" : modelData.id
                    tipText: modelData.tip
                    danger: modelData.id === "close"
                    width: 44
                    onTapped: {
                        if (modelData.id === "min") dockRoot.requestMinimize()
                        else if (modelData.id === "max") dockRoot.requestMaximize()
                        else dockRoot.requestClose()
                    }
                }
            }
        }
    }

    // A square icon button for the right side of the bar.
    component BarButton: Item {
        id: bb
        property string iconName
        property string tipText
        property bool danger: false
        // Window buttons draw their own thin glyphs: min, max, restore or close.
        property string glyph: ""
        readonly property color glyphColor: bbHover.hovered && bb.danger ? "#FFFFFF" : Theme.dockFg
        signal tapped()
        width: 34
        height: 32
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        Rectangle {
            anchors.fill: parent
            radius: 8
            color: bbHover.hovered ? (bb.danger ? Qt.rgba(0.92, 0.25, 0.25, 0.85) : Theme.dockHover) : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.d(120) } }
        }
        Item {
            visible: bb.glyph !== ""
            anchors.centerIn: parent
            width: 10; height: 10
            opacity: bbHover.hovered ? 1 : 0.75
            Rectangle { visible: bb.glyph === "min"; anchors.centerIn: parent; width: 10; height: 1; color: bb.glyphColor }
            Rectangle { visible: bb.glyph === "max"; anchors.fill: parent; color: "transparent"; border.width: 1; border.color: bb.glyphColor; radius: 1.5 }
            Rectangle { visible: bb.glyph === "restore"; x: 2; y: 0; width: 8; height: 8; color: "transparent"; border.width: 1; border.color: bb.glyphColor; radius: 1.5 }
            Rectangle { visible: bb.glyph === "restore"; x: 0; y: 2; width: 8; height: 8; color: Theme.dockBg; border.width: 1; border.color: bb.glyphColor; radius: 1.5 }
            Rectangle { visible: bb.glyph === "close"; anchors.centerIn: parent; width: 13; height: 1; rotation: 45; color: bb.glyphColor; antialiasing: true }
            Rectangle { visible: bb.glyph === "close"; anchors.centerIn: parent; width: 13; height: 1; rotation: -45; color: bb.glyphColor; antialiasing: true }
        }
        VIcon {
            visible: bb.glyph === ""
            anchors.centerIn: parent
            name: bb.iconName
            size: 13
            color: bbHover.hovered && bb.danger ? "#FFFFFF" : Theme.dockFg
            opacity: bbHover.hovered ? 1 : 0.65
        }
        ToolTip.visible: bbHover.hovered
        ToolTip.text: bb.tipText
        ToolTip.delay: 500
        HoverHandler { id: bbHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: bb.tapped() }
    }
}
