    // ---- plays @VIDEO@ for @SECONDS@ s and ends (for outside observers: OBS, RTSS) ----
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 1000; running: true; repeat: true
        property int ticks: 0
        onTriggered: {
            ++ticks
            if (ticks === 2) lumivo.openUrl("@VIDEO@")
            if (ticks % 10 === 0) lumivo.logUi("uitest", "UITEST_NOTE t=" + ticks + " status=" + lumivo.runStatus)
            if (ticks === @SECONDS@) { lumivo.logUi("uitest", "UITEST_DONE"); running = false }
        }
    }
