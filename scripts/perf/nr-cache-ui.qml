import QtQuick
Item {
    id: probe
    property string media: ""
    property string group: "pressure"
    property int stage: 0
    property double startedAt: Date.now()
    property double phaseAt: 0
    function require(ok,why){if(!ok){console.log("CACHE_UI_FAIL",why,lumivo.diagnosticsReport());Qt.exit(3)}}
    Timer {
        interval: 200;running: true;repeat: true
        onTriggered: {
            require(Date.now()-probe.startedAt<90000,"timeout")
            require(!lumivo.failed,"engine failure")
            if(probe.stage===0){
                lumivo.muted=true;lumivo.lowLatency=false
                lumivo.nrEnabled=true;lumivo.srEnabled=false;lumivo.fgEnabled=false
                lumivo.videoHdr=false;lumivo.colorEnabled=false
                require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"temporal",0),"temporal")
                require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"sizePolicy",0),"size")
                lumivo.openPath(probe.media);probe.stage=1;return
            }
            if(probe.stage===1){
                if(!lumivo.running||lumivo.applying||lumivo.position<1||!lumivo.nrActive)return
                lumivo.nrEnabled=false;probe.phaseAt=Date.now();probe.stage=2;return
            }
            if(probe.stage===2){
                if(lumivo.applying||lumivo.nrActive||Date.now()-probe.phaseAt<(probe.group==="pressure"?24000:1500))return
                if(probe.group==="invalidate")require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"sizePolicy",2),"new size key")
                lumivo.nrEnabled=true;probe.phaseAt=Date.now();probe.stage=3;return
            }
            if(probe.stage===3){
                if(lumivo.applying||!lumivo.nrActive||Date.now()-probe.phaseAt<1500)return
                console.log("CACHE_UI_RECOVERED",JSON.stringify({group:probe.group,position:lumivo.position,details:lumivo.diagnosticsReport()}))
                lumivo.nrEnabled=false;probe.phaseAt=Date.now();probe.stage=4;return
            }
            if(probe.stage===4){
                if(lumivo.applying||lumivo.nrActive||Date.now()-probe.phaseAt<1500)return
                lumivo.stopPlayback();probe.phaseAt=Date.now();probe.stage=5;return
            }
            if(probe.stage===5){
                if(lumivo.running||Date.now()-probe.phaseAt<1000)return
                console.log("CACHE_UI_PASS",probe.group);Qt.quit()
            }
        }
    }
}
