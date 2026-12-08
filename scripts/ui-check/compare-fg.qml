
    // ---- split compare pauses frame generation, and says so ----
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 1000; running: true; repeat: true
        property int ticks: 0
        onTriggered: {
            ++ticks
            if (ticks === 2) { lumivo.openUrl("@VIDEO@"); lumivo.fgBackendName = "xess"; lumivo.fgEnabled = true }
            if (ticks === 8) lumivo.logUi("uitest", "UITEST_NOTE before status=" + lumivo.runStatus)
            if (ticks === 9) { lumivo.compareMode = 2; root.goPage("pro") }
            if (ticks === 10) lumivo.logUi("uitest", "UITEST_SHOT compare")
            if (ticks === 12) lumivo.logUi("uitest", "UITEST_NOTE compare status=" + lumivo.runStatus)
            if (ticks === 13) lumivo.compareMode = 0
            if (ticks === 16) {
                lumivo.logUi("uitest", "UITEST_NOTE after status=" + lumivo.runStatus)
                lumivo.logUi("uitest", "UITEST_DONE"); running = false
            }
        }
    }
