    // ---- V1 live launch: switch engine to 1, then resumeLast ----
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 1000; running: true; repeat: true
        property int ticks: 0
        property bool launched: false
        onTriggered: {
            ++ticks
            if (ticks < 4) return
            if (!launched) {
                if (!lumivo.xbox.state.signedIn) { lumivo.logUi("uitest", "UITEST_FAIL not signed in"); running = false; return }
                lumivo.xbox.set("transportEngine", 1)
                const ok = lumivo.xbox.resumeLast()
                lumivo.logUi("uitest", "UITEST_NOTE V1 resumeLast=" + ok)
                if (!ok) { lumivo.logUi("uitest", "UITEST_FAIL no last console"); running = false; return }
                launched = true
                return
            }
            const st = lumivo.xbox.state
            const stream = st.stream || {}
            const ss = String(stream.state || "")
            if (ticks % 5 === 0) lumivo.logUi("uitest", "UITEST_NOTE t=" + ticks + " streamState=" + ss)
            if (ss === "streaming") { lumivo.logUi("uitest", "UITEST_NOTE V1 STREAMING UP"); lumivo.logUi("uitest", "UITEST_SHOT v1-live"); lumivo.logUi("uitest", "UITEST_DONE"); running = false; return }
            const status = String(st.status || "")
            // Chinese "failed" / "error" status words (escaped).
            if (status.indexOf("\u5931\u8d25") >= 0 || status.indexOf("\u51fa\u9519") >= 0 || ss === "failed" || ss === "ended") {
                lumivo.logUi("uitest", "UITEST_NOTE V1 FAILURE: " + status)
                lumivo.logUi("uitest", "UITEST_SHOT v1-failure")
                lumivo.logUi("uitest", "UITEST_DONE")
                running = false
                return
            }
            if (ticks > 120) { lumivo.logUi("uitest", "UITEST_NOTE V1 timeout status=" + status); lumivo.logUi("uitest", "UITEST_DONE"); running = false }
        }
    }
