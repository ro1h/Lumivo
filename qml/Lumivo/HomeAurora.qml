// The home page's ambient light: two large, soft accent glows drifting slowly on
// independent 17 s and 23 s loops. Runs only while the home page shows on the GPU
// scene graph and motion is not reduced; otherwise the glows rest in place, so the
// idle page keeps presenting nothing (0 frames/s), as before.
import QtQuick

Item {
    id: aurora
    property bool active: true
    readonly property bool animate: active && !Theme.reduced && !(typeof vySoftwareUi !== "undefined" && vySoftwareUi)
    readonly property string glow: Theme.accentWhite ? "intro-classic-glow-white.png" : "intro-classic-glow-amber.png"
    clip: true

    property real t1: 0
    property real t2: 0
    NumberAnimation on t1 { running: aurora.animate; from: 0; to: 2 * Math.PI; duration: 17000; loops: Animation.Infinite }
    NumberAnimation on t2 { running: aurora.animate; from: 0; to: 2 * Math.PI; duration: 23000; loops: Animation.Infinite }

    Image {
        readonly property real sz: Math.max(aurora.width, aurora.height) * 0.95
        width: sz; height: sz
        x: aurora.width * 0.18 - sz / 2 + Math.cos(aurora.t1) * aurora.width * 0.06
        y: aurora.height * 0.30 - sz / 2 + Math.sin(aurora.t1) * aurora.height * 0.07
        source: aurora.glow
        asynchronous: true
        opacity: Theme.light ? 0.10 : 0.16
    }
    Image {
        readonly property real sz: Math.max(aurora.width, aurora.height) * 0.8
        width: sz; height: sz
        x: aurora.width * 0.82 - sz / 2 + Math.sin(aurora.t2) * aurora.width * 0.07
        y: aurora.height * 0.78 - sz / 2 + Math.cos(aurora.t2) * aurora.height * 0.06
        source: aurora.glow
        asynchronous: true
        opacity: Theme.light ? 0.08 : 0.13
        rotation: 180
    }
}
