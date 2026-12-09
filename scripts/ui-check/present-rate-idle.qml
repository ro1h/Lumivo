
    // ---- UI present rate: idle Minimal (12 s), then a paused video (12 s) ----------------------
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 250; running: true; repeat: true
        property int ticks: 0
        onTriggered: {
            ++ticks
            if (ticks === 2) lumivo.logUi("uitest", "UITEST_NOTE phase idle")
            if (ticks === 50) lumivo.openUrl("@VIDEO@")
            if (ticks === 58) { lumivo.togglePlayPause(); lumivo.logUi("uitest", "UITEST_NOTE phase paused") }
            if (ticks === 110) { lumivo.logUi("uitest", "UITEST_DONE"); running = false }
        }
    }
