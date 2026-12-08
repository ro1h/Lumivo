import QtQuick

// Owned test loader: uses only the existing public QML bridge, no input hooks.
Item {
    id: probe
    property string media: ""
    property string group: "nr"
    property bool started: false
    property int cycle: 0
    property bool awaiting: false
    property double changeAt: 0
    property double startedAt: Date.now()
    property double settledAt: 0
    property bool targetOn: true
    property int targetLayers: 1
    property int targetPolicy: 0
    property int targetRuntime: 0
    function require(value, why) {
        if (!value) { console.log("CORE_UI_FAIL", why); Qt.exit(3) }
    }
    function change() {
        targetOn = group === "nr" ? cycle % 2 === 1 : cycle % 2 === 0
        if (group === "nr") lumivo.nrEnabled = targetOn
        if (group === "sr") lumivo.srEnabled = targetOn
        if (group === "fg") lumivo.fgEnabled = targetOn
        if (group === "runtime") {
            targetRuntime = cycle % 2 ? 0 : 2
            require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index, "runtime", targetRuntime), "runtime request")
        }
        if (group === "sizes") {
            targetPolicy = [1, 3, 2][cycle % 3]
            require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index, "sizePolicy", targetPolicy), "size request")
        }
        if (group === "layers") {
            targetLayers = 1 + (cycle + 1) % 3
            for (let i=0; i<lumivo.nrLayers.length; ++i)
                require(lumivo.setEffectEnabled(lumivo.nrLayers[i].index, i < targetLayers), "enable layer")
        }
        changeAt = Date.now(); awaiting = true
        console.log("CORE_UI_CHANGE", JSON.stringify({group:group, cycle:cycle, on:targetOn,
            layers:targetLayers, policy:targetPolicy, runtime:targetRuntime, position:lumivo.position}))
    }
    function matches() {
        if (group === "nr") return lumivo.nrActive === targetOn
        if (group === "sr") return lumivo.nrActive && lumivo.srActive === targetOn
        if (group === "fg") return lumivo.nrActive && lumivo.fgActive === targetOn
        if (group === "runtime") return lumivo.nrActive && lumivo.nrLayers[0].runtime === targetRuntime
        if (group === "sizes") return lumivo.nrActive && lumivo.nrLayers[0].sizePolicy === targetPolicy
        if (group === "layers") return lumivo.nrActive && lumivo.nrLayers.filter(x=>x.enabled).length === targetLayers
        return lumivo.nrActive
    }
    Timer {
        interval: 200; running: true; repeat: true
        onTriggered: {
            require(!lumivo.failed, "engine failure")
            require(Date.now()-probe.startedAt < 250000, "timeout")
            if (!probe.started) {
                probe.started = true
                lumivo.muted = true; lumivo.lowLatency = false
                lumivo.nrEnabled = true; lumivo.srEnabled = false; lumivo.fgEnabled = false
                lumivo.videoHdr = false; lumivo.colorEnabled = false; lumivo.videoSrQuality = 0
                lumivo.srTargetIndex = 2; lumivo.fgBackendName = "dlss"; lumivo.fgMultiplier = 2
                // Selecting a multiplier intentionally enables FG in the
                // product bridge; reset it after configuring the saved level.
                lumivo.fgEnabled = false
                while (lumivo.nrLayers.length < (probe.group === "layers" ? 3 : 1))
                    require(lumivo.duplicateNrLayer(lumivo.nrLayers[0].index)>=0,"duplicate NR")
                for (let i=0;i<lumivo.nrLayers.length;++i) {
                    require(lumivo.setNrLayerParameter(lumivo.nrLayers[i].index,"temporal",0),"temporal")
                    require(lumivo.setNrLayerParameter(lumivo.nrLayers[i].index,"sizePolicy",0),"initial size")
                    require(lumivo.setEffectEnabled(lumivo.nrLayers[i].index,i===0),"initial enable")
                }
                lumivo.openPath(probe.media)
                console.log("CORE_UI_INITIAL",JSON.stringify({group:probe.group,fg:lumivo.fgEnabled,
                    multiplier:lumivo.fgMultiplier,sr:lumivo.srEnabled,layers:lumivo.nrLayers}))
                return
            }
            if (!lumivo.running || lumivo.applying || lumivo.position <= 0) return
            if (probe.awaiting) {
                if (!probe.matches()) return
                console.log("CORE_UI_SETTLED", JSON.stringify({group:probe.group,cycle:probe.cycle,
                    observedBridgeMs:Date.now()-probe.changeAt, position:lumivo.position, nr:lumivo.nrActive,
                    sr:lumivo.srActive,fg:lumivo.fgActive,layers:lumivo.nrLayers,detail:lumivo.runStatusDetail}))
                probe.awaiting = false; probe.settledAt = Date.now(); ++probe.cycle
                if (probe.cycle>=20) {console.log("CORE_UI_PASS",probe.group);Qt.quit();return}
            }
            if (lumivo.position>45) {lumivo.seekTo(0);return}
            if (Date.now()-probe.settledAt<600) return
            probe.change()
        }
    }
}
