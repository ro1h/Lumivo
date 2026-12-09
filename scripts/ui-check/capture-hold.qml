
    // ---- capture card running in Minimal mode for 70 s (external OBS game-capture check) -----------
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 1000; running: true; repeat: true
        property int ticks: 0
        onTriggered: {
            ++ticks
            if (ticks === 2) dialogs.open("capture")
            if (ticks === 5) { lumivo.startCaptureSession(); dialogs.close() }
            if (ticks === 75) { lumivo.logUi("uitest", "UITEST_DONE"); running = false }
        }
    }
