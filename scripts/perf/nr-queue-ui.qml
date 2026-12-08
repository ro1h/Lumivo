import QtQuick
Item {
    id: probe
    property string media: ""
    property string backend: "fsr3"
    property int stage: 0
    property double began: Date.now()
    property double phaseAt: 0
    function require(ok,why){if(!ok){console.log("QUEUE_UI_FAIL",why,lumivo.diagnosticsReport());Qt.exit(3);throw new Error("QUEUE_UI_FAIL: "+why)}}
    function mark(name){console.log("QUEUE_UI_PHASE",JSON.stringify({name:name,backend:lumivo.fgBackendName,at:Date.now(),position:lumivo.position,nr:lumivo.nrActive,sr:lumivo.srActive,fg:lumivo.fgActive,detail:lumivo.runStatusDetail}));phaseAt=Date.now();++stage}
    Timer {
        interval: 200;running: true;repeat: true
        onTriggered: {
            require(Date.now()-probe.began<100000,"timeout");require(!lumivo.failed,"engine failure")
            if(probe.stage===0){
                lumivo.muted=true;lumivo.lowLatency=false;lumivo.colorEnabled=false;lumivo.videoHdr=false
                lumivo.nrEnabled=true;lumivo.srEnabled=true;lumivo.videoSrQuality=0;lumivo.srTargetIndex=2
                while(lumivo.nrLayers.length<2)require(lumivo.duplicateNrLayer(lumivo.nrLayers[0].index)>=0,"duplicate")
                for(let i=0;i<2;++i){require(lumivo.setNrLayerParameter(lumivo.nrLayers[i].index,"runtime",0),"runtime");require(lumivo.setNrLayerParameter(lumivo.nrLayers[i].index,"sizePolicy",0),"size");require(lumivo.setNrLayerParameter(lumivo.nrLayers[i].index,"temporal",0),"temporal")}
                lumivo.fgBackendName="dlss";lumivo.fgMultiplier=2;lumivo.fgEnabled=true;lumivo.openPath(probe.media);probe.mark("open");return
            }
            require(Date.now()-probe.phaseAt<18000,"phase did not settle")
            if(lumivo.applying||!lumivo.running||lumivo.position<1||Date.now()-probe.phaseAt<2200||!lumivo.nrActive||!lumivo.srActive)return
            if(probe.stage===1){if(!lumivo.fgActive)return;probe.mark("dlss2-active");lumivo.fgBackendName=probe.backend;lumivo.fgMultiplier=2;return}
            if(probe.stage===2){if(!lumivo.fgActive||lumivo.fgBackendName!==probe.backend)return;probe.mark(probe.backend+"-active");lumivo.fgBackendName="dlss";lumivo.fgMultiplier=3;return}
            if(probe.stage===3){if(!lumivo.fgActive||lumivo.fgBackendName!=="dlss"||lumivo.fgMultiplier!==3||lumivo.runStatusDetail.indexOf("3X")<0)return;probe.mark("dlss3-active");lumivo.fgEnabled=false;return}
            if(probe.stage===4){if(lumivo.fgActive)return;probe.mark("fg-off");lumivo.fgEnabled=true;lumivo.colorEnabled=true;return}
            if(probe.stage===5){if(!lumivo.fgActive||!lumivo.colorEnabled)return;probe.mark("color-active");lumivo.colorEnabled=false;return}
            if(probe.stage===6){if(!lumivo.fgActive||lumivo.colorEnabled)return;probe.mark("color-off");require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"temporal",1),"temporal on");return}
            if(probe.stage===7){if(!lumivo.fgActive||!lumivo.nrLayers[0].temporal)return;probe.mark("temporal-active");require(lumivo.setNrLayerParameter(lumivo.nrLayers[0].index,"temporal",0),"temporal off");return}
            if(probe.stage===8){if(!lumivo.fgActive||lumivo.nrLayers[0].temporal)return;probe.mark("temporal-off");lumivo.stopPlayback();return}
            if(probe.stage===9&&!lumivo.running){console.log("QUEUE_UI_PASS",probe.backend);Qt.quit()}
        }
    }
    Timer {interval:200;running:true;repeat:true;onTriggered:if(probe.stage===9&&!lumivo.running){console.log("QUEUE_UI_PASS",probe.backend);Qt.quit()}}
}
