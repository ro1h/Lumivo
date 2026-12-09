
    // ---- Output stabiliser from the node page's output card (node mode) ----------------------------
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 2000; running: true; repeat: true
        property int phase: 0
        onTriggered: {
            phase += 1
            if (phase === 1) lumivo.openUrl("@VIDEO@")
            if (phase === 2) root.goPage("node")
            if (phase === 3) lumivo.nrHoldStrength = 0.8
            if (phase === 5) lumivo.logUi("uitest", "UITEST_SHOT node-stabiliser")
            if (phase === 6) { lumivo.logUi("uitest", "UITEST_NOTE nodeMode=" + lumivo.nodeMode + " hold=" + lumivo.nrHoldStrength); lumivo.logUi("uitest", "UITEST_DONE"); running = false }
        }
    }
