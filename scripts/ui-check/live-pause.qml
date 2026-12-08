
    // ---- capture card: pause stops processing, play resumes ----
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 1000; running: true; repeat: true
        property int ticks: 0
        onTriggered: {
            ++ticks
            if (ticks === 2) dialogs.open("capture")
            if (ticks === 4) { lumivo.nrEnabled = true; lumivo.startCaptureSession(); dialogs.close() }
            if (ticks === 10) { lumivo.logUi("uitest", "UITEST_NOTE pause"); lumivo.togglePlayPause() }
            if (ticks === 12) lumivo.logUi("uitest", "UITEST_SHOT paused")
            if (ticks === 16) { lumivo.logUi("uitest", "UITEST_NOTE resume paused=" + lumivo.paused); lumivo.togglePlayPause() }
            if (ticks === 21) { lumivo.logUi("uitest", "UITEST_NOTE end paused=" + lumivo.paused); lumivo.logUi("uitest", "UITEST_DONE"); running = false }
        }
    }
