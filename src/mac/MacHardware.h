// What the running Mac reports about itself: chip, GPU, memory, MetalFX,
// thermal state. Only values the system returns; nothing is looked up from a
// table of assumed performance.
#pragma once
#include <cstdint>
#include <string>

#ifdef __OBJC__
#import <Metal/Metal.h>
#endif

namespace lumivo::mac {

struct MacHardware {
    std::string chip;            // sysctl machdep.cpu.brand_string, e.g. "Apple M2 Pro"
    std::string gpu;             // MTLDevice.name
    std::string osVersion;       // "15.1.0"
    bool appleSilicon = false;   // arm64 host, not under Rosetta
    bool rosetta = false;        // sysctl.proc_translated
    bool unifiedMemory = false;
    int performanceCores = 0;
    int efficiencyCores = 0;
    uint64_t memoryBytes = 0;
    uint64_t gpuWorkingSetBytes = 0; // recommendedMaxWorkingSetSize
    int appleGpuFamily = 0;      // highest MTLGPUFamilyAppleN supported (7 = M1, 8 = M2, 9 = M3/M4)
    bool metal3 = false;
    bool metalFx = false;
    std::string thermalState;    // nominal / fair / serious / critical
    bool osAtLeast14 = false;

    std::string toJson() const;
};

#ifdef __OBJC__
MacHardware detectHardware(id<MTLDevice> device);
#endif
// Current NSProcessInfo thermal state as text, cheap enough to poll.
std::string thermalStateNow();

} // namespace lumivo::mac
