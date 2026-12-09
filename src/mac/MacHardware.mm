#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include "MacHardware.h"
#include "MacUpscaler.h"

#include <sys/sysctl.h>
#include <sstream>

namespace lumivo::mac {

static std::string sysctlString(const char* name) {
    size_t size = 0;
    if (sysctlbyname(name, nullptr, &size, nullptr, 0) != 0 || size == 0) return {};
    std::string value(size, '\0');
    if (sysctlbyname(name, value.data(), &size, nullptr, 0) != 0) return {};
    while (!value.empty() && value.back() == '\0') value.pop_back();
    return value;
}

template <typename T>
static T sysctlNumber(const char* name, T fallback = 0) {
    T value = 0;
    size_t size = sizeof(value);
    return sysctlbyname(name, &value, &size, nullptr, 0) == 0 ? value : fallback;
}

std::string thermalStateNow() {
    switch (NSProcessInfo.processInfo.thermalState) {
    case NSProcessInfoThermalStateNominal: return "nominal";
    case NSProcessInfoThermalStateFair: return "fair";
    case NSProcessInfoThermalStateSerious: return "serious";
    case NSProcessInfoThermalStateCritical: return "critical";
    }
    return "unknown";
}

MacHardware detectHardware(id<MTLDevice> device) {
    MacHardware hw;
    hw.chip = sysctlString("machdep.cpu.brand_string");
    hw.rosetta = sysctlNumber<int>("sysctl.proc_translated") == 1;
#if defined(__arm64__) || defined(__aarch64__)
    hw.appleSilicon = !hw.rosetta;
#else
    // An x86_64 build running under Rosetta on Apple Silicon.
    hw.appleSilicon = false;
#endif
    hw.performanceCores = sysctlNumber<int>("hw.perflevel0.physicalcpu");
    hw.efficiencyCores = sysctlNumber<int>("hw.perflevel1.physicalcpu");
    hw.memoryBytes = sysctlNumber<uint64_t>("hw.memsize");
    const NSOperatingSystemVersion v = NSProcessInfo.processInfo.operatingSystemVersion;
    hw.osVersion = std::to_string(v.majorVersion) + "." + std::to_string(v.minorVersion) + "." + std::to_string(v.patchVersion);
    hw.osAtLeast14 = v.majorVersion >= 14;
    hw.thermalState = thermalStateNow();
    if (device) {
        hw.gpu = device.name.UTF8String;
        hw.unifiedMemory = device.hasUnifiedMemory;
        hw.gpuWorkingSetBytes = device.recommendedMaxWorkingSetSize;
        const MTLGPUFamily families[] = {MTLGPUFamilyApple9, MTLGPUFamilyApple8, MTLGPUFamilyApple7};
        const int numbers[] = {9, 8, 7};
        for (int i = 0; i < 3; ++i) {
            if ([device supportsFamily:families[i]]) { hw.appleGpuFamily = numbers[i]; break; }
        }
        hw.metal3 = [device supportsFamily:MTLGPUFamilyMetal3];
        hw.metalFx = metalFxSupported(device);
    }
    return hw;
}

static std::string quoted(const std::string& text) {
    std::string out = "\"";
    for (char c : text) {
        if (c == '"' || c == '\\') out += '\\';
        if (static_cast<unsigned char>(c) >= 0x20) out += c;
    }
    return out + "\"";
}

std::string MacHardware::toJson() const {
    std::ostringstream o;
    o << "{\"chip\":" << quoted(chip) << ",\"gpu\":" << quoted(gpu) << ",\"macos\":" << quoted(osVersion)
      << ",\"appleSilicon\":" << (appleSilicon ? "true" : "false") << ",\"rosetta\":" << (rosetta ? "true" : "false")
      << ",\"unifiedMemory\":" << (unifiedMemory ? "true" : "false") << ",\"performanceCores\":" << performanceCores
      << ",\"efficiencyCores\":" << efficiencyCores << ",\"memoryBytes\":" << memoryBytes
      << ",\"gpuWorkingSetBytes\":" << gpuWorkingSetBytes << ",\"appleGpuFamily\":" << appleGpuFamily
      << ",\"metal3\":" << (metal3 ? "true" : "false") << ",\"metalFx\":" << (metalFx ? "true" : "false")
      << ",\"thermal\":" << quoted(thermalState) << "}";
    return o.str();
}

} // namespace lumivo::mac
