
    // ---- click the picture: pause/resume a file; arrows seek 5 s; double click = fullscreen ----
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 1000; running: true; repeat: true
        property int ticks: 0
        property real pos: 0
        function center() { return root.contentItem.mapToGlobal(videoHost.x + videoHost.width / 2, videoHost.y + videoHost.height / 2) }
        onTriggered: {
            ++ticks
            if (ticks === 2) lumivo.openUrl("@VIDEO@")
            if (ticks === 6) { const c = center(); lumivo.logUi("uitest", "UITEST_NOTE playing=" + !lumivo.paused); lumivo.logUi("uitest", "UITEST_CLICK " + c.x + " " + c.y) }
            if (ticks === 8) { lumivo.logUi("uitest", "UITEST_NOTE after click playing=" + !lumivo.paused); const c = center(); lumivo.logUi("uitest", "UITEST_CLICK " + c.x + " " + c.y) }
            if (ticks === 10) { lumivo.logUi("uitest", "UITEST_NOTE after 2nd click playing=" + !lumivo.paused); pos = lumivo.position; lumivo.logUi("uitest", "UITEST_KEY 39 1") }
            if (ticks === 11) { lumivo.logUi("uitest", "UITEST_NOTE right arrow moved " + (lumivo.position - pos).toFixed(2) + " s"); const c = center(); lumivo.logUi("uitest", "UITEST_DCLICK " + c.x + " " + c.y) }
            if (ticks === 13) {
                lumivo.logUi("uitest", "UITEST_NOTE after double click fullscreen=" + root.fullscreen + " playing=" + !lumivo.paused)
                const ok = root.fullscreen && !lumivo.paused
                root.toggleFullscreen()
                lumivo.logUi("uitest", ok ? "UITEST_DONE" : "UITEST_FAIL")
                running = false
            }
        }
    }
