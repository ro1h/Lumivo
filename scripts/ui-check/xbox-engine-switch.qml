    // ---- engine selector: V1/V2 switch visible, default V1, persists ----
    function uitestFind(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        const kids = item.children || []
        for (let k = 0; k < kids.length; ++k) { const f = uitestFind(kids[k], name); if (f) return f }
        return null
    }
    Timer { interval: 150; running: true; repeat: true; onTriggered: lumivo.logUi("uitest-tick", "") }
    Timer {
        interval: 700; running: true; repeat: true
        property int ticks: 0
        onTriggered: {
            ++ticks
            if (ticks < 4) return
            if (ticks === 4) {
                if (dialogs.dialog !== "xbox") { lumivo.logUi("uitest", "UITEST_FAIL dialog=" + dialogs.dialog); running = false; return }
                const sel = uitestFind(root.contentItem, "xbox-transport-engine")
                if (!sel || !sel.visible) { lumivo.logUi("uitest", "UITEST_FAIL no engine selector"); running = false; return }
                if (String(sel.value).indexOf("V1") < 0) { lumivo.logUi("uitest", "UITEST_FAIL default not V1: " + sel.value); running = false; return }
                lumivo.logUi("uitest", "UITEST_NOTE engine selector visible, default=" + sel.value)
                lumivo.logUi("uitest", "UITEST_SHOT engine-default-v1")
                lumivo.xbox.set("transportEngine", 2)
            } else if (ticks === 6) {
                const sel = uitestFind(root.contentItem, "xbox-transport-engine")
                if (!sel || String(sel.value).indexOf("V2") < 0) { lumivo.logUi("uitest", "UITEST_FAIL V2 not applied: " + (sel ? sel.value : "gone")); running = false; return }
                lumivo.logUi("uitest", "UITEST_NOTE switched to " + sel.value)
                lumivo.logUi("uitest", "UITEST_SHOT engine-v2")
                lumivo.xbox.set("transportEngine", 1)
            } else if (ticks === 8) {
                const sel = uitestFind(root.contentItem, "xbox-transport-engine")
                const ok = sel && String(sel.value).indexOf("V1") >= 0
                lumivo.logUi("uitest", ok ? "UITEST_DONE" : "UITEST_FAIL restore=" + (sel ? sel.value : "gone"))
                running = false
            }
        }
    }
