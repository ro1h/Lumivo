// Lumivo startup intro, "Signal lock" (~1.75 s), used by the dark palettes.
//
//   0.00-0.55 s  three rounded frames (the mark's shape at decreasing "resolutions")
//                converge on the centre, alternating blue and violet;
//   0.36-0.78 s  the mark resolves inside them with a soft overshoot and a blue bloom;
//   0.62-0.95 s  a light sweep crosses the mark; the letters of "Lumivo" rise one by one;
//   0.86-1.20 s  the tagline tightens into place;
//   1.22-1.75 s  mark and title glide onto the home page's own logo and title.
//
// Same host API as ClassicIntro (Main.qml): logoTarget / titleTarget, frame, revealHome,
// finished, skip(), dismiss(). One clock (`ms`) drives every property, so the intro is
// deterministic, and it only uses Image, Rectangle, Text, opacity and transforms, which
// the software scene graph also draws. Click or press any key to skip; drag moves the window.
import QtQuick

Item {
    id: intro
    property rect logoTarget: Qt.rect(width / 2 - 36, height * 0.3, 72, 72)
    property rect titleTarget: Qt.rect(width / 2 - 80, height * 0.42, 160, 48)
    property string skipText: ""
    property real ms: 0
    property bool running: false
    property real speed: 1
    property bool dismissing: false
    property var musicClock: null
    property bool followMusic: false
    property int frames: 0
    property real worstFrameMs: 0

    readonly property real handoffAt: 1220
    readonly property real total: 1750

    signal frame()
    signal revealHome()
    signal finished()

    function start() { running = true; forceActiveFocus() }
    function skip() {
        if (dismissing || ms >= total) return
        if (ms < 420) { dismiss(); return }
        if (ms < handoffAt) ms = handoffAt
        speed = 2.4
    }
    function dismiss() {
        if (dismissing) return
        dismissing = true
        revealHome()
        fadeOut.start()
    }
    NumberAnimation {
        id: fadeOut
        target: intro; property: "opacity"; to: 0
        duration: 200; easing.type: Easing.OutCubic
        onFinished: intro.finished()
    }
    FrameAnimation {
        running: intro.running && !intro.dismissing
        onTriggered: {
            intro.frame()
            ++intro.frames
            if (intro.frames > 2) intro.worstFrameMs = Math.max(intro.worstFrameMs, frameTime * 1000)
            intro.ms = Math.min(intro.total, intro.ms + Math.min(frameTime * 1000, 34) * intro.speed)
            if (intro.ms >= intro.total) {
                intro.running = false
                intro.revealHome()
                intro.finished()
            }
        }
    }

    // --- easing ----------------------------------------------------------------
    function clamp01(x) { return x < 0 ? 0 : x > 1 ? 1 : x }
    function at(a, b) { return clamp01((ms - a) / (b - a)) }
    function mix(a, b, t) { return a + (b - a) * t }
    function outCubic(t) { return 1 - Math.pow(1 - t, 3) }
    function outQuart(t) { return 1 - Math.pow(1 - t, 4) }
    function outBack(t) { const c = 1.45; return 1 + (c + 1) * Math.pow(t - 1, 3) + c * Math.pow(t - 1, 2) }
    function inOutCubic(t) { return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2 }
    function inOutSine(t) { return (1 - Math.cos(Math.PI * t)) / 2 }

    readonly property bool whiteAccent: Theme.accentWhite
    readonly property color blue: whiteAccent ? "#E8EAF2" : Theme.accentFrom
    readonly property color violet: whiteAccent ? "#B9BDCB" : Theme.accentTo

    // --- geometry ----------------------------------------------------------------
    readonly property real glide: inOutCubic(at(handoffAt, total))
    readonly property real sceneAlpha: 1 - inOutSine(at(handoffAt + 40, total))
    readonly property real cy: height * 0.42
    readonly property real heroMark: Math.round(Math.min(132, Math.max(96, height * 0.14)))
    readonly property real markIn: at(360, 780)
    readonly property real markScale: markIn <= 0 ? 0.72 : mix(0.72, 1, outBack(markIn))
    readonly property real markSize: mix(heroMark * markScale, logoTarget.width, glide)
    readonly property real markX: mix(width / 2 - heroMark * markScale / 2, logoTarget.x, glide)
    readonly property real markY: mix(cy - heroMark * markScale / 2, logoTarget.y, glide)

    readonly property real heroFont: 54
    readonly property real titleScale: mix(1, titleTarget.height / Math.max(1, heroTitle.implicitHeight), glide)
    readonly property real titleX: mix((width - heroTitle.implicitWidth) / 2, titleTarget.x, glide)
    readonly property real titleY: mix(cy + heroMark / 2 + 26, titleTarget.y, glide)

    // --- input -------------------------------------------------------------------
    focus: true
    Keys.onPressed: event => { intro.skip(); event.accepted = true }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        property point pressAt
        property bool moved: false
        onPressed: mouse => { pressAt = Qt.point(mouse.x, mouse.y); moved = false }
        onPositionChanged: mouse => {
            if (!pressed || moved || Math.hypot(mouse.x - pressAt.x, mouse.y - pressAt.y) < 6) return
            moved = true
            const w = intro.Window.window
            if (w && w.visibility === Window.Windowed) w.startSystemMove()
        }
        onClicked: if (!moved) intro.skip()
        onWheel: wheel => wheel.accepted = true
    }

    // --- canvas --------------------------------------------------------------------
    Rectangle {
        anchors.fill: parent
        radius: Theme.rWindow
        opacity: intro.sceneAlpha
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.bgInner }
            GradientStop { position: 0.55; color: Theme.bgMid }
            GradientStop { position: 1.0; color: Theme.bgOuter }
        }
    }

    // Bloom behind the mark: grows as the mark resolves, settles, then leaves with the scene.
    Image {
        readonly property real sz: intro.heroMark * intro.mix(2.2, 3.4, intro.outCubic(intro.at(360, 1100)))
        x: intro.width / 2 - sz / 2
        y: intro.cy - sz / 2
        width: sz; height: sz
        source: intro.whiteAccent ? "intro-classic-glow-white.png" : "intro-classic-glow-amber.png"
        asynchronous: true
        opacity: intro.outCubic(intro.at(380, 760)) * 0.7 * intro.sceneAlpha
        visible: opacity > 0.01
    }

    // Three frames converging: the mark's rounded square at shrinking "resolutions".
    Repeater {
        model: 3
        Rectangle {
            required property int index
            readonly property real p: intro.outQuart(intro.at(index * 70, 470 + index * 70))
            readonly property real size: intro.heroMark * intro.mix(3.1 - index * 0.55, 1.0, p)
            x: intro.width / 2 - size / 2
            y: intro.cy - size / 2
            width: size; height: size
            radius: size * 0.225
            color: "transparent"
            border.width: 1.5
            border.color: index % 2 === 0 ? intro.blue : intro.violet
            rotation: intro.mix(index % 2 === 0 ? -12 : 12, 0, p)
            opacity: Math.min(1, p * 1.6) * (1 - intro.at(380 + index * 40, 620 + index * 40)) * 0.8
            visible: opacity > 0.01
        }
    }

    // Expanding ring when the mark locks in.
    Rectangle {
        readonly property real p: intro.outQuart(intro.at(520, 1080))
        readonly property real size: intro.heroMark * intro.mix(1.0, 2.6, p)
        x: intro.width / 2 - size / 2
        y: intro.cy - size / 2
        width: size; height: size
        radius: size * 0.225
        color: "transparent"
        border.width: 1
        border.color: intro.violet
        opacity: intro.ms > 520 ? (1 - p) * 0.55 : 0
        visible: opacity > 0.01
    }

    // The mark, then a light sweep across it, clipped to the mark's box.
    Item {
        id: markBox
        x: intro.markX
        y: intro.markY
        width: intro.markSize
        height: intro.markSize
        opacity: intro.outCubic(intro.at(360, 600))
        visible: opacity > 0.01
        Image {
            anchors.fill: parent
            source: Theme.markImage
            sourceSize: Qt.size(256, 256)
            fillMode: Image.PreserveAspectFit
            smooth: true
        }
        Item {
            anchors.fill: parent
            anchors.margins: parent.width * 0.04
            clip: true
            Rectangle {
                readonly property real p: intro.inOutSine(intro.at(640, 980))
                width: parent.width * 0.34
                height: parent.height * 1.8
                y: -parent.height * 0.4
                x: intro.mix(-parent.width * 0.6, parent.width * 1.2, p)
                rotation: 20
                opacity: p > 0 && p < 1 ? 0.55 : 0
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0) }
                    GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.75) }
                    GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0) }
                }
            }
        }
    }

    // "Lumivo": each letter rises with a 45 ms stagger, then the word glides to the title.
    Row {
        id: heroTitle
        x: intro.titleX
        y: intro.titleY
        transformOrigin: Item.TopLeft
        scale: intro.titleScale
        Repeater {
            model: ["L", "u", "m", "i", "v", "o"]
            Text {
                required property string modelData
                required property int index
                readonly property real p: intro.outCubic(intro.at(640 + index * 45, 980 + index * 45))
                text: modelData
                color: Theme.t1
                font.family: Theme.fontDisplay
                font.pixelSize: intro.heroFont
                font.weight: Font.DemiBold
                font.variableAxes: Theme.axesDemiBold
                opacity: p
                transform: Translate { y: (1 - p) * 18 }
            }
        }
    }

    // Tagline: the letter spacing tightens as it fades in; it leaves before the glide.
    Text {
        readonly property real p: intro.outCubic(intro.at(860, 1200))
        anchors.horizontalCenter: parent.horizontalCenter
        y: intro.cy + intro.heroMark / 2 + 26 + heroTitle.implicitHeight + 6
        text: "BEYOND NATIVE RESOLUTION"
        color: intro.whiteAccent ? Theme.t2 : Theme.accent
        font.family: Theme.fontUi
        font.pixelSize: 12
        font.weight: Font.Medium
        font.letterSpacing: intro.mix(9, 3.2, p)
        opacity: p * (1 - intro.at(intro.handoffAt - 60, intro.handoffAt + 160))
        visible: opacity > 0.01
    }

    Text {
        visible: intro.skipText.length > 0 && !intro.dismissing
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 22
        text: intro.skipText
        color: Theme.t3
        font.family: Theme.fontUi
        font.pixelSize: Theme.fsSmall
        opacity: intro.outCubic(intro.at(300, 600)) * (1 - intro.at(intro.handoffAt, intro.handoffAt + 200))
    }
}
