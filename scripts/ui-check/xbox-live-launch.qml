    // ---- real-console launch: capture the actual WebView2 startup outcome ----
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
                const ok = lumivo.xbox.resumeLast()
                lumivo.logUi("uitest", "UITEST_NOTE resumeLast=" + ok)
                if (!ok) { lumivo.logUi("uitest", "UITEST_FAIL no last console"); running = false; return }
                launched = true
                return
            }
            const st = lumivo.xbox.state
            const stream = st.stream || {}
            if (ticks % 5 === 0) lumivo.logUi("uitest", "UITEST_NOTE t=" + ticks + " status=" + (st.status || "") + " streaming=" + st.streaming + " streamState=" + (stream.state || ""))
            const ss = String(stream.state || "")
            if (ss === "streaming" || ss === "3") { lumivo.logUi("uitest", "UITEST_NOTE STREAMING UP"); lumivo.logUi("uitest", "UITEST_SHOT xbox-live"); lumivo.logUi("uitest", "UITEST_DONE"); running = false; return }
            const status = String(st.status || "")
            // Chinese "failed" / "error" status words (escaped).
            if (status.indexOf("\u5931\u8d25") >= 0 || status.indexOf("\u51fa\u9519") >= 0 || ss === "failed" || ss === "5" || ss === "ended" || ss === "4") {
                lumivo.logUi("uitest", "UITEST_NOTE FAILURE TEXT: " + status)
                lumivo.logUi("uitest", "UITEST_SHOT xbox-failure")
                lumivo.logUi("uitest", "UITEST_DONE")
                running = false
                return
            }
            if (ticks > 150) { lumivo.logUi("uitest", "UITEST_NOTE timeout status=" + status); lumivo.logUi("uitest", "UITEST_DONE"); running = false }
        }
    }
