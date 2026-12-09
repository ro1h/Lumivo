#pragma once
#include <optional>
#include <string_view>

namespace lumivo::ui {
enum class ObsCompatibility { Automatic, On, Off };

constexpr ObsCompatibility obsCompatibilityMode(std::string_view saved, std::optional<bool> legacy) {
    if(saved=="on")return ObsCompatibility::On;
    if(saved=="off")return ObsCompatibility::Off;
    if(saved=="auto"||!legacy)return ObsCompatibility::Automatic;
    return *legacy?ObsCompatibility::On:ObsCompatibility::Off;
}
constexpr bool obsCompatibilityEnabled(ObsCompatibility mode,bool obsRunning) {
    return mode==ObsCompatibility::On||(mode==ObsCompatibility::Automatic&&obsRunning);
}

// How the interface draws, decided in main.cpp before Qt starts (2026-10-26,
// docs/SOFTWARE_UI_DEFAULT_PLAN_2026-10-26.md). Software is the default: the
// interface then avoids a GPU scene-graph swapchain/device. Video rendering
// still uses the GPU; software drawing is not a guarantee against video-driver
// faults or all overlay interactions. Settings → Interface rendering = GPU
// draws it with the GPU again. The compatibility switches keep their meaning:
// OBS game capture and an overlay seen at start (Overlay compatibility = Auto) still draw
// in software when GPU is chosen, and LUMIVO_UI_RHI still picks a GPU renderer.
struct InterfaceRendererInputs {
    bool gpuChosen=false;        // Settings → Interface rendering = GPU
    bool obsGameCapture=false;   // Settings → OBS game capture compatibility, or --obs-game-capture
    bool overlayCompatAuto=true; // Settings → Overlay compatibility = Auto
    bool overlayRunning=false;   // RTSS / NVIDIA overlay / GamePP / Douyin live companion at start
    bool compatRestart=false;    // --overlay-compat-restart: an accepted compatibility restart
    bool rendererForced=false;   // LUMIVO_UI_RHI
};
enum class InterfaceRendererReason { Gpu, Default, ObsGameCapture, OverlayCompat };
struct InterfaceRendererDecision {
    bool software=false;
    bool overlayCompat=false;    // the overlay compatibility rule applied (logged, shown in Settings)
    InterfaceRendererReason reason=InterfaceRendererReason::Gpu;
};
constexpr InterfaceRendererDecision decideInterfaceRenderer(const InterfaceRendererInputs& in) {
    InterfaceRendererDecision d;
    d.overlayCompat=!in.obsGameCapture&&in.overlayCompatAuto&&(in.overlayRunning||in.compatRestart)&&!in.rendererForced;
    if(in.obsGameCapture){d.software=true;d.reason=InterfaceRendererReason::ObsGameCapture;}
    else if(d.overlayCompat){d.software=true;d.reason=InterfaceRendererReason::OverlayCompat;}
    else if(!in.gpuChosen&&!in.rendererForced){d.software=true;d.reason=InterfaceRendererReason::Default;}
    return d;
}
}
