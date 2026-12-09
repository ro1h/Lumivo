cmake_minimum_required(VERSION 3.24)

# macOS: native Apple Silicon only (no Rosetta), macOS 14 Sonoma or later.
# Must be set before project() to reach every compile and link line.
if(CMAKE_HOST_APPLE)
  set(CMAKE_OSX_DEPLOYMENT_TARGET "14.0" CACHE STRING "Minimum macOS version")
  set(CMAKE_OSX_ARCHITECTURES "arm64" CACHE STRING "macOS architectures")
endif()

project(lumivo VERSION 0.1.1 LANGUAGES C CXX)

# The Windows runtime needs the resource compiler; Linux does not have one.
if(WIN32)
  enable_language(RC)
endif()
# Moonlight/Xbox have C sources independently of the optional PS5 backend.
# Shown in the EXE's version resource and in the package name. CMake versions
# must be numeric, so the beta marker lives here instead.
set(LUMIVO_DISPLAY_VERSION "${PROJECT_VERSION}" CACHE STRING "Human-readable version string")
# The cache keeps the first value it ever saw, so a release that bumps
# project(VERSION) used to ship an EXE still stamped with the previous display
# string. Re-align it whenever the cached label does not start with the project
# version; an explicit matching label (e.g. "1.4.0beta") is still honoured.
if(NOT LUMIVO_DISPLAY_VERSION MATCHES "^${PROJECT_VERSION}")
  message(STATUS "LUMIVO_DISPLAY_VERSION ${LUMIVO_DISPLAY_VERSION} does not match project ${PROJECT_VERSION}; using ${PROJECT_VERSION}")
  set(LUMIVO_DISPLAY_VERSION "${PROJECT_VERSION}" CACHE STRING "Human-readable version string" FORCE)
endif()

# ---------------------------------------------------------------------------
# Linux: the OBS filter module only. Every target below is COM / D3D11 / D3D12
# / Win32 bound, so the portable part of the pipeline lives in linux/ instead
# of growing ifdefs through 100k lines of Windows code. See docs/OBS_FILTER.md.
# ---------------------------------------------------------------------------
# macOS: the portable checks (arithmetic, diagnostics, QML interface); see macos/.
if(APPLE)
  add_subdirectory(macos)
  return()
endif()
if(NOT WIN32)
  add_subdirectory(linux/obs)
  return()
endif()
add_subdirectory(src/virtualcam)

# Ninja matches the localized /showIncludes prefix against the compiler's
# piped output. Keep the bytes as emitted, which may differ from the console
# code page.
if(MSVC AND CMAKE_GENERATOR MATCHES "Ninja")
  set(LUMIVO_INCLUDE_PROBE "${CMAKE_CURRENT_BINARY_DIR}/CMakeFiles/lumivo-include-probe")
  file(WRITE "${LUMIVO_INCLUDE_PROBE}.h" "// Dependency parser probe\n")
  file(WRITE "${LUMIVO_INCLUDE_PROBE}.cpp" "#include \"lumivo-include-probe.h\"\n")
  execute_process(COMMAND "${CMAKE_CXX_COMPILER}" /nologo /utf-8 /showIncludes /c /TP "${LUMIVO_INCLUDE_PROBE}.cpp" "/Fo${LUMIVO_INCLUDE_PROBE}.obj"
    OUTPUT_VARIABLE LUMIVO_INCLUDE_OUTPUT ERROR_VARIABLE LUMIVO_INCLUDE_OUTPUT
    RESULT_VARIABLE LUMIVO_INCLUDE_RESULT ENCODING NONE)
  if(NOT LUMIVO_INCLUDE_RESULT EQUAL 0 OR NOT LUMIVO_INCLUDE_OUTPUT MATCHES "(^|[\r\n])([^\r\n]*: )[ ]*[A-Za-z]:[^\r\n]*lumivo-include-probe.h")
    message(FATAL_ERROR "Unable to verify MSVC/Ninja header dependency prefix")
  endif()
  set(CMAKE_CL_SHOWINCLUDES_PREFIX "${CMAKE_MATCH_2}")
endif()

# ---------------------------------------------------------------------------
# Lumivo cache variables and feature switches (Playbook section 5.1).
# Machine-specific absolute paths are resolved by scripts/build.ps1 at
# configure time; CMakePresets.json stays free of local paths.
# ---------------------------------------------------------------------------
set(LUMIVO_DLSS_SDK_ROOT "" CACHE PATH "NVIDIA DLSS SDK root")
set(LUMIVO_NVOF_SDK_ROOT "" CACHE PATH "NVIDIA Optical Flow SDK root")
if(NOT LUMIVO_NVOF_SDK_ROOT)
  set(LUMIVO_NVOF_CANDIDATE "${CMAKE_CURRENT_SOURCE_DIR}/third_party_local/nvidia/Optical_Flow_SDK_5.0.7")
  if(EXISTS "${LUMIVO_NVOF_CANDIDATE}/NvOFInterface/nvOpticalFlowCommon.h")
    set(LUMIVO_NVOF_SDK_ROOT "${LUMIVO_NVOF_CANDIDATE}")
  endif()
endif()
set(LUMIVO_RUNTIME_ROOT "" CACHE PATH "Local NVIDIA runtime root")
set(LUMIVO_FFMPEG_ROOT "" CACHE PATH "vcpkg-installed x64-windows root with FFmpeg (player deps)")
option(LUMIVO_ENABLE_DEINTERLACE "Enable optional LGPL FFmpeg deinterlacing module" ON)
set(LUMIVO_CLIP_TOOLS_ROOT "" CACHE PATH "vcpkg-installed x64-windows root with openh264-enabled FFmpeg (clip tooling only)")

option(LUMIVO_ENABLE_EXPERIMENTAL_DLSSNR
  "Enable local-only experimental Feature 18 adapter" OFF)
option(LUMIVO_ENABLE_REMOTEPLAY "Build PS5 Remote Play with pinned Chiaki source" OFF)
option(LUMIVO_ENABLE_MOONLIGHT "Build the Moonlight / Sunshine streaming core (pinned moonlight-common-c)" OFF)
option(LUMIVO_ENABLE_XBOX "Build Xbox home streaming (unofficial; libdatachannel from the vcpkg tree)" OFF)
option(LUMIVO_ENABLE_DLSS_SR "Enable public DLSS SR backend" OFF)
option(LUMIVO_ENABLE_DLSS_FG "Enable public DLSSG backend" OFF)
option(LUMIVO_ENABLE_NVOF "Enable NVIDIA Optical Flow guidance" OFF)
option(LUMIVO_ENABLE_D3D12_DEBUG "Enable D3D12 debug layer" ON)
set(LUMIVO_FIDELITYFX_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/third_party_local/amd/FidelityFX-SDK/sdk" CACHE PATH "Local official FidelityFX SDK 1.1.4")
set(LUMIVO_XESS_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/third_party_local/intel/xess-3.0.2" CACHE PATH "Local Intel XeSS SDK 3.0.2")
set(_lumivo_fidelityfx_default "${CMAKE_CURRENT_SOURCE_DIR}/third_party_local/amd/FidelityFX-SDK-2.4.0/Kits/FidelityFX")
if(NOT EXISTS "${_lumivo_fidelityfx_default}/api/include/ffx_api_loader.h" AND
   EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/third_party_local/amd/FidelityFX-SDK-2.3.0/Kits/FidelityFX/api/include/ffx_api_loader.h")
  set(_lumivo_fidelityfx_default "${CMAKE_CURRENT_SOURCE_DIR}/third_party_local/amd/FidelityFX-SDK-2.3.0/Kits/FidelityFX")
endif()
set(LUMIVO_FIDELITYFX2_ROOT "${_lumivo_fidelityfx_default}" CACHE PATH "Local AMD FidelityFX SDK Kits/FidelityFX tree")

list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
include(LumivoWarnings)
include(LumivoShaders)

# NVIDIA's static NGX core shim (nvsdk_ngx_s*.lib) is built against the
# static CRT (MT/MTd); match it for the diagnostic tools that link it.
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

# Moonlight targets come after the runtime setting: they link into the same
# executables as the rest of the engine, so they must use the static CRT too.
if(LUMIVO_ENABLE_MOONLIGHT)
  set(LUMIVO_ROOT "${CMAKE_CURRENT_SOURCE_DIR}")
  include(LumivoMoonlight)
  lumivo_apply_warnings(lumivo_moonlight_protocol)
  add_executable(lumivo_moonlight_protocol_tests tests/moonlight/ProtocolTests.cpp)
  target_compile_features(lumivo_moonlight_protocol_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_moonlight_protocol_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_moonlight_protocol_tests PRIVATE lumivo_moonlight_protocol)
  lumivo_apply_warnings(lumivo_moonlight_protocol_tests)
  # The same fake host as a process, for the end-to-end UI check (scripts/moonlight/ui-demo.py).
  add_executable(lumivo_moonlight_mockhost tests/moonlight/MockHostServer.cpp)
  target_compile_features(lumivo_moonlight_mockhost PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_moonlight_mockhost PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_moonlight_mockhost PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/tests/moonlight)
  target_link_libraries(lumivo_moonlight_mockhost PRIVATE lumivo_moonlight_protocol)
endif()

# ---------------------------------------------------------------------------
# Targets grow phase by phase; only what actually compiles is declared.
# ---------------------------------------------------------------------------
add_library(lumivo_base STATIC
  src/base/Log.cpp
  src/base/PrivateFrameTrace.cpp
  src/base/NgxResult.cpp
  src/base/FileIdentity.cpp
  src/base/LauncherInstance.cpp
  src/base/InstanceWindow.cpp
  src/base/RuntimePaths.cpp
  src/base/NetworkHistory.cpp
  src/base/ThunkHook.cpp
  # .cube parsing, the runtime LUT store and named colour looks: low level, no
  # D3D12, shared by the ingest pipeline and the settings/import paths.
  src/engine/ColorLut.cpp
  src/engine/ColorLookStore.cpp
)
lumivo_apply_warnings(lumivo_base)
target_compile_options(lumivo_base PUBLIC /utf-8)
target_compile_features(lumivo_base PUBLIC cxx_std_20)
target_compile_definitions(lumivo_base PUBLIC
  UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
target_include_directories(lumivo_base PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_link_libraries(lumivo_base PUBLIC bcrypt wintrust crypt32 version)

add_executable(lumivo_logger_tests tests/unit/LoggerTests.cpp)
target_compile_features(lumivo_logger_tests PRIVATE cxx_std_20)
target_link_libraries(lumivo_logger_tests PRIVATE lumivo_base)

# EDID peak luminance parsing. DXGI reports MaxLuminance as a full-scale fill while
# HDR is on, so the panel's own CTA-861 declaration is the only truthful source.
# Pure byte parsing: no Windows API, so the samples are real exported EDIDs.
add_executable(lumivo_edid_peak_tests tests/unit/EdidPeakTests.cpp)
target_compile_features(lumivo_edid_peak_tests PRIVATE cxx_std_20)
target_include_directories(lumivo_edid_peak_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_compile_options(lumivo_edid_peak_tests PRIVATE /utf-8)

# Custom: CM v2.9 / v4.0 trim decoding and CB1's Adaptive HDR Mapping table. Both
# are pure arithmetic on values the pipeline already carries, so they can be checked
# offline without a GPU or a Dolby Vision parser.
add_executable(lumivo_dovi_cm4_trim_tests tests/unit/DoviCm4TrimTests.cpp)
target_compile_features(lumivo_dovi_cm4_trim_tests PRIVATE cxx_std_20)
target_include_directories(lumivo_dovi_cm4_trim_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_compile_options(lumivo_dovi_cm4_trim_tests PRIVATE /utf-8)

# Dolby Vision Profile 7 enhancement-layer upsampling (ETSI GS CCM 001 Annex B).
# Pure integer arithmetic, no GPU or FFmpeg needed. The expected values in the test
# are worked out by hand from the spec (weight sums, edge replication, step-wise
# clipping) rather than copied from the implementation.
#
# The test also reads shaders/YuvToLinearRgb.hlsl itself and compares the coefficients
# written there against the spec text - a .dxil cannot run on the GPU offline, so what
# can be verified is that "the .hlsl coefficients equal the spec". The path comes from
# the build system (LUMIVO_YUV_SHADER) instead of the test guessing a relative path.
set(LUMIVO_YUV_SHADER_SOURCE "${CMAKE_CURRENT_SOURCE_DIR}/shaders/YuvToLinearRgb.hlsl")
add_executable(lumivo_dovi_el_upsample_tests tests/unit/DoviElUpsampleTests.cpp)
target_compile_features(lumivo_dovi_el_upsample_tests PRIVATE cxx_std_20)
target_include_directories(lumivo_dovi_el_upsample_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_compile_options(lumivo_dovi_el_upsample_tests PRIVATE /utf-8)
target_compile_definitions(lumivo_dovi_el_upsample_tests PRIVATE
  "LUMIVO_YUV_SHADER=\"${LUMIVO_YUV_SHADER_SOURCE}\"")
# Recompile the test when the shader changes, otherwise it reads stale logic.
set_property(SOURCE tests/unit/DoviElUpsampleTests.cpp APPEND PROPERTY
  OBJECT_DEPENDS "${LUMIVO_YUV_SHADER_SOURCE}")

# Content peak detection (mpv's hdr-compute-peak). Header-only arithmetic: the
# detector is fed luminance samples and returns a percentile, so the whole thing is
# checkable offline without a GPU. Assertions are written against the libplacebo
# semantics the implementation mirrors (percentile, smoothing period, black cutoff,
# scene-change window), not against the implementation itself.
add_executable(lumivo_content_peak_tests tests/unit/ContentPeakDetectTests.cpp)
target_compile_features(lumivo_content_peak_tests PRIVATE cxx_std_20)
target_include_directories(lumivo_content_peak_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_compile_options(lumivo_content_peak_tests PRIVATE /utf-8)

add_executable(lumivo_dovi_enhanced_curve_tests tests/unit/DoviEnhancedCurveTests.cpp)
target_compile_features(lumivo_dovi_enhanced_curve_tests PRIVATE cxx_std_20)
target_include_directories(lumivo_dovi_enhanced_curve_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_compile_options(lumivo_dovi_enhanced_curve_tests PRIVATE /utf-8)

add_executable(lumivo_instance_recovery_tests tests/unit/InstanceRecoveryTests.cpp)
target_compile_features(lumivo_instance_recovery_tests PRIVATE cxx_std_20)
target_link_libraries(lumivo_instance_recovery_tests PRIVATE lumivo_base user32)
lumivo_apply_warnings(lumivo_logger_tests)

add_executable(lumivo_private_frame_trace_tests tests/unit/PrivateFrameTraceTests.cpp)
target_compile_features(lumivo_private_frame_trace_tests PRIVATE cxx_std_20)
target_link_libraries(lumivo_private_frame_trace_tests PRIVATE lumivo_base)

# Performance diagnostics analysis (docs/PERF_DIAGNOSTICS.md): standard C++ only, shipped as
# lumivo_frame_analyzer.exe next to the player, which runs it as a child process.
add_library(lumivo_frame_analysis STATIC
  src/diagnostics/FrameAnalysis.cpp
  src/diagnostics/FrameReport.cpp
  src/diagnostics/FrameAnalysisInternal.h
  src/diagnostics/MiniJson.h
  include/lumivo/diagnostics/FrameAnalysis.h)
target_compile_features(lumivo_frame_analysis PUBLIC cxx_std_20)
target_compile_options(lumivo_frame_analysis PRIVATE /utf-8)
target_compile_definitions(lumivo_frame_analysis PRIVATE UNICODE _UNICODE NOMINMAX)
target_include_directories(lumivo_frame_analysis PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include)
add_executable(lumivo_frame_analyzer apps/frame-analyzer/main.cpp)
target_compile_options(lumivo_frame_analyzer PRIVATE /utf-8)
target_compile_definitions(lumivo_frame_analyzer PRIVATE UNICODE _UNICODE NOMINMAX WIN32_LEAN_AND_MEAN)
target_link_libraries(lumivo_frame_analyzer PRIVATE lumivo_frame_analysis)
add_executable(lumivo_frame_analysis_tests tests/unit/FrameAnalysisTests.cpp)
target_compile_options(lumivo_frame_analysis_tests PRIVATE /utf-8)
target_compile_definitions(lumivo_frame_analysis_tests PRIVATE UNICODE _UNICODE NOMINMAX)
target_link_libraries(lumivo_frame_analysis_tests PRIVATE lumivo_frame_analysis)

# On-screen text reading for live translation (OCR passes, cleanup, line timing),
# with a scripted OCR engine: no GPU, no Windows OCR language needed.
add_executable(lumivo_screen_text_tests tests/unit/ScreenTextTests.cpp src/engine/ScreenText.cpp)
target_compile_features(lumivo_screen_text_tests PRIVATE cxx_std_20)
target_link_libraries(lumivo_screen_text_tests PRIVATE lumivo_base)

# When each on-screen line's translation is shown (src/ui/CaptionPresenter.h, no Qt).
add_executable(lumivo_caption_presenter_tests tests/unit/CaptionPresenterTests.cpp)
target_compile_features(lumivo_caption_presenter_tests PRIVATE cxx_std_20)

add_executable(lumivo_export_timeline_tests tests/unit/ExportTimelineTests.cpp)
target_compile_features(lumivo_export_timeline_tests PRIVATE cxx_std_20)
target_link_libraries(lumivo_export_timeline_tests PRIVATE lumivo_base)
lumivo_apply_warnings(lumivo_export_timeline_tests)

add_executable(lumivo_dlssg_lite_policy_tests tests/unit/DlssgLitePolicyTests.cpp)
target_compile_features(lumivo_dlssg_lite_policy_tests PRIVATE cxx_std_20)
target_include_directories(lumivo_dlssg_lite_policy_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
lumivo_apply_warnings(lumivo_dlssg_lite_policy_tests)

add_library(lumivo_gfx STATIC
  src/gfx/GpuSchedulingPriority.cpp
  src/gfx/NvidiaVrrProfile.cpp
  src/gfx/D3D12DeviceContext.cpp
  src/gfx/CommandSlotRing.cpp
  src/gfx/PresentSink.cpp
  src/gfx/EdidSource.cpp
  src/gfx/GpuKeepWarm.cpp
  src/gfx/XessPresenter.cpp
  src/gfx/XessMfgUnlock.cpp
  src/gfx/XessPacing.cpp
  src/gfx/FsrFgPresenter.cpp
  src/gfx/AmfFrcBackend.cpp
  src/gfx/RifeDmlBackend.cpp
  src/gfx/AmfVideoSrBackend.cpp
  src/gfx/FsrSrBackend.cpp
  src/gfx/XessSrBackend.cpp
  src/gfx/Fsr4SrBackend.cpp
)
lumivo_apply_warnings(lumivo_gfx)
target_compile_features(lumivo_gfx PUBLIC cxx_std_20)
target_link_libraries(lumivo_gfx PUBLIC lumivo_base d3d12 dxgi dxguid)

# Isolated driver-profile policy/ABI tests: no NGX, media source or graphics device.
add_executable(lumivo_vrr_profile_tests tests/unit/NvidiaVrrProfileTests.cpp src/gfx/NvidiaVrrProfile.cpp)
target_compile_features(lumivo_vrr_profile_tests PRIVATE cxx_std_20)
target_include_directories(lumivo_vrr_profile_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_compile_definitions(lumivo_vrr_profile_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
lumivo_apply_warnings(lumivo_vrr_profile_tests)
if(EXISTS "${LUMIVO_XESS_ROOT}/inc/xess_fg/xefg_swapchain_d3d12.h")
  target_include_directories(lumivo_gfx PRIVATE "${LUMIVO_XESS_ROOT}/inc")
  target_compile_definitions(lumivo_gfx PRIVATE LUMIVO_HAS_XESS=1)
endif()
if(EXISTS "${LUMIVO_XESS_ROOT}/inc/xess/xess_d3d12.h")
  target_include_directories(lumivo_gfx PRIVATE "${LUMIVO_XESS_ROOT}/inc")
  target_compile_definitions(lumivo_gfx PRIVATE LUMIVO_HAS_XESS_SR=1)
endif()
# AMD AMF SDK headers (MIT) for AMD FRC; the runtime comes with the AMD driver.
set(LUMIVO_AMF_SDK_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/third_party_local/amd/AMF-SDK-1.5.3" CACHE PATH "AMD AMF SDK (include/core, include/components)")
if(EXISTS "${LUMIVO_AMF_SDK_ROOT}/include/components/FRC.h")
  target_include_directories(lumivo_gfx PRIVATE "${LUMIVO_AMF_SDK_ROOT}/include")
  target_compile_definitions(lumivo_gfx PRIVATE LUMIVO_HAS_AMF=1)
  if(EXISTS "${LUMIVO_AMF_SDK_ROOT}/include/components/HQScaler.h")
    target_compile_definitions(lumivo_gfx PRIVATE LUMIVO_HAS_AMF_HQ_SCALER=1)
  endif()
  target_link_libraries(lumivo_gfx PRIVATE ole32)
else()
  message(STATUS "AMF SDK headers not found at ${LUMIVO_AMF_SDK_ROOT}; AMD FRC is unavailable in this build")
endif()
# RIFE frame generation: ONNX Runtime (MIT) and DirectML headers only; the
# runtime DLLs and models are loaded from runtime/rife at run time.
set(LUMIVO_ORT_DML_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/deps/ort-dml" CACHE PATH "ONNX Runtime DirectML NuGet (ort/build/native/include) and DirectML NuGet (dml/include)")
if(EXISTS "${LUMIVO_ORT_DML_ROOT}/ort/build/native/include/dml_provider_factory.h" AND EXISTS "${LUMIVO_ORT_DML_ROOT}/dml/include/DirectML.h")
  target_include_directories(lumivo_gfx PRIVATE "${LUMIVO_ORT_DML_ROOT}/ort/build/native/include" "${LUMIVO_ORT_DML_ROOT}/dml/include")
  target_compile_definitions(lumivo_gfx PRIVATE LUMIVO_HAS_RIFE_DML=1)
else()
  message(STATUS "ONNX Runtime DirectML headers not found at ${LUMIVO_ORT_DML_ROOT}; RIFE is unavailable in this build")
endif()
if(EXISTS "${LUMIVO_FIDELITYFX2_ROOT}/framegeneration/include/dx12/ffx_api_framegeneration_dx12.h")
  set(LUMIVO_FIDELITYFX2_INCLUDE_DIRS
    "${LUMIVO_FIDELITYFX2_ROOT}/api/include"
    "${LUMIVO_FIDELITYFX2_ROOT}/framegeneration/include"
    "${LUMIVO_FIDELITYFX2_ROOT}/upscalers/include")
  target_include_directories(lumivo_gfx PRIVATE ${LUMIVO_FIDELITYFX2_INCLUDE_DIRS})
  target_compile_definitions(lumivo_gfx PRIVATE LUMIVO_HAS_FSR=1)
endif()
if(LUMIVO_ENABLE_D3D12_DEBUG)
  target_compile_definitions(lumivo_gfx PUBLIC LUMIVO_D3D12_DEBUG=1)
endif()

# ---------------------------------------------------------------------------
# lumivo_ngx: NGX core host + local experimental DLSSNR adapter.
# Compiled only with the explicit experimental switch; missing SDK paths are
# a configure-time failure, never a runtime surprise (Playbook 5.1/8.1).
# ---------------------------------------------------------------------------
if(LUMIVO_ENABLE_EXPERIMENTAL_DLSSNR)
  if(NOT LUMIVO_DLSS_SDK_ROOT OR NOT EXISTS "${LUMIVO_DLSS_SDK_ROOT}/include/nvsdk_ngx.h")
    message(FATAL_ERROR "LUMIVO_ENABLE_EXPERIMENTAL_DLSSNR requires LUMIVO_DLSS_SDK_ROOT pointing at a local NVIDIA DLSS SDK (include/nvsdk_ngx.h missing)")
  endif()
add_library(lumivo_ngx STATIC
  src/ngx/NgxCoreHost.cpp
  src/ngx/NgxCoreCache.cpp
  src/ngx/DlssNrRuntimeAdapter.cpp
  src/ngx/NrModelWeights.cpp
  src/ngx/NvapiLifetime.cpp
  src/ngx/DlssSrBackend.cpp
    src/ngx/VideoSrBackend.cpp
    src/ngx/TrueHdrBackend.cpp
  src/ngx/AnrProvider.cpp
  src/ngx/DlssFgBackend.cpp
  src/ngx/FgCompatibilitySession.cpp
  src/ngx/compat/hde/hde64.c
  src/ngx/AdaMfgUnlock.cpp
  src/ngx/AmpereMfgUnlock.cpp
  src/ngx/MfgUnlockUtil.cpp
  src/ngx/NvapiArchSpoof.cpp
  src/ngx/DlssgTransfusion.cpp
)
  set_source_files_properties(src/ngx/compat/hde/hde64.c PROPERTIES LANGUAGE CXX)
  lumivo_apply_warnings(lumivo_ngx)
  target_compile_features(lumivo_ngx PUBLIC cxx_std_20)
  target_link_libraries(lumivo_ngx PUBLIC lumivo_base lumivo_gfx d3d11)
  target_include_directories(lumivo_ngx PUBLIC
    "${LUMIVO_DLSS_SDK_ROOT}/include")
  # NVIDIA ships the static core shim as MT-Release; the _dbg variants match
  # the MDd debug runtime. Pick per configuration to avoid LNK2038.
  target_link_libraries(lumivo_ngx PRIVATE
    "$<IF:$<CONFIG:Debug>,${LUMIVO_DLSS_SDK_ROOT}/lib/Windows_x86_64/x64/nvsdk_ngx_s_dbg.lib,${LUMIVO_DLSS_SDK_ROOT}/lib/Windows_x86_64/x64/nvsdk_ngx_s.lib>")
  target_compile_definitions(lumivo_ngx PUBLIC
    LUMIVO_EXPERIMENTAL_LOCAL_DLSSNR=1 LUMIVO_HAS_NGX_CORE_CACHE=1 LUMIVO_HAS_PAUSED_NR_RESIDUAL_REUSE=1)

  # Diagnostic: exercises the Ada multi-frame unlock against the local DLSS-G
  # runtime image without involving NGX (works on any NVIDIA adapter).
  add_executable(lumivo_dlssg_unlock_probe tools/dlssg_unlock_probe/main.cpp)
  target_compile_features(lumivo_dlssg_unlock_probe PRIVATE cxx_std_20)
  target_compile_options(lumivo_dlssg_unlock_probe PRIVATE /utf-8 /WX-)
  target_compile_definitions(lumivo_dlssg_unlock_probe PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_link_libraries(lumivo_dlssg_unlock_probe PRIVATE lumivo_ngx)

  # Diagnostic: exercises the RTX 30 (sm_86) Ampere unlock against the local
  # DLSS-G runtime image without involving NGX (works on any NVIDIA adapter).
  add_executable(lumivo_dlssg_ampere_probe tools/dlssg_ampere_probe/main.cpp)
  target_compile_features(lumivo_dlssg_ampere_probe PRIVATE cxx_std_20)
  target_compile_options(lumivo_dlssg_ampere_probe PRIVATE /utf-8 /WX-)
  target_compile_definitions(lumivo_dlssg_ampere_probe PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_link_libraries(lumivo_dlssg_ampere_probe PRIVATE lumivo_ngx)
endif()

add_executable(lumivo_runtime_probe
  tools/runtime_probe/main.cpp
)

# Dolby/DTS endpoint passthrough capability probe (diagnostic, never shipped).
add_executable(lumivo_bitstream_probe tools/bitstream_audio_probe/main.cpp)
target_compile_features(lumivo_bitstream_probe PRIVATE cxx_std_20)
target_compile_options(lumivo_bitstream_probe PRIVATE /utf-8 /WX-)
target_compile_definitions(lumivo_bitstream_probe PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
target_link_libraries(lumivo_bitstream_probe PRIVATE ole32)

# Isolated descriptor/Present diagnosis probe (user directive 2026-09-04 s3).
# No NGX/FFmpeg/NVOF/WASAPI. Uses PresentBlit shaders for cases F/G.
add_executable(lumivo_descriptor_present_probe
  tools/descriptor_present_probe/main.cpp
)
lumivo_apply_warnings(lumivo_descriptor_present_probe)
target_compile_features(lumivo_descriptor_present_probe PRIVATE cxx_std_20)
target_compile_definitions(lumivo_descriptor_present_probe PRIVATE
  UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX
  LUMIVO_SHADER_DIR="${CMAKE_BINARY_DIR}/shaders")
target_link_libraries(lumivo_descriptor_present_probe PRIVATE d3d12 dxgi)
add_dependencies(lumivo_descriptor_present_probe lumivo_shader_present_blit)

# Presentation scaler check (2026-11-18): drives PresentBlit offscreen and
# compares the fine path with a CPU model, the old bilinear blit and a
# Lanczos-3 reference, and times each blit. D3D12 only.
add_executable(lumivo_present_scaling_tests tests/integration/PresentScalingGpuTests.cpp)
lumivo_apply_warnings(lumivo_present_scaling_tests)
target_compile_features(lumivo_present_scaling_tests PRIVATE cxx_std_20)
target_compile_options(lumivo_present_scaling_tests PRIVATE /utf-8)
target_compile_definitions(lumivo_present_scaling_tests PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
target_link_libraries(lumivo_present_scaling_tests PRIVATE d3d12 dxgi)
add_dependencies(lumivo_present_scaling_tests lumivo_shader_present_blit lumivo_shader_adaptive_blit)
lumivo_apply_warnings(lumivo_runtime_probe)
target_compile_features(lumivo_runtime_probe PRIVATE cxx_std_20)
target_compile_definitions(lumivo_runtime_probe PRIVATE
  UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
target_link_libraries(lumivo_runtime_probe PRIVATE lumivo_gfx)

lumivo_add_compute_shader(lumivo_shader_parity_encode ParityEncode)
lumivo_add_compute_shader(lumivo_shader_parity_decode ParityDecode)
lumivo_add_compute_shader(lumivo_shader_rdna3_nr_decode Rdna3NrDecode)
lumivo_add_compute_shader(lumivo_shader_hdr_video_sr HdrVideoSrRestore)
lumivo_add_compute_shader(lumivo_shader_sr_resolve SrResolve)
lumivo_add_compute_shader_variant(lumivo_shader_sr_resolve_2x SrResolve SrResolve2x LUMIVO_RESOLVE_2X)
lumivo_add_compute_shader(lumivo_shader_hdr_amd_nr_encode HdrAmdNrEncode)
lumivo_add_compute_shader(lumivo_shader_hdr_amd_nr_restore HdrAmdNrRestore)
if(LUMIVO_ENABLE_EXPERIMENTAL_DLSSNR)
  lumivo_add_compute_shader(lumivo_shader_test_pattern GenerateTestPattern)
  add_executable(lumivo_nr_ampere_tests tests/integration/NrAmpereTests.cpp)
  target_compile_features(lumivo_nr_ampere_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_nr_ampere_tests PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_link_libraries(lumivo_nr_ampere_tests PRIVATE lumivo_gfx lumivo_ngx)
  add_executable(lumivo_nvapi_lifetime_tests tests/integration/NvapiLifetimeTests.cpp)
  target_compile_features(lumivo_nvapi_lifetime_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_nvapi_lifetime_tests PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_link_libraries(lumivo_nvapi_lifetime_tests PRIVATE lumivo_ngx)
  add_executable(lumivo_nr_harness
    tools/nr_harness/main.cpp
    tools/nr_harness/frame_loop.cpp
    tools/nr_harness/harness_util.cpp
    tools/nr_harness/parity_compare.cpp
    tools/nr_harness/sr_test.cpp
  )
  lumivo_apply_warnings(lumivo_nr_harness)
  target_compile_features(lumivo_nr_harness PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_nr_harness PRIVATE
    UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX
    LUMIVO_SHADER_DIR="${CMAKE_BINARY_DIR}/shaders")
  target_link_libraries(lumivo_nr_harness PRIVATE lumivo_gfx lumivo_ngx lumivo_parity)
  add_dependencies(lumivo_nr_harness lumivo_shader_test_pattern
    lumivo_shader_parity_encode lumivo_shader_parity_decode)

  # NR stacking probe: several Feature-18 handles on one snippet session.
  add_executable(lumivo_nr_probe
    tools/nr_probe/main.cpp
    tools/nr_harness/harness_util.cpp
  )
  lumivo_apply_warnings(lumivo_nr_probe)
  target_compile_features(lumivo_nr_probe PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_nr_probe PRIVATE
    UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX
    LUMIVO_SHADER_DIR="${CMAKE_BINARY_DIR}/shaders")
  target_link_libraries(lumivo_nr_probe PRIVATE lumivo_gfx lumivo_ngx)

  # Phase 6: DLSSG truth harness + WASAPI audio probe.
  add_executable(lumivo_fg_harness
    tools/fg_harness/main.cpp
    tools/fg_harness/fg_test.cpp
    tools/fg_harness/audio_test.cpp
    tools/nr_harness/harness_util.cpp
  )
  lumivo_apply_warnings(lumivo_fg_harness)
  target_compile_features(lumivo_fg_harness PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_fg_harness PRIVATE
    UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_link_libraries(lumivo_fg_harness PRIVATE lumivo_gfx lumivo_ngx ole32 mmdevapi avrt)
endif()

# YUV→RGB shader is shared between the media pipeline and the harness.
lumivo_add_compute_shader(lumivo_shader_yuv_to_rgb YuvToLinearRgb)
lumivo_add_compute_shader_variant(lumivo_shader_p210_input YuvToLinearRgb P210ToLinearRgb LUMIVO_P210)
lumivo_add_compute_shader(lumivo_shader_rgb_to_linear RgbToLinear)
lumivo_add_compute_shader(lumivo_shader_color_grade ColorGradePass)
# Texture / clarity / dehaze: block statistics, blur, apply (ColorDetailPass).
lumivo_add_compute_shader(lumivo_shader_color_detail_reduce ColorDetailReduce)
lumivo_add_compute_shader(lumivo_shader_color_detail_blur ColorDetailBlur)
lumivo_add_compute_shader(lumivo_shader_color_detail_apply ColorDetailApply)
lumivo_add_compute_shader(lumivo_shader_yuy2_to_linear Yuy2ToLinear)
lumivo_add_compute_shader(lumivo_shader_packed_capture PackedCaptureToLinear)
lumivo_add_compute_shader_variant(lumivo_shader_y210_input PackedCaptureToLinear Y210ToLinearRgb LUMIVO_Y210)
add_dependencies(lumivo_shader_rgb_to_linear lumivo_shader_yuy2_to_linear)
# ScaleBlit: working frame -> swapchain backbuffer (Phase 6 present path).
lumivo_add_compute_shader(lumivo_shader_scale_blit ScaleBlit)
# Smart SR: descale (inverse of a source's own bilinear upscale) and render detection probes.
lumivo_add_compute_shader(lumivo_shader_smart_sr_reduce SmartSrReduce)
lumivo_add_compute_shader(lumivo_shader_smart_sr_probe_reduce SmartSrProbeReduce)
lumivo_add_compute_shader(lumivo_shader_smart_sr_probe_residual SmartSrProbeResidual)
lumivo_add_nis_shaders(lumivo_shader_nis)
enable_testing()
add_test(NAME lumivo_dlssg_lite_policy_tests COMMAND lumivo_dlssg_lite_policy_tests)

add_subdirectory(tests/hdmi-bitstream)
add_subdirectory(tests/screenshot-alpha)
lumivo_add_compute_shader(lumivo_shader_effect_exclusion EffectExclusion)
# Live HUD Lock (ported from PushFPS, GPL-3.0-or-later): per-pixel HUD mask and compose.
lumivo_add_compute_shader(lumivo_shader_subtitle_hold PushOverlay)
lumivo_add_compute_shader(lumivo_shader_subtitle_hold_fill PushOverlayFill)
lumivo_add_compute_shader(lumivo_shader_subtitle_hold_compose PushOverlayCompose)
lumivo_add_compute_shader(lumivo_shader_hud_lock_update HudLockUpdate)
lumivo_add_compute_shader(lumivo_shader_hud_lock_mask HudLockMask)
lumivo_add_compute_shader(lumivo_shader_hud_lock_inpaint HudLockInpaint)
lumivo_add_compute_shader(lumivo_shader_hud_lock_dynamic HudLockDynamic)
lumivo_add_compute_shader(lumivo_shader_hud_lock_fill HudLockFill)
lumivo_add_compute_shader(lumivo_shader_hud_lock_compose HudLockCompose)
lumivo_add_compute_shader(lumivo_shader_hud_protect_motion HudProtectMotion)
lumivo_add_compute_shader(lumivo_shader_hud_protect_detect HudProtectDetect)
lumivo_add_compute_shader(lumivo_shader_hud_protect_repair HudProtectRepair)
lumivo_add_compute_shader(lumivo_shader_hud_protect_flow HudProtectFlow)
lumivo_add_compute_shader(lumivo_shader_hud_protect_compose HudProtectCompose)
lumivo_add_compute_shader(lumivo_shader_border_guard_history BorderGuardHistory)
lumivo_add_compute_shader(lumivo_shader_border_guard_fast_luma BorderGuardFastLuma)
lumivo_add_compute_shader(lumivo_shader_border_guard_fast_flow BorderGuardFastFlow)
lumivo_add_compute_shader(lumivo_shader_border_guard_edge_vel BorderGuardEdgeVel)
lumivo_add_compute_shader(lumivo_shader_border_guard_splat BorderGuardSplat)
lumivo_add_compute_shader(lumivo_shader_border_guard_resolve BorderGuardResolve)
lumivo_add_compute_shader(lumivo_shader_fg_anti_flicker_reduce_real FgAntiFlickerReduceReal)
lumivo_add_compute_shader(lumivo_shader_fg_anti_flicker_usm_reduce FgAntiFlickerUsmReduce)
lumivo_add_compute_shader(lumivo_shader_fg_anti_flicker_conserve FgAntiFlickerConserve)
# Nv12Upload: byte buffer -> luma/chroma planes (copy-free upload path).
lumivo_add_compute_shader(lumivo_shader_nv12_upload Nv12Upload)
# PresentBlit: fullscreen-triangle pixel blit onto flip-model back buffers.
lumivo_add_graphics_shader_pair(lumivo_shader_present_blit PresentBlit)
lumivo_add_graphics_shader_pair(lumivo_shader_fullscreen_frame_stats FullscreenFrameStats)
lumivo_add_graphics_shader_pair(lumivo_shader_overlay_composite OverlayComposite)
lumivo_add_compute_shader(lumivo_shader_present_motion PresentMotion)
lumivo_add_pixel_shader_variant(lumivo_shader_adaptive_blit PresentBlit PresentAdaptive_ps LUMIVO_ADAPTIVE_WIDTH)
lumivo_add_compute_shader_variant(lumivo_shader_adaptive_motion PresentMotion PresentAdaptiveMotion LUMIVO_ADAPTIVE_WIDTH)
lumivo_add_compute_shader(lumivo_shader_hdr_coverage HdrCurveCoverage)
lumivo_add_compute_shader(lumivo_shader_console_aim_luma ConsoleAimLuma)
# NvofDensify: SHORT2 S10.5 raw flow -> workingExtent float2 + confidence.
lumivo_add_compute_shader(lumivo_shader_nvof_densify NvofDensify)
lumivo_add_compute_shader(lumivo_shader_nr_downsample NrDownsample)
lumivo_add_compute_shader(lumivo_shader_nr_downsample_encode NrDownsampleEncode)
lumivo_add_compute_shader(lumivo_shader_nr_downsample_encode_2x NrDownsampleEncode2x)
lumivo_add_compute_shader_variant(lumivo_shader_nr_downsample_encode_3_to_2 NrDownsampleEncode NrDownsampleEncode3To2 LUMIVO_REDUCE_3_TO_2)
lumivo_add_compute_shader(lumivo_shader_nr_residual NrResidualComposite)
lumivo_add_compute_shader(lumivo_shader_nr_temporal NrTemporal)
lumivo_add_compute_shader(lumivo_shader_nr_temporal_reduce NrTemporalReduce)
# Stage-5 output stabiliser (anti-flicker, default off).
lumivo_add_compute_shader(lumivo_shader_nr_hold NrHold)
# NR inference reuse (realtime preview only, default off).
lumivo_add_compute_shader(lumivo_shader_nr_reuse_compose NrReuseCompose)
lumivo_add_compute_shader(lumivo_shader_nr_reuse_warp NrReuseWarp)
lumivo_add_compute_shader(lumivo_shader_flow_adapt FlowAdapt)
lumivo_add_compute_shader(lumivo_shader_flow_refine FlowRefine)
lumivo_add_compute_shader(lumivo_shader_flow_fill FlowFill)
lumivo_add_compute_shader(lumivo_shader_flow_claim FlowClaim)
# sub-pixel Lucas-Kanade refinement of the refined + filled flow.
lumivo_add_compute_shader(lumivo_shader_flow_subpixel FlowSubpixel)
lumivo_add_compute_shader(lumivo_shader_nr_motion_median NrMotionMedian)
# VfgShotChange: per-pair shot-change test for VFG (replaces the SDK's automatic one).
lumivo_add_compute_shader(lumivo_shader_vfg_shot_change VfgShotChange)
# VFG DirectML + HLSL backend ("performance edition"; AMD 0x1002 & NVIDIA 0x10DE).
lumivo_add_compute_shader(lumivo_shader_vfg_amd_preprocess VfgAmdPreprocess)
lumivo_add_compute_shader(lumivo_shader_vfg_amd_window_cross_attn VfgAmdWindowCrossAttn)
lumivo_add_compute_shader(lumivo_shader_vfg_amd_flow_mid_warp VfgAmdFlowMidWarp)
lumivo_add_compute_shader(lumivo_shader_vfg_amd_final_merge VfgAmdFinalMerge)
lumivo_add_compute_shader(lumivo_shader_vfg_amd_shot_change VfgAmdShotChange)
lumivo_add_compute_shader(lumivo_shader_vfg_amd_med_preprocess VfgAmdMedPreprocess)
lumivo_add_compute_shader(lumivo_shader_vfg_amd_med_mid_warp VfgAmdMedMidWarp)
lumivo_add_compute_shader(lumivo_shader_vfg_amd_med_final_warp VfgAmdMedFinalWarp)
lumivo_add_compute_shader(lumivo_shader_vfg_amd_med_window_attn VfgAmdMedWindowAttn)
lumivo_add_compute_shader(lumivo_shader_vfg_amd_med_exact_gelu VfgAmdMedExactGelu)
# RIFE (RifeDmlBackend): colour <-> planar model tensors.
lumivo_add_compute_shader(lumivo_shader_rife_pack RifePack)
lumivo_add_compute_shader(lumivo_shader_rife_unpack RifeUnpack)
lumivo_add_compute_shader(lumivo_shader_rife_shot_change RifeShotChange)
lumivo_add_compute_shader(lumivo_shader_rgb_nv12 RgbToNv12)
lumivo_add_compute_shader_variant(lumivo_shader_record_hud RgbToNv12 RecordHudNv12 LUMIVO_RECORD_HUD)
lumivo_add_compute_shader(lumivo_shader_virtual_camera_nv12 VirtualCameraNv12)

# ---------------------------------------------------------------------------
# lumivo_parity: RenoDX-equivalent codec reference (CPU golden + shaders later).
# The CPU reference has no D3D12 dependency, so it builds unconditionally.
# ---------------------------------------------------------------------------
add_library(lumivo_parity STATIC
  src/parity/RenoDxParityCodec.cpp
)
lumivo_apply_warnings(lumivo_parity)
target_compile_features(lumivo_parity PUBLIC cxx_std_20)
target_link_libraries(lumivo_parity PUBLIC lumivo_base)

add_executable(lumivo_parity_tests
  tests/unit/ParityCpuReference.cpp
)
lumivo_apply_warnings(lumivo_parity_tests)
target_compile_features(lumivo_parity_tests PRIVATE cxx_std_20)
target_compile_definitions(lumivo_parity_tests PRIVATE
  UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
target_link_libraries(lumivo_parity_tests PRIVATE lumivo_parity)

add_executable(lumivo_unified_tests
  tests/unit/UnifiedContractTests.cpp
)
lumivo_apply_warnings(lumivo_unified_tests)
target_compile_features(lumivo_unified_tests PRIVATE cxx_std_20)
target_compile_definitions(lumivo_unified_tests PRIVATE
  UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
target_include_directories(lumivo_unified_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_link_libraries(lumivo_unified_tests PRIVATE d3d12 lumivo_gfx lumivo_ngx)

# Guidance product library (Playbook R3/R4): providers produce the unified
# GuidanceFrame. First real member: ZeroGuidanceProvider (honest fallback).
# NvofGuidanceProvider moves in from player_probe during R3.2.
add_library(lumivo_guidance STATIC
  src/guidance/ZeroGuidanceProvider.cpp
)
lumivo_apply_warnings(lumivo_guidance)
target_compile_options(lumivo_guidance PRIVATE /WX-)
target_compile_features(lumivo_guidance PRIVATE cxx_std_20)
target_compile_definitions(lumivo_guidance PRIVATE
  UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
target_include_directories(lumivo_guidance PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_link_libraries(lumivo_guidance PUBLIC lumivo_pipeline lumivo_gfx lumivo_base d3d12 dxgi dxguid)

add_executable(lumivo_guidance_tests
  tests/integration/GuidanceProviderTests.cpp
)
lumivo_apply_warnings(lumivo_guidance_tests)
target_compile_options(lumivo_guidance_tests PRIVATE /WX-)
target_compile_features(lumivo_guidance_tests PRIVATE cxx_std_20)
target_compile_definitions(lumivo_guidance_tests PRIVATE
  UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
target_include_directories(lumivo_guidance_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_link_libraries(lumivo_guidance_tests PRIVATE lumivo_guidance)

# Pipeline product library (Playbook R2/R3): data contracts + reset coordinator.
# Grows in R3 as the real GPU graph migrates out of the probes.
add_library(lumivo_pipeline STATIC
  src/pipeline/ResetCoordinator.cpp
  src/pipeline/ColorGradeTables.cpp
  src/pipeline/ColorGradeInstance.cpp
  src/pipeline/ColorDetailPass.cpp
  src/pipeline/AntiAliasPass.cpp
  src/pipeline/SmaaLookupTables.cpp
  src/pipeline/NrInstance.cpp
  src/pipeline/AmdHipPreflight.cpp
  src/pipeline/LmxxfNrBackend.cpp
  src/pipeline/Rdna3NrBackend.cpp
  src/pipeline/VfgBackend.cpp
  src/pipeline/VfgAmdDmlBackend.cpp
  src/pipeline/VfgEma32OnnxBuilder.cpp
  src/pipeline/VfgMediumOnnxBuilder.cpp
  src/pipeline/VfgAmpereCompat.cpp
  src/pipeline/VfgFlowScalePatch.cpp
  src/pipeline/VfxSrBackend.cpp
)
lumivo_apply_warnings(lumivo_pipeline)
# FFmpeg/NVOF headers are third-party: /WX stays off for this target.
target_compile_options(lumivo_pipeline PRIVATE /WX-)
target_compile_features(lumivo_pipeline PRIVATE cxx_std_20)
target_compile_definitions(lumivo_pipeline PUBLIC
  UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX
  LUMIVO_SHADER_DIR="${CMAKE_BINARY_DIR}/shaders")
target_include_directories(lumivo_pipeline PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include)
set(LUMIVO_CUDA_DRIVER_INCLUDE_DIR "" CACHE PATH "External CUDA driver headers for native VFG (never vendored)")
if(EXISTS "${LUMIVO_CUDA_DRIVER_INCLUDE_DIR}/cuda.h")
  target_include_directories(lumivo_pipeline PRIVATE "${LUMIVO_CUDA_DRIVER_INCLUDE_DIR}")
  target_compile_definitions(lumivo_pipeline PRIVATE LUMIVO_HAVE_CUDA_DRIVER_HEADERS=1)
endif()
if(EXISTS "${LUMIVO_ORT_DML_ROOT}/ort/build/native/include/dml_provider_factory.h" AND EXISTS "${LUMIVO_ORT_DML_ROOT}/dml/include/DirectML.h")
  target_include_directories(lumivo_pipeline PRIVATE "${LUMIVO_ORT_DML_ROOT}/ort/build/native/include" "${LUMIVO_ORT_DML_ROOT}/dml/include")
  target_compile_definitions(lumivo_pipeline PRIVATE LUMIVO_HAS_VFG_AMD_DML=1)
else()
  message(STATUS "ONNX Runtime DirectML headers not found at ${LUMIVO_ORT_DML_ROOT}; AMD VFG DirectML is unavailable in this build")
endif()
target_link_libraries(lumivo_pipeline PUBLIC lumivo_base lumivo_gfx d3d12 dxgi dxguid d3dcompiler bcrypt)
add_dependencies(lumivo_pipeline lumivo_shader_rdna3_nr_decode)

# Optional independent RX7000 network worker. All third-party source and runtime
# assets remain external; only our host and reproducible preparation script live here.
set(LUMIVO_RDNA3_NETWORK_SOURCE_DIR "" CACHE PATH "Prepared external RedDuke network source (MIT)")
if(EXISTS "${LUMIVO_RDNA3_NETWORK_SOURCE_DIR}/runtime/core/network.cpp")
  add_executable(lumivo_amd_nr_worker src/pipeline/Rdna3NrWorker.cpp "${LUMIVO_RDNA3_NETWORK_SOURCE_DIR}/runtime/core/network.cpp")
  target_include_directories(lumivo_amd_nr_worker PRIVATE include "${LUMIVO_RDNA3_NETWORK_SOURCE_DIR}")
  target_compile_features(lumivo_amd_nr_worker PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_amd_nr_worker PRIVATE NOMINMAX UNICODE _UNICODE WIN32_LEAN_AND_MEAN)
  target_compile_options(lumivo_amd_nr_worker PRIVATE /utf-8 /WX-)
  target_link_libraries(lumivo_amd_nr_worker PRIVATE d3d12 dxgi dxguid version)
endif()
add_executable(lumivo_amd_nr_test_worker src/pipeline/Rdna3NrWorker.cpp)
add_executable(lumivo_rdna3_worker_diagnostics_tests tests/integration/Rdna3WorkerDiagnosticsTests.cpp)
target_include_directories(lumivo_rdna3_worker_diagnostics_tests PRIVATE include)
target_compile_features(lumivo_rdna3_worker_diagnostics_tests PRIVATE cxx_std_20)
target_compile_definitions(lumivo_rdna3_worker_diagnostics_tests PRIVATE NOMINMAX UNICODE _UNICODE WIN32_LEAN_AND_MEAN)
add_executable(lumivo_rdna3_hip_devices_tests tests/integration/Rdna3HipDevicesTests.cpp)
target_include_directories(lumivo_rdna3_hip_devices_tests PRIVATE include)
target_compile_features(lumivo_rdna3_hip_devices_tests PRIVATE cxx_std_20)
target_compile_definitions(lumivo_rdna3_hip_devices_tests PRIVATE NOMINMAX UNICODE _UNICODE WIN32_LEAN_AND_MEAN)
target_link_libraries(lumivo_rdna3_hip_devices_tests PRIVATE dxgi)
target_include_directories(lumivo_amd_nr_test_worker PRIVATE include)
target_compile_features(lumivo_amd_nr_test_worker PRIVATE cxx_std_20)
target_compile_definitions(lumivo_amd_nr_test_worker PRIVATE NOMINMAX UNICODE _UNICODE WIN32_LEAN_AND_MEAN LUMIVO_RDNA3_CONTRACT_WORKER=1)
target_compile_options(lumivo_amd_nr_test_worker PRIVATE /utf-8 /WX-)
target_link_libraries(lumivo_amd_nr_test_worker PRIVATE d3d12 dxgi dxguid)
add_executable(lumivo_rdna3_nr_contract_tests tests/integration/Rdna3NrContractTests.cpp)
target_include_directories(lumivo_rdna3_nr_contract_tests PRIVATE include)
target_compile_features(lumivo_rdna3_nr_contract_tests PRIVATE cxx_std_20)
target_compile_definitions(lumivo_rdna3_nr_contract_tests PRIVATE NOMINMAX UNICODE _UNICODE WIN32_LEAN_AND_MEAN)
target_link_libraries(lumivo_rdna3_nr_contract_tests PRIVATE lumivo_pipeline lumivo_parity)
add_dependencies(lumivo_rdna3_nr_contract_tests lumivo_shader_rdna3_nr_decode)
add_library(lumivo_lmxxf_fake_runtime SHARED tests/unit/LmxxfNrFakeRuntime.cpp)
target_compile_features(lumivo_lmxxf_fake_runtime PRIVATE cxx_std_20)
target_compile_definitions(lumivo_lmxxf_fake_runtime PRIVATE LMXXF_NR_RUNTIME_EXPORTS NOMINMAX WIN32_LEAN_AND_MEAN)
target_link_libraries(lumivo_lmxxf_fake_runtime PRIVATE d3d12 dxgi dxguid)
set_target_properties(lumivo_lmxxf_fake_runtime PROPERTIES OUTPUT_NAME LmxxfNrRuntime RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lmxxf-test-runtime")
add_library(lumivo_lmxxf_fake_original_runtime SHARED tests/unit/LmxxfNrFakeRuntime.cpp)
target_compile_features(lumivo_lmxxf_fake_original_runtime PRIVATE cxx_std_20)
target_compile_definitions(lumivo_lmxxf_fake_original_runtime PRIVATE LMXXF_NR_RUNTIME_EXPORTS NOMINMAX WIN32_LEAN_AND_MEAN LUMIVO_TEST_MODEL_MODE=1)
target_link_libraries(lumivo_lmxxf_fake_original_runtime PRIVATE d3d12 dxgi dxguid)
set_target_properties(lumivo_lmxxf_fake_original_runtime PROPERTIES OUTPUT_NAME LmxxfNrRuntime-Original RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lmxxf-test-runtime")
add_executable(lumivo_lmxxf_nr_tests tests/unit/LmxxfNrTests.cpp)
target_compile_features(lumivo_lmxxf_nr_tests PRIVATE cxx_std_20)
target_link_libraries(lumivo_lmxxf_nr_tests PRIVATE lumivo_pipeline)
add_dependencies(lumivo_lmxxf_nr_tests lumivo_lmxxf_fake_runtime lumivo_lmxxf_fake_original_runtime)
# Issue 88: the AMD HIP self-test child, its class ladder and its result lines.
add_executable(lumivo_amd_hip_preflight_tests tests/unit/AmdHipPreflightTests.cpp)
target_compile_features(lumivo_amd_hip_preflight_tests PRIVATE cxx_std_20)
target_link_libraries(lumivo_amd_hip_preflight_tests PRIVATE lumivo_pipeline)
add_executable(lumivo_lmxxf_runtime_metadata_tests tests/integration/LmxxfNrRuntimeMetadataTests.cpp)
target_compile_features(lumivo_lmxxf_runtime_metadata_tests PRIVATE cxx_std_20)
target_link_libraries(lumivo_lmxxf_runtime_metadata_tests PRIVATE lumivo_pipeline)
add_dependencies(lumivo_pipeline lumivo_shader_color_grade lumivo_shader_color_detail_reduce lumivo_shader_color_detail_blur lumivo_shader_color_detail_apply)
# Spatial anti-aliasing (#53): FXAA / SMAA / MLAA ported from SAOG0721/Magpie
# d687997 (sources and notices: THIRD_PARTY_NOTICES.md). Quality tiers of one
# source are separate .dxil variants.
lumivo_add_compute_shader(lumivo_shader_video_denoise VideoDenoise)
add_dependencies(lumivo_pipeline lumivo_shader_video_denoise)
lumivo_add_compute_shader(lumivo_shader_aa_luma AaLuma)
lumivo_add_compute_shader_variant(lumivo_shader_aa_fxaa3 AaFxaa AaFxaa3 FXAA_PRESET=3)
lumivo_add_compute_shader_variant(lumivo_shader_aa_fxaa4 AaFxaa AaFxaa4 FXAA_PRESET=4)
lumivo_add_compute_shader_variant(lumivo_shader_aa_fxaa5 AaFxaa AaFxaa5 FXAA_PRESET=5)
lumivo_add_compute_shader(lumivo_shader_aa_smaa_edges AaSmaaEdges)
lumivo_add_compute_shader_variant(lumivo_shader_aa_smaa_weights_low AaSmaaWeights AaSmaaWeightsLow SMAA_PRESET_LOW)
lumivo_add_compute_shader_variant(lumivo_shader_aa_smaa_weights_medium AaSmaaWeights AaSmaaWeightsMedium SMAA_PRESET_MEDIUM)
lumivo_add_compute_shader_variant(lumivo_shader_aa_smaa_weights_high AaSmaaWeights AaSmaaWeightsHigh SMAA_PRESET_HIGH)
lumivo_add_compute_shader_variant(lumivo_shader_aa_smaa_weights_ultra AaSmaaWeights AaSmaaWeightsUltra SMAA_PRESET_ULTRA)
lumivo_add_compute_shader(lumivo_shader_aa_smaa_blend AaSmaaBlend)
lumivo_add_compute_shader(lumivo_shader_aa_temporal AaTemporalResolve)
lumivo_add_compute_shader(lumivo_shader_aa_mlaa_edges AaMlaaEdges)
lumivo_add_compute_shader(lumivo_shader_aa_mlaa_counts AaMlaaCounts)
lumivo_add_compute_shader(lumivo_shader_aa_mlaa_blend AaMlaaBlend)
# DLAA in HDR: adds the input's out-of-BT.709 part back to the DLSS result.
lumivo_add_compute_shader(lumivo_shader_dlaa_hdr_restore DlaaHdrRestore)
lumivo_add_compute_shader(lumivo_shader_amd_pyr_luma AmdPyrLuma)
lumivo_add_compute_shader(lumivo_shader_amd_pyr_down AmdPyrDown)
lumivo_add_compute_shader(lumivo_shader_amd_phase_fft AmdPhaseFft)
lumivo_add_compute_shader(lumivo_shader_amd_phase_cross AmdPhaseCross)
lumivo_add_compute_shader(lumivo_shader_amd_phase_argmax AmdPhaseArgmax)
lumivo_add_compute_shader(lumivo_shader_amd_win_search AmdWinSearch)
lumivo_add_compute_shader(lumivo_shader_amd_flow_final AmdFlowFinal)
lumivo_add_compute_shader(lumivo_shader_amd_plane_fit AmdPlaneFit)
lumivo_add_compute_shader(lumivo_shader_amd_plane_expand AmdPlaneExpand)
lumivo_add_compute_shader(lumivo_shader_amd_object_win_search AmdObjectWinSearch)
lumivo_add_compute_shader(lumivo_shader_amd_object_flow_final AmdObjectFlowFinal)
lumivo_add_compute_shader(lumivo_shader_amd_object_plane_fit AmdObjectPlaneFit)
lumivo_add_compute_shader(lumivo_shader_amd_object_plane_expand AmdObjectPlaneExpand)
lumivo_add_compute_shader(lumivo_shader_amd_thin_grow AmdThinGrow)
lumivo_add_compute_shader(lumivo_shader_amd_motion_blur AmdMotionBlur)
lumivo_add_compute_shader(lumivo_shader_amd_xess_depth AmdXessDepth)
add_dependencies(lumivo_pipeline lumivo_shader_aa_luma lumivo_shader_aa_fxaa3 lumivo_shader_aa_fxaa4 lumivo_shader_aa_fxaa5
  lumivo_shader_aa_smaa_edges lumivo_shader_aa_smaa_weights_low lumivo_shader_aa_smaa_weights_medium
  lumivo_shader_aa_smaa_weights_high lumivo_shader_aa_smaa_weights_ultra lumivo_shader_aa_smaa_blend lumivo_shader_aa_temporal
  lumivo_shader_aa_mlaa_edges lumivo_shader_aa_mlaa_counts lumivo_shader_aa_mlaa_blend lumivo_shader_dlaa_hdr_restore)

# Header-only PCM gain checks do not need audio hardware, Qt or GPU runtimes.
add_executable(lumivo_audio_gain_tests tests/unit/AudioGainTests.cpp)
target_compile_features(lumivo_audio_gain_tests PRIVATE cxx_std_20)
target_include_directories(lumivo_audio_gain_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
lumivo_apply_warnings(lumivo_audio_gain_tests)

add_executable(lumivo_pipeline_tests
  tests/unit/PipelineContractTests.cpp
)
lumivo_apply_warnings(lumivo_pipeline_tests)
target_compile_features(lumivo_pipeline_tests PRIVATE cxx_std_20)
target_compile_definitions(lumivo_pipeline_tests PRIVATE
  UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
target_include_directories(lumivo_pipeline_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_link_libraries(lumivo_pipeline_tests PRIVATE lumivo_pipeline)
add_executable(lumivo_vfg_gpu_tests tests/integration/VfgGpuTests.cpp)
target_compile_features(lumivo_vfg_gpu_tests PRIVATE cxx_std_20)
target_link_libraries(lumivo_vfg_gpu_tests PRIVATE lumivo_pipeline)
add_executable(lumivo_vfg_amd_dml_tests tests/integration/VfgAmdDmlTests.cpp src/engine/PresetLibrary.cpp src/engine/EffectChain.cpp src/engine/PresetStore.cpp)
target_compile_features(lumivo_vfg_amd_dml_tests PRIVATE cxx_std_20)
target_link_libraries(lumivo_vfg_amd_dml_tests PRIVATE lumivo_pipeline)
target_link_options(lumivo_vfg_amd_dml_tests PRIVATE /STACK:33554432)
target_include_directories(lumivo_vfg_amd_dml_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_compile_definitions(lumivo_vfg_amd_dml_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
add_executable(lumivo_vfg_ampere_tests tests/unit/VfgAmpereTests.cpp)
target_compile_features(lumivo_vfg_ampere_tests PRIVATE cxx_std_20)
target_compile_options(lumivo_vfg_ampere_tests PRIVATE /utf-8)
target_link_libraries(lumivo_vfg_ampere_tests PRIVATE lumivo_pipeline)

add_executable(lumivo_scene_tests
  tests/unit/SceneCadenceTests.cpp
  src/core/SceneCadenceAnalyzer.cpp
)
lumivo_apply_warnings(lumivo_scene_tests)
target_compile_features(lumivo_scene_tests PRIVATE cxx_std_20)
target_compile_definitions(lumivo_scene_tests PRIVATE
  UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
target_include_directories(lumivo_scene_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)

# Standalone scene analyzer tool (phase5 gate expects lumivo_scene_analyzer.exe).
if(LUMIVO_FFMPEG_ROOT AND EXISTS "${LUMIVO_FFMPEG_ROOT}/include/libavformat/avformat.h")
  add_executable(lumivo_scene_analyzer
    tools/scene_analyzer/main.cpp
    src/core/SceneCadenceAnalyzer.cpp
  )
  lumivo_apply_warnings(lumivo_scene_analyzer)
  target_compile_options(lumivo_scene_analyzer PRIVATE /WX-)
  target_compile_features(lumivo_scene_analyzer PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_scene_analyzer PRIVATE
    UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_include_directories(lumivo_scene_analyzer PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_scene_analyzer PRIVATE lumivo_media lumivo_base)
endif()

# NVOF probe tool (phase5 gate expects lumivo_nvof_probe.exe).
set(LUMIVO_NVOF_SDK_ROOT "" CACHE PATH "NVIDIA Optical Flow SDK root")
if(LUMIVO_NVOF_SDK_ROOT AND EXISTS "${LUMIVO_NVOF_SDK_ROOT}/NvOFInterface/nvOpticalFlowCommon.h")
  # Reusable NVOF D3D12 session (Phase 6 motion guidance for DLSSG).
  add_library(lumivo_nvof STATIC src/ngx/NvOfSession.cpp)
  lumivo_apply_warnings(lumivo_nvof)
  target_compile_features(lumivo_nvof PUBLIC cxx_std_20)
  target_include_directories(lumivo_nvof PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/include
    "${LUMIVO_NVOF_SDK_ROOT}/NvOFInterface"
    "${LUMIVO_NVOF_SDK_ROOT}/Common/NvOFBase")
  target_link_libraries(lumivo_nvof PUBLIC lumivo_base lumivo_gfx)

  add_executable(lumivo_nvof_probe tools/nvof_probe/main.cpp)

  # s9-A3: table-driven null-argument fault injection for NvOfSession.
  add_executable(lumivo_nvof_fault_inject tools/nvof_fault_inject/main.cpp)
  lumivo_apply_warnings(lumivo_nvof_fault_inject)
  target_compile_options(lumivo_nvof_fault_inject PRIVATE /WX-)
  target_compile_features(lumivo_nvof_fault_inject PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_nvof_fault_inject PRIVATE
    UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_link_libraries(lumivo_nvof_fault_inject PRIVATE lumivo_gfx lumivo_nvof)
  lumivo_apply_warnings(lumivo_nvof_probe)
  target_compile_options(lumivo_nvof_probe PRIVATE /WX-)
  target_compile_features(lumivo_nvof_probe PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_nvof_probe PRIVATE
    UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_include_directories(lumivo_nvof_probe PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/include
    "${LUMIVO_NVOF_SDK_ROOT}/NvOFInterface"
    "${LUMIVO_NVOF_SDK_ROOT}/Common/NvOFBase")
  target_link_libraries(lumivo_nvof_probe PRIVATE lumivo_gfx lumivo_base)
else()
  # Allow AMD / cross-vendor builds without the NVIDIA Optical Flow SDK.
  add_library(lumivo_nvof STATIC src/ngx/NvOfSessionStub.cpp)
  lumivo_apply_warnings(lumivo_nvof)
  target_compile_features(lumivo_nvof PUBLIC cxx_std_20)
  target_include_directories(lumivo_nvof PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_nvof PUBLIC lumivo_base lumivo_gfx)
endif()

# Resolve FFmpeg before any consumer, including the shared enhancement graph.
if(LUMIVO_FFMPEG_ROOT AND EXISTS "${LUMIVO_FFMPEG_ROOT}/include/libavformat/avformat.h")
  list(APPEND CMAKE_MODULE_PATH "${LUMIVO_FFMPEG_ROOT}/share/ffmpeg")
  find_package(FFMPEG REQUIRED)
endif()

# EnhanceGraph (the real GPU chain) needs the NGX + NVOF backends; wire it
# into lumivo_pipeline only when both exist so bare contract builds still work.
if(TARGET lumivo_ngx AND TARGET lumivo_nvof AND LUMIVO_FFMPEG_ROOT)
  target_sources(lumivo_pipeline PRIVATE src/pipeline/EnhanceGraph.cpp src/pipeline/AmdFlowPyramid.cpp src/pipeline/NisScaler.cpp src/pipeline/HudLock.cpp src/pipeline/SubtitleHold.cpp src/pipeline/HudProtect.cpp src/pipeline/BorderGuard.cpp src/pipeline/FgAntiFlicker.cpp src/pipeline/NrTemporalPass.cpp src/pipeline/NrHoldPass.cpp src/pipeline/NrReusePass.cpp src/core/SceneCadenceAnalyzer.cpp)
  target_include_directories(lumivo_pipeline PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_link_libraries(lumivo_pipeline PRIVATE lumivo_ngx lumivo_nvof ${FFMPEG_LIBRARIES})
  add_dependencies(lumivo_pipeline
    lumivo_shader_yuv_to_rgb lumivo_shader_rgb_to_linear lumivo_shader_parity_encode
    lumivo_shader_parity_decode lumivo_shader_scale_blit lumivo_shader_nis lumivo_shader_smart_sr_reduce lumivo_shader_smart_sr_probe_reduce lumivo_shader_smart_sr_probe_residual
    lumivo_shader_hdr_amd_nr_encode lumivo_shader_hdr_amd_nr_restore
    lumivo_shader_nv12_upload lumivo_shader_nvof_densify lumivo_shader_packed_capture lumivo_shader_p210_input lumivo_shader_y210_input
    lumivo_shader_amd_pyr_luma lumivo_shader_amd_pyr_down lumivo_shader_amd_phase_fft lumivo_shader_amd_phase_cross
    lumivo_shader_amd_phase_argmax lumivo_shader_amd_win_search lumivo_shader_amd_flow_final lumivo_shader_amd_plane_fit lumivo_shader_amd_plane_expand
    lumivo_shader_amd_object_win_search lumivo_shader_amd_object_flow_final
    lumivo_shader_amd_object_plane_fit lumivo_shader_amd_object_plane_expand
    lumivo_shader_amd_thin_grow lumivo_shader_amd_motion_blur lumivo_shader_amd_xess_depth)
endif()

# ---------------------------------------------------------------------------
# lumivo_media: FFmpeg demux/decode (Phase 3). Links only the Playbook 3.4
# dependency set from the pinned vcpkg install.
# ---------------------------------------------------------------------------
if(LUMIVO_FFMPEG_ROOT AND EXISTS "${LUMIVO_FFMPEG_ROOT}/include/libavformat/avformat.h")
  add_library(lumivo_media STATIC
    src/media/FFmpegDemuxer.cpp
    src/media/DemuxSession.cpp
    src/media/FFmpegVideoDecoder.cpp
    src/media/FFmpegDeinterlacer.cpp
    src/media/FfmpegLog.cpp
  )
  lumivo_apply_warnings(lumivo_media)
  # FFmpeg headers are third-party; /WX stays off for this target
  # (Playbook 5.3: never let third-party headers block the build).
  target_compile_options(lumivo_media PRIVATE /WX-)
  target_compile_features(lumivo_media PUBLIC cxx_std_20)
  # d3d11: the HEVC hardware path decodes on a private D3D11VA device and shares
  # the surfaces with the D3D12 graph as NT handles.
  target_link_libraries(lumivo_media PUBLIC lumivo_base lumivo_gfx d3d11 bcrypt winhttp)
  if(LUMIVO_ENABLE_DEINTERLACE)
    if(NOT EXISTS "${LUMIVO_FFMPEG_ROOT}/include/libavfilter/avfilter.h")
      message(FATAL_ERROR "Deinterlacing requires the filter prefix; run scripts/ffmpeg/build-deinterlace-module.py and set LUMIVO_FFMPEG_ROOT to its prefix (or explicitly disable LUMIVO_ENABLE_DEINTERLACE).")
    endif()
    target_compile_definitions(lumivo_media PRIVATE LUMIVO_ENABLE_DEINTERLACE=1)
    # A reused build tree may retain FFMPEG_INCLUDE_DIRS from the pre-filter
    # prefix. Compile against the prefix whose filter headers we just checked.
    target_include_directories(lumivo_media BEFORE PRIVATE "${LUMIVO_FFMPEG_ROOT}/include")
  endif()
  target_include_directories(lumivo_media PUBLIC ${FFMPEG_INCLUDE_DIRS})
  target_link_directories(lumivo_media PUBLIC ${FFMPEG_LIBRARY_DIRS})
  target_link_libraries(lumivo_media PUBLIC ${FFMPEG_LIBRARIES})
  # libdovi (MIT): parses the RPU payload itself, including streams whose RPU sits
  # in the enhancement layer with no dovi_config record for FFmpeg to follow.
  option(LUMIVO_ENABLE_LIBDOVI "Parse Dolby Vision RPU carried in enhancement-layer streams" ON)
  set(LUMIVO_LIBDOVI_ROOT "" CACHE PATH "External libdovi prefix; binaries/SDK stay outside source Git")
  if(LUMIVO_ENABLE_LIBDOVI)
    find_path(LUMIVO_LIBDOVI_INCLUDE libdovi/rpu_parser.h HINTS "${LUMIVO_LIBDOVI_ROOT}/include")
    find_library(LUMIVO_LIBDOVI_LIBRARY NAMES dolby_vision.dll dovi libdovi HINTS "${LUMIVO_LIBDOVI_ROOT}/lib")
    find_file(LUMIVO_LIBDOVI_RUNTIME NAMES dolby_vision.dll dovi.dll libdovi.dll HINTS "${LUMIVO_LIBDOVI_ROOT}/bin")
    if(NOT LUMIVO_LIBDOVI_INCLUDE OR NOT LUMIVO_LIBDOVI_LIBRARY OR NOT LUMIVO_LIBDOVI_RUNTIME)
      message(FATAL_ERROR "libdovi enabled: provide LUMIVO_LIBDOVI_ROOT with matching include/lib/bin; see docs/PR_INTEGRATION_PLAN_2026-11-18.md. Explicitly disable LUMIVO_ENABLE_LIBDOVI only for a reduced developer build.")
    endif()
    add_library(lumivo_libdovi INTERFACE)
    target_include_directories(lumivo_libdovi INTERFACE "${LUMIVO_LIBDOVI_INCLUDE}")
    # Keep link.exe response files free of non-ANSI dependency paths.
    configure_file("${LUMIVO_LIBDOVI_LIBRARY}" "${CMAKE_CURRENT_BINARY_DIR}/lumivo-libdovi.lib" COPYONLY)
    target_link_libraries(lumivo_libdovi INTERFACE "${CMAKE_CURRENT_BINARY_DIR}/lumivo-libdovi.lib")
    target_compile_definitions(lumivo_libdovi INTERFACE LUMIVO_HAVE_LIBDOVI=1)
    target_link_libraries(lumivo_media PUBLIC lumivo_libdovi)
    message(STATUS "libdovi external runtime: ${LUMIVO_LIBDOVI_RUNTIME}")
  endif()

  add_executable(lumivo_media_probe
    tools/media_probe/main.cpp
    tools/nr_harness/harness_util.cpp
  )
  lumivo_apply_warnings(lumivo_media_probe)
  target_compile_options(lumivo_media_probe PRIVATE /WX-)
  target_compile_features(lumivo_media_probe PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_media_probe PRIVATE
    UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX
    LUMIVO_SHADER_DIR="${CMAKE_BINARY_DIR}/shaders")
  target_link_libraries(lumivo_media_probe PRIVATE lumivo_media lumivo_gfx lumivo_ngx lumivo_parity psapi)
  add_dependencies(lumivo_media_probe lumivo_shader_yuv_to_rgb)

  # lumivo_sinks: product output sinks (Playbook R3). First member is the
  # WASAPI audio sink extracted verbatim from player_probe; D3D12PresentSink
  # currently lives in lumivo_gfx and moves here when the migration completes.
  add_library(lumivo_sinks STATIC
    src/sink/WasapiAudioSink.cpp
    src/sink/CaptureAudioSession.cpp
    src/sink/CaptureAudioDsp.cpp
    src/sink/BitstreamAudio.cpp
    src/sink/BitstreamAudioSink.cpp
    src/sink/HdmiBitstreamOutput.cpp
    src/sink/Iec61937Burst.cpp
    src/sink/ImageExportSink.cpp
    src/sink/NvencD3D12Encoder.cpp
    src/sink/NvencLiveEncoder.cpp
    src/sink/MfVideoEncoder.cpp
    src/sink/RecordingAudioTap.cpp
    src/sink/VideoEncoderFactory.cpp
    src/engine/MicrophoneCapture.cpp
  )
  lumivo_apply_warnings(lumivo_sinks)
  target_compile_options(lumivo_sinks PRIVATE /WX-)
  target_compile_features(lumivo_sinks PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_sinks PRIVATE
    UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  set_source_files_properties(src/sink/HdmiBitstreamOutput.cpp PROPERTIES COMPILE_DEFINITIONS LUMIVO_HDMI_BITSTREAM_DIAGNOSTICS)
  target_include_directories(lumivo_sinks PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_include_directories(lumivo_sinks PRIVATE ${FFMPEG_INCLUDE_DIRS})
  set(LUMIVO_NVENC_HEADERS_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/third_party_local/nvidia/nv-codec-headers-13.0" CACHE PATH "NVENC 13.0 ABI headers (nv-codec-headers n13.0.19.1)")
  if(NOT EXISTS "${LUMIVO_NVENC_HEADERS_ROOT}/include/ffnvcodec/nvEncodeAPI.h")
    message(FATAL_ERROR "Stage nv-codec-headers n13.0.19.1 at LUMIVO_NVENC_HEADERS_ROOT; see THIRD_PARTY_NOTICES.md")
  endif()
  target_include_directories(lumivo_sinks PRIVATE "${LUMIVO_NVENC_HEADERS_ROOT}/include")
  target_compile_definitions(lumivo_sinks PRIVATE LUMIVO_SHADER_DIR="${CMAKE_BINARY_DIR}/shaders")
  add_dependencies(lumivo_sinks lumivo_shader_rgb_nv12 lumivo_shader_record_hud)
  # lumivo_media: AudioPipeline reads packets from the shared network demux session (#48).
  target_link_libraries(lumivo_sinks PUBLIC lumivo_base lumivo_gfx lumivo_media ole32 windowscodecs mmdevapi avrt mfplat mfuuid mf)
  add_subdirectory(third_party/soundtouch EXCLUDE_FROM_ALL)
  target_link_libraries(lumivo_sinks PRIVATE ${FFMPEG_LIBRARIES} lumivo_soundtouch)
  if(FFMPEG_INCLUDE_DIRS)
    target_include_directories(lumivo_sinks PRIVATE ${FFMPEG_INCLUDE_DIRS})
  endif()

  # lumivo_sources: product input sources (Playbook R3/R7). MediaFileSource
  # composes lumivo_media; no second decode implementation exists.
  add_dependencies(lumivo_pipeline lumivo_shader_subtitle_hold lumivo_shader_subtitle_hold_fill lumivo_shader_subtitle_hold_compose lumivo_shader_effect_exclusion lumivo_shader_hud_lock_update lumivo_shader_hud_lock_mask lumivo_shader_hud_lock_inpaint lumivo_shader_hud_lock_dynamic lumivo_shader_hud_lock_fill lumivo_shader_hud_lock_compose lumivo_shader_hud_protect_motion lumivo_shader_hud_protect_detect lumivo_shader_hud_protect_repair lumivo_shader_hud_protect_flow lumivo_shader_hud_protect_compose lumivo_shader_border_guard_history lumivo_shader_border_guard_fast_luma lumivo_shader_border_guard_fast_flow lumivo_shader_border_guard_edge_vel lumivo_shader_border_guard_splat lumivo_shader_border_guard_resolve lumivo_shader_fg_anti_flicker_reduce_real lumivo_shader_fg_anti_flicker_usm_reduce lumivo_shader_fg_anti_flicker_conserve lumivo_shader_sr_resolve lumivo_shader_sr_resolve_2x lumivo_shader_nr_downsample lumivo_shader_nr_downsample_encode lumivo_shader_nr_downsample_encode_2x lumivo_shader_nr_residual lumivo_shader_nr_temporal lumivo_shader_nr_temporal_reduce lumivo_shader_nr_hold lumivo_shader_nr_reuse_compose lumivo_shader_nr_reuse_warp lumivo_shader_flow_adapt lumivo_shader_flow_refine lumivo_shader_flow_fill lumivo_shader_flow_claim lumivo_shader_flow_subpixel lumivo_shader_nr_motion_median lumivo_shader_vfg_shot_change lumivo_shader_vfg_amd_preprocess lumivo_shader_vfg_amd_window_cross_attn lumivo_shader_vfg_amd_flow_mid_warp lumivo_shader_vfg_amd_final_merge lumivo_shader_vfg_amd_shot_change lumivo_shader_vfg_amd_med_preprocess lumivo_shader_vfg_amd_med_mid_warp lumivo_shader_vfg_amd_med_final_warp lumivo_shader_vfg_amd_med_window_attn lumivo_shader_vfg_amd_med_exact_gelu lumivo_shader_rife_pack lumivo_shader_rife_unpack lumivo_shader_rife_shot_change)
  add_dependencies(lumivo_pipeline lumivo_shader_nr_downsample_encode_3_to_2)
  add_library(lumivo_sources STATIC
    src/source/NativeCaptureSink.cpp
    src/source/MediaFileSource.cpp
    src/source/CaptureCardSource.cpp
    src/source/DeckLinkCapture.cpp
    src/source/DeckLinkDriver.cpp
    src/source/ElgatoHdrControl.cpp
    src/source/ScreenCaptureSource.cpp
    src/source/VirtualDesktop.cpp
    src/source/AverMediaAudioSwitch.cpp
    src/source/AverMediaVendorAudio.cpp
    src/source/AverMediaAudioCarrier.cpp
    src/source/CaptureCompressedDecoder.cpp
    src/source/WasapiAudioInput.cpp
    src/source/MagewellCapture.cpp
  )
  lumivo_apply_warnings(lumivo_sources)
  # Optional external DeckLink SDK. Generate the official COM ABI outside the
  # source tree; Desktop Video supplies the installed COM server at run time.
  set(LUMIVO_DECKLINK_SDK_DIR "" CACHE PATH "External DeckLink SDK Win IDL directory")
  if(LUMIVO_DECKLINK_SDK_DIR AND NOT EXISTS "${LUMIVO_DECKLINK_SDK_DIR}/DeckLinkAPI.idl")
    message(FATAL_ERROR "LUMIVO_DECKLINK_SDK_DIR must contain the external Win DeckLinkAPI.idl")
  endif()
  if(LUMIVO_DECKLINK_SDK_DIR AND EXISTS "${LUMIVO_DECKLINK_SDK_DIR}/DeckLinkAPI.idl")
    find_program(LUMIVO_MIDL_EXECUTABLE midl REQUIRED)
    set(LUMIVO_DECKLINK_GENERATED "${CMAKE_CURRENT_BINARY_DIR}/decklink-generated")
    file(MAKE_DIRECTORY "${LUMIVO_DECKLINK_GENERATED}")
    file(GLOB LUMIVO_DECKLINK_IDL_DEPENDS "${LUMIVO_DECKLINK_SDK_DIR}/*.idl")
    add_custom_command(OUTPUT "${LUMIVO_DECKLINK_GENERATED}/DeckLinkAPI_h.h"
      COMMAND "${LUMIVO_MIDL_EXECUTABLE}" /nologo /env x64 /I "${LUMIVO_DECKLINK_SDK_DIR}"
        /out "${LUMIVO_DECKLINK_GENERATED}" /h DeckLinkAPI_h.h
        /iid DeckLinkAPI_i.c /tlb DeckLinkAPI.tlb /client none /server none
        "${LUMIVO_DECKLINK_SDK_DIR}/DeckLinkAPI.idl"
      DEPENDS ${LUMIVO_DECKLINK_IDL_DEPENDS} VERBATIM)
    add_custom_target(lumivo_decklink_abi DEPENDS "${LUMIVO_DECKLINK_GENERATED}/DeckLinkAPI_h.h")
    add_dependencies(lumivo_sources lumivo_decklink_abi)
    set_source_files_properties(src/source/DeckLinkDriver.cpp PROPERTIES
      COMPILE_DEFINITIONS LUMIVO_HAS_DECKLINK=1 INCLUDE_DIRECTORIES "${LUMIVO_DECKLINK_GENERATED}")
    message(STATUS "DeckLink native capture ABI: ${LUMIVO_DECKLINK_SDK_DIR}")
  else()
    set_source_files_properties(src/source/DeckLinkDriver.cpp PROPERTIES COMPILE_DEFINITIONS LUMIVO_HAS_DECKLINK=0)
    message(STATUS "DeckLink native capture: no SDK configured (DirectShow remains available)")
  endif()
  # Magewell Pro Capture low-latency video: compiled against the vendor SDK headers when
  # LUMIVO_MAGEWELL_SDK_DIR points at them (kept outside the source tree); LibMWCapture.dll is
  # loaded at run time. Without the headers the feature reports itself unavailable.
  set(LUMIVO_MAGEWELL_SDK_DIR "" CACHE PATH "MWCapture SDK root containing Include/LibMWCapture")
  if(LUMIVO_MAGEWELL_SDK_DIR AND EXISTS "${LUMIVO_MAGEWELL_SDK_DIR}/Include/LibMWCapture/MWCapture.h")
    set_source_files_properties(src/source/MagewellCapture.cpp PROPERTIES
      COMPILE_DEFINITIONS LUMIVO_HAS_MAGEWELL=1
      INCLUDE_DIRECTORIES "${LUMIVO_MAGEWELL_SDK_DIR}/Include;${LUMIVO_MAGEWELL_SDK_DIR}/Include/LibMWCapture")
    message(STATUS "Magewell SDK headers: ${LUMIVO_MAGEWELL_SDK_DIR}")
  endif()
  target_compile_options(lumivo_sources PRIVATE /WX-)
  target_compile_features(lumivo_sources PRIVATE cxx_std_20)
  target_link_libraries(lumivo_sources PUBLIC lumivo_sinks)
  target_compile_definitions(lumivo_sources PRIVATE
    UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_include_directories(lumivo_sources PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_sources PUBLIC lumivo_pipeline lumivo_media lumivo_base)
  target_link_libraries(lumivo_sources PRIVATE ${FFMPEG_LIBRARIES} strmiids ole32 oleaut32 d3d12 dxgi cfgmgr32)
  # Matching FFmpeg imports and external libdovi propagate through lumivo_media.
  target_link_libraries(lumivo_sources PRIVATE d3d11 windowsapp dwmapi)

  if(LUMIVO_ENABLE_REMOTEPLAY)
    set(LUMIVO_ROOT "${CMAKE_CURRENT_SOURCE_DIR}")
    include(cmake/LumivoRemotePlay.cmake)
    target_compile_definitions(lumivo_sources PUBLIC LUMIVO_ENABLE_REMOTEPLAY=1)
    target_sources(lumivo_sources PRIVATE src/source/RemotePlaySource.cpp src/source/RemotePlaySessionSource.cpp)
    target_link_libraries(lumivo_sources PUBLIC lumivo_remoteplay_chiaki)
  endif()

  if(LUMIVO_ENABLE_MOONLIGHT)
    find_package(Opus CONFIG REQUIRED)
    target_compile_definitions(lumivo_sources PUBLIC LUMIVO_ENABLE_MOONLIGHT=1)
    target_sources(lumivo_sources PRIVATE src/source/MoonlightSessionSource.cpp)
    target_link_libraries(lumivo_sources PUBLIC lumivo_moonlight_protocol lumivo_moonlight_common_c PRIVATE Opus::opus)
  endif()

  if(LUMIVO_ENABLE_XBOX)
    set(LUMIVO_ROOT "${CMAKE_CURRENT_SOURCE_DIR}")
    include(LumivoXbox)
    include(cmake/LumivoXboxWeb.cmake)
    find_package(Opus CONFIG REQUIRED)
    target_compile_definitions(lumivo_sources PUBLIC LUMIVO_ENABLE_XBOX=1)
    target_sources(lumivo_sources PRIVATE src/source/XboxSessionSource.cpp src/source/XboxWebSource.cpp)
    target_link_libraries(lumivo_sources PUBLIC lumivo_xbox_protocol lumivo_xbox_web PRIVATE Opus::opus)
  endif()

  add_executable(lumivo_source_tests
    tests/integration/MediaFileSourceTests.cpp
  )
  lumivo_apply_warnings(lumivo_source_tests)
  target_compile_options(lumivo_source_tests PRIVATE /WX-)
  target_compile_features(lumivo_source_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_source_tests PRIVATE
    UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_include_directories(lumivo_source_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_source_tests PRIVATE lumivo_sources)

  add_executable(lumivo_capture_tests tests/integration/CaptureSourceTests.cpp)
  add_executable(lumivo_network_interlace_tests tests/integration/NetworkInterlaceTests.cpp)
  target_compile_features(lumivo_network_interlace_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_network_interlace_tests PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_link_libraries(lumivo_network_interlace_tests PRIVATE lumivo_engine)
  # #48: shared demux session, reconnect, buffering, damaged-data tolerance (tests/network).
  add_executable(lumivo_network_buffer_tests tests/integration/NetworkBufferTests.cpp)
  target_compile_features(lumivo_network_buffer_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_network_buffer_tests PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_link_libraries(lumivo_network_buffer_tests PRIVATE lumivo_engine)
  add_executable(lumivo_decklink_tests tests/unit/DeckLinkCaptureTests.cpp)
  target_compile_features(lumivo_decklink_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_decklink_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_decklink_tests PRIVATE lumivo_sources)
  add_executable(lumivo_screen_capture_tests tests/integration/ScreenCaptureTests.cpp)
  target_compile_features(lumivo_screen_capture_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_screen_capture_tests PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_link_libraries(lumivo_screen_capture_tests PRIVATE lumivo_engine dwmapi dxgi)
  add_executable(lumivo_wasapi_input_tests tests/integration/WasapiInputTests.cpp)
  target_compile_features(lumivo_wasapi_input_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_wasapi_input_tests PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_link_libraries(lumivo_wasapi_input_tests PRIVATE lumivo_sources)
  target_compile_features(lumivo_capture_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_capture_tests PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_link_libraries(lumivo_capture_tests PRIVATE lumivo_sources)

  add_executable(lumivo_live_timing_tests tests/unit/LivePresentationTimingTests.cpp)
  add_executable(lumivo_control_paint_tests tests/integration/ControlPaintTests.cpp)
  target_compile_features(lumivo_control_paint_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_control_paint_tests PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_include_directories(lumivo_control_paint_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/apps/lumivo/ui)
  target_link_libraries(lumivo_control_paint_tests PRIVATE lumivo_base comctl32 gdiplus uxtheme gdi32 user32 ole32)
  target_compile_features(lumivo_live_timing_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_live_timing_tests PRIVATE /utf-8)
  target_include_directories(lumivo_live_timing_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  add_test(NAME lumivo_live_timing COMMAND lumivo_live_timing_tests)
  add_executable(lumivo_gpu_overlay_tests tests/unit/GpuOverlayTests.cpp)
  target_compile_features(lumivo_gpu_overlay_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_gpu_overlay_tests PRIVATE /utf-8)
  target_include_directories(lumivo_gpu_overlay_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  add_test(NAME lumivo_gpu_overlay COMMAND lumivo_gpu_overlay_tests)

  # Frame pacing repair and the adaptive multiplier (ported from PushFPS): header-only logic.
  add_executable(lumivo_frame_pacing_repair_tests tests/unit/FramePacingRepairTests.cpp)
  target_compile_features(lumivo_frame_pacing_repair_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_frame_pacing_repair_tests PRIVATE /utf-8)
  target_include_directories(lumivo_frame_pacing_repair_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  add_executable(lumivo_adaptive_fg_multiplier_tests tests/unit/AdaptiveFgMultiplierTests.cpp)
  target_compile_features(lumivo_adaptive_fg_multiplier_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_adaptive_fg_multiplier_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_adaptive_fg_multiplier_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_adaptive_fg_multiplier_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_adaptive_fg_multiplier_tests PRIVATE lumivo_base lumivo_engine ${FFMPEG_LIBRARIES})
  add_executable(lumivo_adaptive_target_fps_tests tests/unit/AdaptiveTargetFpsTests.cpp)
  target_compile_features(lumivo_adaptive_target_fps_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_adaptive_target_fps_tests PRIVATE /utf-8)
  target_include_directories(lumivo_adaptive_target_fps_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  # Live HUD Lock on a real D3D12 device (ported from PushFPS).
  add_executable(lumivo_hud_lock_gpu_tests tests/integration/HudLockGpuTests.cpp)
  target_compile_features(lumivo_hud_lock_gpu_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_hud_lock_gpu_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_hud_lock_gpu_tests PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_link_libraries(lumivo_hud_lock_gpu_tests PRIVATE lumivo_pipeline d3d12 dxgi)
  add_dependencies(lumivo_hud_lock_gpu_tests lumivo_shader_hud_lock_update lumivo_shader_hud_lock_mask lumivo_shader_hud_lock_inpaint lumivo_shader_hud_lock_dynamic lumivo_shader_hud_lock_fill lumivo_shader_hud_lock_compose)
  # NVENC recording tuning (two-pass, psycho-visual AQ; options from PushFPS).
  add_executable(lumivo_nvenc_tuning_tests tests/integration/NvencTuningTests.cpp)
  target_compile_features(lumivo_nvenc_tuning_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_nvenc_tuning_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_nvenc_tuning_tests PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_link_libraries(lumivo_nvenc_tuning_tests PRIVATE lumivo_sinks lumivo_base d3d12 dxgi)
  add_executable(lumivo_repair_contract_tests tests/unit/RepairContractTests.cpp)
  add_executable(lumivo_subtitle_loading_tests tests/integration/SubtitleLoadingTests.cpp)
  add_executable(lumivo_subtitle_text_tests tests/integration/SubtitleTextTests.cpp)
  target_compile_features(lumivo_subtitle_text_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_subtitle_text_tests PRIVATE /utf-8)
  target_link_libraries(lumivo_subtitle_text_tests PRIVATE lumivo_engine)
  add_executable(lumivo_screenshot_combination_tests tests/integration/ScreenshotCombinationTests.cpp)
  target_link_libraries(lumivo_screenshot_combination_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_screenshot_combination_tests PRIVATE cxx_std_20)
  add_executable(lumivo_bitmap_subtitle_tests tests/integration/BitmapSubtitleTests.cpp)
  add_executable(lumivo_subtitle_format_tests tests/integration/SubtitleFormatTests.cpp)
  target_compile_features(lumivo_subtitle_format_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_subtitle_format_tests PRIVATE /utf-8)
  target_link_libraries(lumivo_subtitle_format_tests PRIVATE lumivo_engine)
  target_link_libraries(lumivo_bitmap_subtitle_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_bitmap_subtitle_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_subtitle_loading_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_subtitle_loading_tests PRIVATE cxx_std_20)
  # lumivo_engine is linked for the subtitle engine (SRT/ASS/VTT parsing +
  # indexed cue lookup); FFmpeg import libraries come from its public surface.
  target_link_libraries(lumivo_repair_contract_tests PRIVATE lumivo_base lumivo_engine ${FFMPEG_LIBRARIES})
  # This suite keeps many EnhancementSettings copies and P5 RPU blobs alive at once;
  # the default 1 MiB stack overflowed after the 2.0.7 test/struct growth (verified: it
  # completes with a larger stack). Same remedy the other suites already use.
  target_link_options(lumivo_repair_contract_tests PRIVATE /STACK:33554432)

  target_compile_features(lumivo_repair_contract_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_repair_contract_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_repair_contract_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  # main() holds hundreds of 8 KB EnhancementSettings copies; the 1 MB default stack overflowed partway (2.1.0).
  target_link_options(lumivo_repair_contract_tests PRIVATE /STACK:33554432)

  add_executable(lumivo_repair_parameter_tests tests/integration/RepairParameterTests.cpp)
  add_executable(lumivo_image_dimension_tests tests/integration/ImageDimensionTests.cpp)
  add_executable(lumivo_capture_color_probe tools/capture_color_probe/main.cpp)
  add_executable(lumivo_capture_copy_bench tools/capture_copy_bench/main.cpp)
  target_compile_features(lumivo_capture_copy_bench PRIVATE cxx_std_20)
  target_compile_options(lumivo_capture_copy_bench PRIVATE /utf-8 /WX-)
  target_compile_definitions(lumivo_capture_copy_bench PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_capture_copy_bench PRIVATE lumivo_engine)
  add_executable(lumivo_decode_profile_probe tools/decode_profile_probe/main.cpp)
  target_compile_features(lumivo_decode_profile_probe PRIVATE cxx_std_20)
  target_compile_options(lumivo_decode_profile_probe PRIVATE /utf-8 /WX-)
  target_compile_definitions(lumivo_decode_profile_probe PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_link_libraries(lumivo_decode_profile_probe PRIVATE d3d12 dxgi dxguid)
  # Custom (Dolby Vision profile 5): runs the shipped YuvToLinearRgb.dxil over a
  # decoded frame with the player's own root constants and dumps the working
  # signal, so the profile-5 colour conversion can be diffed against an
  # independent reference decode instead of being taken on trust.
  add_executable(lumivo_dovi_p5_probe tools/dovi_p5_probe/main.cpp)
  target_compile_features(lumivo_dovi_p5_probe PRIVATE cxx_std_20)
  target_compile_options(lumivo_dovi_p5_probe PRIVATE /utf-8 /WX-)
  target_compile_definitions(lumivo_dovi_p5_probe PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE
    LUMIVO_SHADER_DIR="${CMAKE_BINARY_DIR}/shaders")
  target_include_directories(lumivo_dovi_p5_probe PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include ${FFMPEG_INCLUDE_DIRS})
  target_link_libraries(lumivo_dovi_p5_probe PRIVATE d3d12 dxgi dxguid ${FFMPEG_LIBRARIES})
  add_dependencies(lumivo_dovi_p5_probe lumivo_shader_yuv_to_rgb)
  add_executable(lumivo_fsr_dispatch_tests tests/integration/FsrFgDispatchTests.cpp)
  target_compile_features(lumivo_fsr_dispatch_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_fsr_dispatch_tests PRIVATE lumivo_gfx d3d12 dxgi dxguid)
  add_executable(lumivo_fsr4_vendor_gate_tests tests/integration/Fsr4VendorGateTests.cpp)
  target_compile_features(lumivo_fsr4_vendor_gate_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_fsr4_vendor_gate_tests PRIVATE lumivo_gfx d3d12 dxgi dxguid)
# Everything that touches media headers (NetworkInput, Dovi, the audio tests) needs these.
# Upstream relies on its own build environment exporting them; we add them globally.
include_directories(${FFMPEG_INCLUDE_DIRS})

  # The FSR probes include the FidelityFX SDK headers directly, so they cannot be built
  # without the local SDK tree (same guard as the FSR backend above). They are diagnostic
  # tools only; the player and the tests do not need them.
  if(EXISTS "${LUMIVO_FIDELITYFX2_ROOT}/api/include/ffx_api_loader.h")
    add_executable(lumivo_fsr_probe tools/fsr_probe/main.cpp)
    target_compile_features(lumivo_fsr_probe PRIVATE cxx_std_20)
    target_compile_options(lumivo_fsr_probe PRIVATE /utf-8 /WX-)
    target_compile_definitions(lumivo_fsr_probe PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
    target_include_directories(lumivo_fsr_probe PRIVATE ${LUMIVO_FIDELITYFX2_INCLUDE_DIRS})
    target_compile_definitions(lumivo_fsr_probe PRIVATE LUMIVO_FFX_LOADER=L"${LUMIVO_FIDELITYFX2_ROOT}/signedbin/amd_fidelityfx_loader_dx12.dll")
    target_link_libraries(lumivo_fsr_probe PRIVATE d3d12 dxgi dxguid)
    add_executable(lumivo_fsr_upscale_probe tools/fsr_upscale_probe/main.cpp)
    target_compile_features(lumivo_fsr_upscale_probe PRIVATE cxx_std_20)
    target_compile_options(lumivo_fsr_upscale_probe PRIVATE /utf-8 /WX-)
    target_compile_definitions(lumivo_fsr_upscale_probe PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
    target_include_directories(lumivo_fsr_upscale_probe PRIVATE ${LUMIVO_FIDELITYFX2_INCLUDE_DIRS})
    target_compile_definitions(lumivo_fsr_upscale_probe PRIVATE LUMIVO_FFX_LOADER=L"${LUMIVO_FIDELITYFX2_ROOT}/signedbin/amd_fidelityfx_loader_dx12.dll")
    target_link_libraries(lumivo_fsr_upscale_probe PRIVATE d3d12 dxgi dxguid)
  endif()
  add_executable(lumivo_capture_color_tests tests/unit/CaptureColorContractTests.cpp)
  add_executable(lumivo_capture_format_selection_tests tests/unit/CaptureFormatSelectionTests.cpp)
  target_compile_features(lumivo_capture_format_selection_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_capture_format_selection_tests PRIVATE /utf-8)
  target_include_directories(lumivo_capture_format_selection_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_compile_definitions(lumivo_capture_format_selection_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_capture_format_selection_tests PRIVATE ole32 strmiids)
  add_executable(lumivo_capture_auto_adapt_tests tests/unit/CaptureAutoAdaptTests.cpp)
  target_compile_features(lumivo_capture_auto_adapt_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_capture_auto_adapt_tests PRIVATE /utf-8)
  target_include_directories(lumivo_capture_auto_adapt_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_compile_definitions(lumivo_capture_auto_adapt_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_capture_auto_adapt_tests PRIVATE ole32 strmiids)
  add_executable(lumivo_presentation_worker_tests tests/unit/LiveGpuSchedulerTests.cpp)
  add_executable(lumivo_async_display_query_tests tests/unit/AsyncDisplayQueryTests.cpp)
  add_executable(lumivo_tearing_detector_tests tests/unit/TearingDetectorTests.cpp)
  target_compile_features(lumivo_tearing_detector_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_tearing_detector_tests PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/include")
  target_compile_features(lumivo_async_display_query_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_async_display_query_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_link_libraries(lumivo_async_display_query_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_presentation_worker_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_presentation_worker_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_presentation_worker_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  add_executable(lumivo_realtime_preview_tests tests/unit/RealtimePreviewSchedulingTests.cpp)
  target_compile_features(lumivo_realtime_preview_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_realtime_preview_tests PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_include_directories(lumivo_realtime_preview_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  # Its headers carry UTF-8 Chinese literals (CaptureBuffer.h, EnhancementSettings.h).
  target_compile_options(lumivo_realtime_preview_tests PRIVATE /utf-8)
  add_executable(lumivo_live_presentation_tests tests/integration/LivePresentationTests.cpp)
  # wmain holds many PlayerSnapshot locals; the default 1 MiB stack overflowed at entry.
  target_link_options(lumivo_live_presentation_tests PRIVATE /STACK:8388608)
  add_executable(lumivo_hdr_display_state_tests tests/unit/HdrDisplayStateTests.cpp)
  target_compile_features(lumivo_hdr_display_state_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_hdr_display_state_tests PRIVATE /utf-8)
  target_include_directories(lumivo_hdr_display_state_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  add_executable(lumivo_nr_runtime_switch_tests tests/integration/NrRuntimeSwitchTests.cpp)
  target_compile_features(lumivo_nr_runtime_switch_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_nr_runtime_switch_tests PRIVATE lumivo_engine)

  add_executable(lumivo_nr_model_settings_tests tests/unit/NrModelSettingsTests.cpp)
  target_compile_features(lumivo_nr_model_settings_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_model_settings_tests PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_model_settings_tests PRIVATE lumivo_engine)
  target_link_options(lumivo_nr_model_settings_tests PRIVATE /STACK:33554432)
  add_executable(lumivo_nr_lab_recipe_tests tests/unit/NrLabRecipeTests.cpp)
  target_compile_options(lumivo_nr_lab_recipe_tests PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_lab_recipe_tests PRIVATE lumivo_engine)
  if(LUMIVO_ENABLE_LIBDOVI)
    add_executable(lumivo_libdovi_bridge_tests tests/unit/LibDoviBridgeTests.cpp)
    target_compile_features(lumivo_libdovi_bridge_tests PRIVATE cxx_std_20)
    target_include_directories(lumivo_libdovi_bridge_tests PRIVATE include ${FFMPEG_INCLUDE_DIRS})
    target_link_libraries(lumivo_libdovi_bridge_tests PRIVATE lumivo_libdovi ${FFMPEG_LIBRARIES})
  endif()
  add_executable(lumivo_buffering_gate_tests tests/unit/BufferingGateTests.cpp)
  target_compile_features(lumivo_buffering_gate_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_buffering_gate_tests PRIVATE /utf-8)
  target_include_directories(lumivo_buffering_gate_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  add_executable(lumivo_audio_timeline_tests tests/integration/AudioTimelineTests.cpp)
  target_include_directories(lumivo_audio_timeline_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_compile_features(lumivo_audio_timeline_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_audio_timeline_tests PRIVATE lumivo_sinks)
  add_executable(lumivo_capture_audio_tests tests/integration/CaptureAudioTests.cpp)
  add_test(NAME lumivo_capture_audio_hdmi_branch COMMAND lumivo_capture_audio_tests --hdmi-branch)
  add_test(NAME lumivo_capture_audio_bitstream_reservation COMMAND lumivo_capture_audio_tests --bitstream-reservation)
  add_test(NAME lumivo_capture_audio_ps5_startup COMMAND lumivo_capture_audio_tests --ps5-audio-startup)
  set_tests_properties(lumivo_capture_audio_hdmi_branch lumivo_capture_audio_bitstream_reservation
    lumivo_capture_audio_ps5_startup PROPERTIES SKIP_RETURN_CODE 77)
  target_include_directories(lumivo_capture_audio_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  add_executable(lumivo_avermedia_switch_tests tests/unit/AverMediaAudioSwitchTests.cpp)
  target_compile_features(lumivo_avermedia_switch_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_avermedia_switch_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_link_libraries(lumivo_avermedia_switch_tests PRIVATE lumivo_sources)
  add_executable(lumivo_avermedia_carrier_tests tests/unit/AverMediaCarrierTests.cpp)
  target_compile_features(lumivo_avermedia_carrier_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_avermedia_carrier_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_avermedia_carrier_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_include_directories(lumivo_avermedia_carrier_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  add_test(NAME lumivo_avermedia_carrier COMMAND lumivo_avermedia_carrier_tests)
  target_link_libraries(lumivo_avermedia_carrier_tests PRIVATE lumivo_sources ${FFMPEG_LIBRARIES})
  add_library(lumivo_avermedia_fake_vendor SHARED tests/fixtures/FakeAverMediaVendor.cpp tests/fixtures/FakeAverMediaVendor.def)
  target_compile_features(lumivo_avermedia_fake_vendor PRIVATE cxx_std_20)
  target_compile_options(lumivo_avermedia_fake_vendor PRIVATE /utf-8)
  target_compile_definitions(lumivo_avermedia_fake_vendor PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_include_directories(lumivo_avermedia_fake_vendor PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_avermedia_fake_vendor PRIVATE ole32)
  add_library(lumivo_avermedia_fake_missing SHARED tests/fixtures/FakeAverMediaVendor.cpp tests/fixtures/FakeAverMediaVendorMissing.def)
  target_compile_features(lumivo_avermedia_fake_missing PRIVATE cxx_std_20)
  target_compile_options(lumivo_avermedia_fake_missing PRIVATE /utf-8)
  target_compile_definitions(lumivo_avermedia_fake_missing PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_include_directories(lumivo_avermedia_fake_missing PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_avermedia_fake_missing PRIVATE ole32)
  add_executable(lumivo_avermedia_vendor_tests tests/unit/AverMediaVendorAudioTests.cpp)
  target_compile_features(lumivo_avermedia_vendor_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_avermedia_vendor_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_avermedia_vendor_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_link_libraries(lumivo_avermedia_vendor_tests PRIVATE lumivo_sources)
  foreach(sdk_variant IN ITEMS Full NoGet NoSet)
    string(TOLOWER ${sdk_variant} sdk_variant_lower)
    set(sdk_target lumivo_avermedia_fake_sdk_${sdk_variant_lower})
    add_library(${sdk_target} SHARED tests/fixtures/FakeAverMediaSdk.cpp tests/fixtures/FakeAverMediaSdk${sdk_variant}.def)
    target_compile_features(${sdk_target} PRIVATE cxx_std_20)
    target_compile_definitions(${sdk_target} PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  endforeach()
  add_executable(lumivo_avermedia_passthrough_tests tests/unit/AverMediaPassthroughTests.cpp)
  target_compile_features(lumivo_avermedia_passthrough_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_avermedia_passthrough_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_avermedia_passthrough_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_link_libraries(lumivo_avermedia_passthrough_tests PRIVATE lumivo_sources)
  add_executable(lumivo_iec61937_probe_tests tests/unit/Iec61937ProbeTests.cpp)
  target_compile_features(lumivo_iec61937_probe_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_iec61937_probe_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_link_libraries(lumivo_iec61937_probe_tests PRIVATE lumivo_sinks)
  if(LUMIVO_FFMPEG_ROOT AND EXISTS "${LUMIVO_FFMPEG_ROOT}/include/libavcodec/avcodec.h")
    add_executable(lumivo_bitstream_audio_test tools/bitstream_audio_test/main.cpp)
    target_compile_features(lumivo_bitstream_audio_test PRIVATE cxx_std_20)
    target_compile_options(lumivo_bitstream_audio_test PRIVATE /utf-8 /WX-)
    target_compile_definitions(lumivo_bitstream_audio_test PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
    target_include_directories(lumivo_bitstream_audio_test PRIVATE ${FFMPEG_INCLUDE_DIRS})
    target_link_libraries(lumivo_bitstream_audio_test PRIVATE lumivo_sinks lumivo_base ${FFMPEG_LIBRARIES})
  endif()
  add_executable(lumivo_audio_waveform_tests tests/integration/AudioWaveformTests.cpp)
  target_compile_features(lumivo_audio_waveform_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_audio_waveform_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_audio_waveform_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_link_libraries(lumivo_audio_waveform_tests PRIVATE lumivo_sinks ${FFMPEG_LIBRARIES})
  target_compile_features(lumivo_capture_audio_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_capture_audio_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_link_libraries(lumivo_capture_audio_tests PRIVATE lumivo_sinks)
  target_compile_features(lumivo_live_presentation_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_live_presentation_tests PRIVATE lumivo_engine)
  add_executable(lumivo_fg_admission_tests tests/integration/FgAdmissionTests.cpp)
  target_compile_features(lumivo_fg_admission_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_fg_admission_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_fg_admission_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_capture_color_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_capture_color_tests PRIVATE lumivo_sources)
  add_executable(lumivo_capture_startup_tests tests/unit/CaptureStartupTests.cpp)
  target_compile_features(lumivo_capture_startup_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_capture_startup_tests PRIVATE /utf-8)
  target_link_libraries(lumivo_capture_startup_tests PRIVATE lumivo_sources ole32)
  add_executable(lumivo_capture_compressed_tests tests/unit/CaptureCompressedDecoderTests.cpp)
  target_compile_features(lumivo_capture_compressed_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_capture_compressed_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_capture_compressed_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_link_libraries(lumivo_capture_compressed_tests PRIVATE lumivo_sources lumivo_gfx ${FFMPEG_LIBRARIES})
  add_executable(lumivo_magewell_probe tools/magewell_probe/main.cpp)
  target_compile_features(lumivo_magewell_probe PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_magewell_probe PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_link_libraries(lumivo_magewell_probe PRIVATE lumivo_sources)
  add_executable(lumivo_magewell_frame_pump_tests tests/unit/MagewellFramePumpTests.cpp)
  target_compile_features(lumivo_magewell_frame_pump_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_magewell_frame_pump_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src/source)
  add_executable(lumivo_stream_decode_bench tools/stream_decode_bench/main.cpp)
  target_compile_features(lumivo_stream_decode_bench PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_stream_decode_bench PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_include_directories(lumivo_stream_decode_bench PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_link_libraries(lumivo_stream_decode_bench PRIVATE lumivo_sources ${FFMPEG_LIBRARIES} d3d12 dxgi)
  add_executable(lumivo_yuy2_color_tests tests/integration/Yuy2ColorTests.cpp)
  target_compile_features(lumivo_yuy2_color_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_yuy2_color_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_capture_color_probe PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_capture_color_probe PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_capture_color_probe PRIVATE lumivo_engine)
  target_compile_features(lumivo_image_dimension_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_image_dimension_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_compile_definitions(lumivo_image_dimension_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN LUMIVO_PROJECT_ROOT="${CMAKE_CURRENT_SOURCE_DIR}")
  target_link_libraries(lumivo_image_dimension_tests PRIVATE lumivo_engine)
  add_executable(lumivo_preview_geometry_tests tests/integration/PreviewGeometryTests.cpp)
  add_executable(lumivo_present_sink_lifecycle_tests tests/perf/PresentSinkLifecycleTests.cpp)
  target_compile_features(lumivo_present_sink_lifecycle_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_present_sink_lifecycle_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_present_sink_lifecycle_tests PRIVATE lumivo_gfx user32)
  add_executable(lumivo_settings_transaction_tests tests/integration/SettingsTransactionTests.cpp)
  target_compile_features(lumivo_settings_transaction_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_settings_transaction_tests PRIVATE lumivo_engine)
  add_executable(lumivo_capture_cadence_fg_tests tests/integration/CaptureCadenceFgTests.cpp)
  target_compile_features(lumivo_capture_cadence_fg_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_capture_cadence_fg_tests PRIVATE lumivo_engine)
  add_executable(lumivo_sr_quality_tests tests/integration/SrQualityTests.cpp)
  target_compile_features(lumivo_sr_quality_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_sr_quality_tests PRIVATE lumivo_engine)
  add_executable(lumivo_experimental_backend_tests tests/integration/ExperimentalBackendTests.cpp)
  target_compile_features(lumivo_experimental_backend_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_experimental_backend_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_compile_definitions(lumivo_experimental_backend_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_experimental_backend_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_preview_geometry_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_preview_geometry_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_compile_definitions(lumivo_preview_geometry_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_preview_geometry_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_repair_parameter_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_repair_parameter_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_compile_definitions(lumivo_repair_parameter_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN LUMIVO_PROJECT_ROOT="${CMAKE_CURRENT_SOURCE_DIR}")
  target_link_libraries(lumivo_repair_parameter_tests PRIVATE lumivo_pipeline lumivo_sinks lumivo_nvof)
  add_executable(lumivo_repair_fg_tests tests/integration/RepairFgTests.cpp)
  add_executable(lumivo_export_frame_pool_tests tests/integration/ExportFramePoolTests.cpp)
  add_executable(lumivo_export_worker_failure_tests tests/integration/ExportWorkerFailureTests.cpp)
  add_executable(lumivo_export_workflow_tests tests/integration/ExportWorkflowTests.cpp)
  # Diagnostic-only graph variant: an identity-copy C ABI provider is admitted
  # on the actual test adapter. Production graph and hardware policy are unchanged.
  set(LUMIVO_AMD_NR_TEST_GRAPH_SOURCE "${CMAKE_CURRENT_SOURCE_DIR}/src/pipeline/EnhanceGraph.cpp" CACHE FILEPATH "Graph snapshot for AMD identity regression only")
  file(READ "${LUMIVO_AMD_NR_TEST_GRAPH_SOURCE}" _amd_nr_graph)
  # A pattern that stops matching must stop the build: the fixture then runs on
  # the real adapter, and every AMD case fails with "requires an AMD adapter".
  set(_amd_nr_open "ring_->queue(),context_.adapter().vendorId,instance->model.performance))return false;")
  string(FIND "${_amd_nr_graph}" "${_amd_nr_open}" _amd_nr_open_at)
  if(_amd_nr_open_at EQUAL -1)
    message(FATAL_ERROR "AMD NR identity fixture: the backend open call in EnhanceGraph.cpp changed; update this pattern")
  endif()
  string(REPLACE "${_amd_nr_open}"
    "ring_->queue(),0x1002 /* identity fixture only */,instance->model.performance))return false;" _amd_nr_graph "${_amd_nr_graph}")
  file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/amd-nr-graph-test")
  file(WRITE "${CMAKE_BINARY_DIR}/amd-nr-graph-test/EnhanceGraph.cpp" "${_amd_nr_graph}")
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${LUMIVO_AMD_NR_TEST_GRAPH_SOURCE}")
  add_executable(lumivo_amd_nr_graph_tests tests/integration/LmxxfNrGraphTests.cpp src/engine/EffectChain.cpp "${CMAKE_BINARY_DIR}/amd-nr-graph-test/EnhanceGraph.cpp")
  target_compile_features(lumivo_amd_nr_graph_tests PRIVATE cxx_std_20)
  # The copied graph includes its sibling headers (BorderGuard.h, HudProtect.h) by relative path.
  target_include_directories(lumivo_amd_nr_graph_tests PRIVATE $<TARGET_PROPERTY:lumivo_pipeline,INCLUDE_DIRECTORIES> "${CMAKE_CURRENT_SOURCE_DIR}/src/pipeline")
  target_compile_definitions(lumivo_amd_nr_graph_tests PRIVATE $<TARGET_PROPERTY:lumivo_pipeline,COMPILE_DEFINITIONS>)
  target_compile_options(lumivo_amd_nr_graph_tests PRIVATE /utf-8 /WX-)
  target_link_libraries(lumivo_amd_nr_graph_tests PRIVATE lumivo_pipeline lumivo_sinks)
  add_dependencies(lumivo_amd_nr_graph_tests lumivo_lmxxf_fake_runtime lumivo_lmxxf_fake_original_runtime)
  target_compile_features(lumivo_export_workflow_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_export_workflow_tests PRIVATE /utf-8)
  target_link_libraries(lumivo_export_workflow_tests PRIVATE lumivo_engine)
  add_executable(lumivo_export_queue_tests tests/unit/ExportQueueTests.cpp)
  target_compile_features(lumivo_export_queue_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_export_queue_tests PRIVATE /utf-8)
  target_link_libraries(lumivo_export_queue_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_export_worker_failure_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_export_worker_failure_tests PRIVATE lumivo_engine)
  add_executable(lumivo_fg_lifecycle_tests tests/integration/FgLifecycleTests.cpp)
  add_executable(lumivo_fg_settings_tests tests/integration/FgSettingsTests.cpp)
  add_executable(lumivo_fg_sustained_tests tests/integration/FgSustainedTests.cpp)
  target_compile_features(lumivo_fg_sustained_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_fg_sustained_tests PRIVATE lumivo_engine)
  add_executable(lumivo_fg_presentation_tests tests/integration/FgPresentationTests.cpp)
  add_executable(lumivo_amf_frc_tests tests/integration/AmfFrcTests.cpp)
  target_compile_features(lumivo_amf_frc_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_amf_frc_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_link_libraries(lumivo_amf_frc_tests PRIVATE lumivo_engine)
  add_executable(lumivo_fsr_switch_tests tests/integration/FsrFgSwitchTests.cpp)
  target_compile_features(lumivo_fsr_switch_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_fsr_switch_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_link_libraries(lumivo_fsr_switch_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_fg_presentation_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_fg_presentation_tests PRIVATE LUMIVO_PROJECT_ROOT="${CMAKE_CURRENT_SOURCE_DIR}")
  target_link_libraries(lumivo_fg_presentation_tests PRIVATE lumivo_engine)
  add_executable(lumivo_player_tracks_tests tests/integration/PlayerTracksTests.cpp)
  add_executable(lumivo_scheduling_chain_tests tests/integration/SchedulingChainTests.cpp)
  add_executable(lumivo_capture_latency_tests tests/integration/CaptureLatencyComparisonTests.cpp)
  target_compile_features(lumivo_capture_latency_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_capture_latency_tests PRIVATE /utf-8)
  target_link_libraries(lumivo_capture_latency_tests PRIVATE lumivo_engine)
  add_dependencies(lumivo_capture_latency_tests lumivo_shader_present_blit)
  add_executable(lumivo_presentation_pacing_tests tests/integration/PresentationPacingTests.cpp)
  target_compile_features(lumivo_presentation_pacing_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_presentation_pacing_tests PRIVATE /utf-8)
  target_link_libraries(lumivo_presentation_pacing_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_scheduling_chain_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_scheduling_chain_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_player_tracks_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_player_tracks_tests PRIVATE lumivo_engine)
  add_executable(lumivo_audio_track_output_tests tests/integration/AudioTrackOutputTests.cpp)
  add_executable(lumivo_audio_playback_rate_tests tests/integration/AudioPlaybackRateTests.cpp)
  target_compile_features(lumivo_audio_playback_rate_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_audio_playback_rate_tests PRIVATE lumivo_sinks)
  target_compile_features(lumivo_audio_track_output_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_audio_track_output_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_fg_settings_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_fg_settings_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_fg_lifecycle_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_fg_lifecycle_tests PRIVATE LUMIVO_PROJECT_ROOT="${CMAKE_CURRENT_SOURCE_DIR}")
  target_link_libraries(lumivo_fg_lifecycle_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_export_frame_pool_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_export_frame_pool_tests PRIVATE LUMIVO_PROJECT_ROOT="${CMAKE_CURRENT_SOURCE_DIR}")
  target_link_libraries(lumivo_export_frame_pool_tests PRIVATE lumivo_engine)
  add_executable(lumivo_motion_validation_tests tests/integration/MotionValidationTests.cpp)
  add_executable(lumivo_depth_response_tests tests/integration/DepthResponseTests.cpp)
  add_executable(lumivo_srfg_depth_tests tests/integration/SrFgDepthResponseTests.cpp)
  target_compile_features(lumivo_srfg_depth_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_srfg_depth_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_compile_definitions(lumivo_srfg_depth_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN LUMIVO_PROJECT_ROOT="${CMAKE_CURRENT_SOURCE_DIR}")
  target_link_libraries(lumivo_srfg_depth_tests PRIVATE lumivo_engine)
  add_executable(lumivo_fg_motion_boundary_tests tests/integration/FgMotionBoundaryTests.cpp)
  target_compile_features(lumivo_fg_motion_boundary_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_fg_motion_boundary_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_compile_definitions(lumivo_fg_motion_boundary_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN LUMIVO_PROJECT_ROOT="${CMAKE_CURRENT_SOURCE_DIR}")
  target_link_libraries(lumivo_fg_motion_boundary_tests PRIVATE lumivo_engine)
  add_executable(lumivo_fg_xess_boundary_tests tests/integration/FgXessBoundaryTests.cpp)
  target_compile_features(lumivo_fg_xess_boundary_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_fg_xess_boundary_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_compile_definitions(lumivo_fg_xess_boundary_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN LUMIVO_PROJECT_ROOT="${CMAKE_CURRENT_SOURCE_DIR}")
  target_link_libraries(lumivo_fg_xess_boundary_tests PRIVATE lumivo_engine d3d11 dxgi)
  add_executable(lumivo_xess_motion_contract_tests tests/integration/XessMotionContractTests.cpp)
  target_compile_features(lumivo_xess_motion_contract_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_xess_motion_contract_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_compile_definitions(lumivo_xess_motion_contract_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN LUMIVO_PROJECT_ROOT="${CMAKE_CURRENT_SOURCE_DIR}")
  target_link_libraries(lumivo_xess_motion_contract_tests PRIVATE lumivo_engine)
  add_executable(lumivo_xess_motion_quality_tests tests/integration/XessMotionQualityTests.cpp)
  target_compile_features(lumivo_xess_motion_quality_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_xess_motion_quality_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_compile_definitions(lumivo_xess_motion_quality_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN LUMIVO_PROJECT_ROOT="${CMAKE_CURRENT_SOURCE_DIR}")
  target_link_libraries(lumivo_xess_motion_quality_tests PRIVATE lumivo_engine)
  # Qt 6.8.3 is staged under deps/ (the user allowed the latest Qt). The probe is
# opt-in so a normal product build never depends on Qt being present.
option(LUMIVO_BUILD_QT_PROBE "Build the Qt + D3D12 host probe" OFF)
option(LUMIVO_BUILD_QML_UI "Build the QML front end" OFF)
if(LUMIVO_BUILD_QT_PROBE OR LUMIVO_BUILD_QML_UI)
  find_package(Qt6 6.8 QUIET COMPONENTS Core Gui Qml Quick QuickControls2 Widgets Network)
endif()

# The QML bridge. It is engine code (no QML files), so it compiles into a
# separate small library rather than into lumivo_engine: the product build must
# never depend on Qt being installed.
if(LUMIVO_BUILD_QML_UI AND Qt6_FOUND)
  if(LUMIVO_ENABLE_REMOTEPLAY)
    include(cmake/LumivoPsnService.cmake)
  endif()
  # The Dusk palette's startup music (StartupMusic.h): Media Foundation's media engine.
  add_library(lumivo_startup_music STATIC src/ui/StartupMusic.cpp include/lumivo/ui/StartupMusic.h)
  set_target_properties(lumivo_startup_music PROPERTIES AUTOMOC ON)
  target_compile_features(lumivo_startup_music PUBLIC cxx_std_20)
  target_compile_options(lumivo_startup_music PRIVATE /utf-8)
  target_include_directories(lumivo_startup_music PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_startup_music PUBLIC lumivo_base Qt6::Core PRIVATE ole32 oleaut32 mfplat mfuuid)
  add_executable(lumivo_startup_music_tests tests/qml/StartupMusicTests.cpp)
  target_link_libraries(lumivo_startup_music_tests PRIVATE lumivo_startup_music)
  set(LUMIVO_UPDATE_PUBLIC_KEY "" CACHE STRING "Ed25519 release verification key as 64 lowercase hex digits")
  set(LUMIVO_UPDATE_TEST_PORT "" CACHE STRING "Local HTTP update fixture port (test builds only)")
  string(LENGTH "${LUMIVO_UPDATE_PUBLIC_KEY}" lumivo_update_key_length)
  if(LUMIVO_UPDATE_PUBLIC_KEY AND
     (NOT lumivo_update_key_length EQUAL 64 OR NOT LUMIVO_UPDATE_PUBLIC_KEY MATCHES "^[0-9a-f]+$"))
    message(FATAL_ERROR "LUMIVO_UPDATE_PUBLIC_KEY must be a 32-byte Ed25519 public key in lowercase hex")
  endif()
  find_package(OpenSSL 1.1.1 REQUIRED COMPONENTS Crypto)
  add_library(lumivo_portable_manifest STATIC src/base/PortableUpdateManifest.cpp)
  target_compile_features(lumivo_portable_manifest PUBLIC cxx_std_20)
  target_compile_definitions(lumivo_portable_manifest PRIVATE LUMIVO_UPDATE_PUBLIC_KEY="${LUMIVO_UPDATE_PUBLIC_KEY}")
  if(LUMIVO_UPDATE_TEST_PORT)
    if(NOT LUMIVO_UPDATE_TEST_PORT MATCHES "^[1-9][0-9]*$" OR LUMIVO_UPDATE_TEST_PORT GREATER 65535
       OR NOT LUMIVO_DISPLAY_VERSION MATCHES "-.*test")
      message(FATAL_ERROR "The loopback update server requires a valid port and a test display version")
    endif()
    target_compile_definitions(lumivo_portable_manifest PRIVATE LUMIVO_UPDATE_TEST_PORT=${LUMIVO_UPDATE_TEST_PORT})
  endif()
  if(LUMIVO_UPDATE_TEST_PORT)
    set(lumivo_update_test_build true)
  else()
    set(lumivo_update_test_build false)
  endif()
  file(GENERATE OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/portable-update-trust.json"
    CONTENT "{\"publicKey\":\"${LUMIVO_UPDATE_PUBLIC_KEY}\",\"testBuild\":${lumivo_update_test_build}}\n")
  target_include_directories(lumivo_portable_manifest PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/include")
  target_link_libraries(lumivo_portable_manifest PUBLIC Qt6::Core PRIVATE OpenSSL::Crypto ws2_32 crypt32)

  add_executable(lumivo_portable_launcher WIN32 apps/lumivo-portable/Launcher.cpp src/base/LauncherInstance.cpp)
  target_compile_features(lumivo_portable_launcher PRIVATE cxx_std_20)
  target_compile_options(lumivo_portable_launcher PRIVATE /utf-8)
  target_compile_definitions(lumivo_portable_launcher PRIVATE UNICODE _UNICODE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_portable_launcher PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/include")
  target_link_libraries(lumivo_portable_launcher PRIVATE shell32 user32)
  add_executable(lumivo_update_worker apps/lumivo-portable/UpdateWorker.cpp)
  target_compile_definitions(lumivo_update_worker PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_update_worker PRIVATE lumivo_portable_manifest ole32 uuid)
  add_library(lumivo_update_checker STATIC src/ui/UpdateChecker.cpp include/lumivo/ui/UpdateChecker.h
    src/ui/PortableUpdate.cpp include/lumivo/ui/PortableUpdate.h)
  set_target_properties(lumivo_update_checker PROPERTIES AUTOMOC ON)
  target_compile_features(lumivo_update_checker PUBLIC cxx_std_20)
  target_compile_options(lumivo_update_checker PRIVATE /utf-8)
  target_include_directories(lumivo_update_checker PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_update_checker
    PUBLIC Qt6::Core Qt6::Gui Qt6::Network lumivo_portable_manifest
    PRIVATE OpenSSL::Crypto)
  add_library(lumivo_qml_bridge STATIC src/ui/QmlExportQueueModel.cpp include/lumivo/ui/QmlExportQueueModel.h src/ui/QmlPlayerBridge.cpp src/ui/ThumbnailProvider.cpp
    src/ui/PlaylistModel.cpp include/lumivo/ui/PlaylistModel.h
    src/ui/LiveTranslation.cpp src/ui/LiveTranslation.h
    src/ui/LiveSentences.cpp src/ui/LiveSentences.h
    src/ui/LiveAsr.cpp src/ui/LiveAsr.h
    src/ui/AsrAudioTap.cpp src/ui/AsrAudioTap.h
    src/ui/GameSubUpdates.h
    src/ui/GameSubController.cpp src/ui/GameSubController.h src/ui/GameSubSubtitlePolicy.h src/ui/GameSubDatabase.h
    src/ui/AsrModels.cpp src/ui/AsrModels.h
    src/ui/AsrWorker.cpp src/ui/AsrWorker.h
    src/ui/TranslationAssets.cpp src/ui/TranslationAssets.h
    src/ui/WinCaptionReader.cpp src/ui/WinCaptionReader.h
    include/lumivo/ui/QmlPlayerBridge.h include/lumivo/ui/ThumbnailProvider.h
    # Custom: the start-up format badge, same layered-window construction.
    src/media/FormatBadgeWindow.cpp
    # P4-c: the existing subtitle renderer, reused as-is (no second renderer).
    apps/lumivo/ui/SubtitleOverlay.cpp)
  set_source_files_properties(apps/lumivo/ui/SubtitleOverlay.cpp PROPERTIES COMPILE_OPTIONS /utf-8)
  # AUTOMOC: QmlPlayerBridge declares Q_OBJECT, so its meta-object has to be
  # generated. Without this the library links but every signal is unresolved.
  # Keep bridge domains explicit: no source glob or duplicate runtime state.
  target_sources(lumivo_qml_bridge PRIVATE
    src/ui/NvidiaVrrProfileController.cpp
    include/lumivo/ui/NvidiaVrrProfileController.h
    src/ui/bridge/Hardware.cpp
    src/ui/bridge/Status.cpp
    src/ui/bridge/FrameGeneration.cpp
    src/ui/bridge/Colour.cpp
    src/ui/bridge/Preferences.cpp
    src/ui/bridge/AnrDownload.cpp
    src/ui/bridge/RifeDownload.cpp
    src/ui/bridge/Capture.cpp
    src/ui/bridge/VirtualCaptureAudioSetup.cpp
    src/ui/bridge/VirtualCaptureAudioSetup.h
    src/ui/bridge/RemotePlay.cpp
    src/ui/bridge/Export.cpp
    src/ui/bridge/Subtitles.cpp
    src/ui/bridge/Playback.cpp
    src/ui/bridge/Enhancement.cpp
    src/ui/bridge/Chain.cpp
    src/ui/bridge/Recording.cpp
    src/ui/RecordingHudRenderer.cpp
    src/ui/bridge/VirtualCamera.cpp
    src/ui/bridge/View.cpp
    src/ui/bridge/Hotkeys.cpp
    # Custom (Chrome bridge): local HTTP endpoint the browser extension posts to.
    src/ui/bridge/PlaybackServer.cpp
    include/lumivo/ui/PlaybackServer.h
    # Local NDJSON IPC server (QLocalServer) for CLI single-instance handoff and external control.
    src/ui/bridge/LocalIpcServer.cpp
    include/lumivo/ui/LocalIpcServer.h
    # Performance diagnostics (Settings → About): session, system snapshot and sampler.
    src/ui/bridge/Diagnostics.cpp
    src/ui/PerfDiagnostics.cpp
    include/lumivo/ui/PerfDiagnostics.h
    src/ui/PerfDiagnosticsSystem.cpp
    src/ui/PerfDiagnosticsSystem.h
    src/ui/QmlPlayerBridge_p.h)
  target_link_libraries(lumivo_qml_bridge PRIVATE pdh powrprof dxgi)
  set_target_properties(lumivo_qml_bridge PROPERTIES AUTOMOC ON)
  # Interface language (UiLanguage.h): its own small library so the streaming models,
  # which are tested without the player, translate their messages too.
  add_library(lumivo_ui_i18n STATIC src/ui/UiLanguage.cpp include/lumivo/ui/UiLanguage.h)
  target_compile_features(lumivo_ui_i18n PUBLIC cxx_std_20)
  target_compile_options(lumivo_ui_i18n PRIVATE /utf-8)
  target_include_directories(lumivo_ui_i18n PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_ui_i18n PUBLIC lumivo_base Qt6::Core)
  target_link_libraries(lumivo_qml_bridge PUBLIC lumivo_ui_i18n lumivo_update_checker)
  add_executable(lumivo_playback_server_tests tests/unit/PlaybackServerTests.cpp src/ui/bridge/PlaybackServer.cpp include/lumivo/ui/PlaybackServer.h)
  set_target_properties(lumivo_playback_server_tests PROPERTIES AUTOMOC ON)
  target_compile_features(lumivo_playback_server_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_playback_server_tests PRIVATE lumivo_base Qt6::Core Qt6::Network)
  add_executable(lumivo_local_ipc_tests tests/unit/LocalIpcServerTests.cpp src/ui/bridge/LocalIpcServer.cpp include/lumivo/ui/LocalIpcServer.h)
  set_target_properties(lumivo_local_ipc_tests PROPERTIES AUTOMOC ON)
  target_compile_features(lumivo_local_ipc_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_local_ipc_tests PRIVATE /utf-8)
  target_include_directories(lumivo_local_ipc_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_local_ipc_tests PRIVATE lumivo_base Qt6::Core Qt6::Network)
  add_executable(lumivo_ui_i18n_tests tests/unit/UiLanguageTests.cpp)
  target_compile_options(lumivo_ui_i18n_tests PRIVATE /utf-8)
  target_link_libraries(lumivo_ui_i18n_tests PRIVATE lumivo_ui_i18n)
  qt_add_resources(lumivo_ui_i18n_tests "lumivo_i18n_tests" PREFIX "/i18n" BASE "${CMAKE_CURRENT_SOURCE_DIR}/i18n" FILES i18n/catalog.json)
  if(LUMIVO_ENABLE_MOONLIGHT OR LUMIVO_ENABLE_REMOTEPLAY OR LUMIVO_ENABLE_XBOX)
    target_sources(lumivo_qml_bridge PRIVATE src/ui/StreamInputCapture.cpp include/lumivo/ui/StreamInputCapture.h)
  endif()
  if(LUMIVO_ENABLE_XBOX)
    add_library(lumivo_xbox_model STATIC src/ui/XboxModel.cpp include/lumivo/ui/XboxModel.h)
    set_target_properties(lumivo_xbox_model PROPERTIES AUTOMOC ON)
    target_compile_features(lumivo_xbox_model PUBLIC cxx_std_20)
    target_include_directories(lumivo_xbox_model PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include ${FFMPEG_INCLUDE_DIRS})
    target_compile_definitions(lumivo_xbox_model PUBLIC LUMIVO_ENABLE_XBOX=1 PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
    target_link_libraries(lumivo_xbox_model PUBLIC lumivo_xbox_protocol lumivo_base lumivo_ui_i18n Qt6::Core Qt6::Gui)
    target_link_libraries(lumivo_qml_bridge PUBLIC lumivo_xbox_model)
  endif()
  if(LUMIVO_ENABLE_MOONLIGHT)
    # The PC streaming model (hosts, pairing, apps, settings) is its own small library so it can be
    # tested against the mock host without the whole player.
    add_library(lumivo_moonlight_model STATIC src/ui/MoonlightModel.cpp include/lumivo/ui/MoonlightModel.h)
    set_target_properties(lumivo_moonlight_model PROPERTIES AUTOMOC ON)
    target_compile_features(lumivo_moonlight_model PUBLIC cxx_std_20)
    target_include_directories(lumivo_moonlight_model PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include ${FFMPEG_INCLUDE_DIRS})
    target_compile_definitions(lumivo_moonlight_model PUBLIC LUMIVO_ENABLE_MOONLIGHT=1 PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
    target_link_libraries(lumivo_moonlight_model PUBLIC lumivo_moonlight_protocol lumivo_base lumivo_ui_i18n Qt6::Core Qt6::Gui)
    target_link_libraries(lumivo_qml_bridge PUBLIC lumivo_moonlight_model)

    add_executable(lumivo_moonlight_model_tests tests/moonlight/ModelTests.cpp)
    target_compile_features(lumivo_moonlight_model_tests PRIVATE cxx_std_20)
    target_compile_definitions(lumivo_moonlight_model_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
    target_include_directories(lumivo_moonlight_model_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/tests/moonlight)
    target_link_libraries(lumivo_moonlight_model_tests PRIVATE lumivo_moonlight_model)
  endif()
  target_compile_features(lumivo_qml_bridge PRIVATE cxx_std_20)
  target_include_directories(lumivo_qml_bridge PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include ${CMAKE_CURRENT_SOURCE_DIR}/src ${FFMPEG_INCLUDE_DIRS}
    ${CMAKE_CURRENT_SOURCE_DIR}/apps/lumivo/ui)
  # Widgets is needed only for QFileDialog: the native file picker is the one
  # piece of the old shell worth keeping, and its own dialog is what users
  # expect from a desktop app. No QWidget UI is created.
  target_link_libraries(lumivo_qml_bridge PUBLIC lumivo_engine Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::Widgets Qt6::Network PRIVATE Qt6::GuiPrivate shell32 ole32 oleaut32 uiautomationcore iphlpapi ws2_32 ${FFMPEG_LIBRARIES})
  add_executable(lumivo_gamesub_host_tests tests/unit/GameSubSubtitlePolicyTests.cpp)
  target_compile_features(lumivo_gamesub_host_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_gamesub_host_tests PRIVATE /utf-8)
  target_include_directories(lumivo_gamesub_host_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  add_executable(lumivo_gamesub_paths_tests tests/unit/GameSubPathsTests.cpp)
  target_compile_features(lumivo_gamesub_paths_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_gamesub_paths_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  add_test(NAME lumivo_gamesub_paths COMMAND lumivo_gamesub_paths_tests "${CMAKE_CURRENT_BINARY_DIR}/gamesub-path-test")
  add_executable(lumivo_video_overlay_layout_tests tests/unit/VideoOverlayLayoutTests.cpp)
  target_compile_features(lumivo_video_overlay_layout_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_video_overlay_layout_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  add_test(NAME lumivo_video_overlay_layout COMMAND lumivo_video_overlay_layout_tests)
  add_executable(lumivo_playlist_tests tests/unit/PlaylistModelTests.cpp src/ui/PlaylistModel.cpp include/lumivo/ui/PlaylistModel.h)
  set_target_properties(lumivo_playlist_tests PROPERTIES AUTOMOC ON)
  target_compile_features(lumivo_playlist_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_playlist_tests PRIVATE /utf-8)
  target_include_directories(lumivo_playlist_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_playlist_tests PRIVATE Qt6::Core lumivo_base)
  find_package(Qt6 COMPONENTS Test)
  if(TARGET Qt6::Test)
    add_executable(lumivo_live_translation_tests tests/integration/LiveTranslationTests.cpp)
    target_compile_features(lumivo_live_translation_tests PRIVATE cxx_std_20)
    target_compile_options(lumivo_live_translation_tests PRIVATE /utf-8)
    target_link_libraries(lumivo_live_translation_tests PRIVATE lumivo_qml_bridge Qt6::Test)
    add_executable(lumivo_audio_volume_bridge_tests tests/integration/AudioVolumeBridgeTests.cpp)
    target_compile_features(lumivo_audio_volume_bridge_tests PRIVATE cxx_std_20)
    target_compile_options(lumivo_audio_volume_bridge_tests PRIVATE /utf-8)
    target_link_options(lumivo_audio_volume_bridge_tests PRIVATE /STACK:8388608)
    target_link_libraries(lumivo_audio_volume_bridge_tests PRIVATE lumivo_qml_bridge Qt6::Test)
    add_executable(lumivo_capture_query_bridge_tests tests/integration/CaptureQueryBridgeTests.cpp)
    target_compile_features(lumivo_capture_query_bridge_tests PRIVATE cxx_std_20)
    target_compile_options(lumivo_capture_query_bridge_tests PRIVATE /utf-8)
    target_link_options(lumivo_capture_query_bridge_tests PRIVATE /STACK:8388608)
    target_include_directories(lumivo_capture_query_bridge_tests PRIVATE ${FFMPEG_INCLUDE_DIRS} apps/lumivo/ui)
    target_link_libraries(lumivo_capture_query_bridge_tests PRIVATE lumivo_qml_bridge)
    if(LUMIVO_ENABLE_REMOTEPLAY)
      add_executable(lumivo_ps5_form_bridge_tests tests/integration/Ps5FormBridgeTests.cpp)
      target_compile_features(lumivo_ps5_form_bridge_tests PRIVATE cxx_std_20)
      target_compile_options(lumivo_ps5_form_bridge_tests PRIVATE /utf-8)
      target_link_options(lumivo_ps5_form_bridge_tests PRIVATE /STACK:8388608)
      target_include_directories(lumivo_ps5_form_bridge_tests PRIVATE ${FFMPEG_INCLUDE_DIRS} apps/lumivo/ui)
      target_link_libraries(lumivo_ps5_form_bridge_tests PRIVATE lumivo_qml_bridge)
    endif()
    add_executable(lumivo_record_multipass_pref_tests tests/integration/RecordMultipassPreferenceTests.cpp)
    target_compile_features(lumivo_record_multipass_pref_tests PRIVATE cxx_std_20)
    target_compile_options(lumivo_record_multipass_pref_tests PRIVATE /utf-8)
    target_link_options(lumivo_record_multipass_pref_tests PRIVATE /STACK:8388608)
    target_link_libraries(lumivo_record_multipass_pref_tests PRIVATE lumivo_qml_bridge Qt6::Test)
    add_executable(lumivo_qml_rife_availability_tests tests/integration/QmlRifeAvailabilityTests.cpp)
    target_compile_features(lumivo_qml_rife_availability_tests PRIVATE cxx_std_20)
    target_compile_options(lumivo_qml_rife_availability_tests PRIVATE /utf-8)
    target_link_options(lumivo_qml_rife_availability_tests PRIVATE /STACK:8388608)
    target_include_directories(lumivo_qml_rife_availability_tests PRIVATE ${FFMPEG_INCLUDE_DIRS} apps/lumivo/ui)
    target_link_libraries(lumivo_qml_rife_availability_tests PRIVATE lumivo_qml_bridge Qt6::Test)
    add_executable(lumivo_nr_lab_playback_tests tests/integration/NrLabPlaybackTests.cpp)
    target_compile_features(lumivo_nr_lab_playback_tests PRIVATE cxx_std_20)
    target_compile_options(lumivo_nr_lab_playback_tests PRIVATE /utf-8)
    target_link_options(lumivo_nr_lab_playback_tests PRIVATE /STACK:8388608)
    target_link_libraries(lumivo_nr_lab_playback_tests PRIVATE lumivo_qml_bridge)
    add_executable(lumivo_update_checker_tests tests/unit/UpdateCheckerTests.cpp)
    set_target_properties(lumivo_update_checker_tests PROPERTIES AUTOMOC ON)
    target_compile_options(lumivo_update_checker_tests PRIVATE /utf-8)
    target_link_libraries(lumivo_update_checker_tests PRIVATE lumivo_update_checker Qt6::Test)
    add_executable(lumivo_playlist_window_tests tests/qml/PlaylistWindowTests.cpp)
    target_compile_features(lumivo_playlist_window_tests PRIVATE cxx_std_20)
    target_compile_options(lumivo_playlist_window_tests PRIVATE /utf-8)
    target_include_directories(lumivo_playlist_window_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
    target_compile_definitions(lumivo_playlist_window_tests PRIVATE LUMIVO_QML_DIR="${CMAKE_CURRENT_SOURCE_DIR}/qml")
    target_link_libraries(lumivo_playlist_window_tests PRIVATE lumivo_qml_bridge Qt6::Test)
    # Enhancement hotkeys: bridge actions, persistence and the production shell.
    add_executable(lumivo_enhancement_hotkey_tests tests/integration/EnhancementHotkeyTests.cpp)
    target_compile_features(lumivo_enhancement_hotkey_tests PRIVATE cxx_std_20)
    target_compile_options(lumivo_enhancement_hotkey_tests PRIVATE /utf-8)
    target_link_options(lumivo_enhancement_hotkey_tests PRIVATE /STACK:8388608)
    target_include_directories(lumivo_enhancement_hotkey_tests PRIVATE ${FFMPEG_INCLUDE_DIRS} apps/lumivo/ui)
    target_compile_definitions(lumivo_enhancement_hotkey_tests PRIVATE LUMIVO_QML_DIR="${CMAKE_CURRENT_SOURCE_DIR}/qml")
    target_link_libraries(lumivo_enhancement_hotkey_tests PRIVATE lumivo_qml_bridge Qt6::Test)
  endif()
  # Wrap rules of the enhancement hotkeys: header-only, no Qt.
  add_executable(lumivo_hotkey_cycle_tests tests/unit/HotkeyCycleTests.cpp)
  target_compile_features(lumivo_hotkey_cycle_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_hotkey_cycle_tests PRIVATE /utf-8)
  # LUMIVO_DISPLAY_VERSION is the human-readable version the app reports; it is
  # the same value the resource file uses, so the UI cannot drift from it.
  target_compile_definitions(lumivo_qml_bridge PRIVATE LUMIVO_DISPLAY_VERSION="${LUMIVO_DISPLAY_VERSION}")
  # libass (ISC) + FreeType/FriBidi/HarfBuzz, static, for full ASS/SSA effect
  # subtitles. Local prebuilt tree only (vcpkg x64-windows-static-md); never in
  # source Git. Without it ASS tracks fall back to the built-in styled renderer.
  set(LUMIVO_LIBASS_ROOT "" CACHE PATH "libass static install prefix (include/ass/ass.h, lib/ass.lib)")
  if(LUMIVO_LIBASS_ROOT AND EXISTS "${LUMIVO_LIBASS_ROOT}/include/ass/ass.h")
    target_sources(lumivo_qml_bridge PRIVATE apps/lumivo/ui/AssSubtitleRenderer.cpp apps/lumivo/ui/AssSubtitleRenderer.h)
    set_source_files_properties(apps/lumivo/ui/AssSubtitleRenderer.cpp PROPERTIES COMPILE_OPTIONS /utf-8)
    target_include_directories(lumivo_qml_bridge PRIVATE "${LUMIVO_LIBASS_ROOT}/include")
    target_compile_definitions(lumivo_qml_bridge PRIVATE LUMIVO_HAS_LIBASS=1)
    foreach(lib ass harfbuzz fribidi freetype libpng16 zs bz2 brotlidec brotlicommon)
      target_link_libraries(lumivo_qml_bridge PRIVATE "${LUMIVO_LIBASS_ROOT}/lib/${lib}.lib")
    endforeach()
    target_link_libraries(lumivo_qml_bridge PRIVATE gdi32 dwrite)
    message(STATUS "libass: ${LUMIVO_LIBASS_ROOT}")
  else()
    message(STATUS "libass: not configured; ASS effects use the built-in styled renderer")
  endif()

  # The QML module is deployed as plain files next to the executable rather
  # than compiled into a resource: the qmldir-based module keeps the .qml
  # editable in a build tree, which matters while the interface is still being
  # worked on. A packaged release can switch to compiling them in.
  # WIN32: a GUI subsystem binary. Without it a console window follows the app
  # around, which is not what a player should look like. Diagnostics still reach
  # the log file through the logger.
  add_executable(lumivo_qml_ui WIN32 apps/lumivo-qml/main.cpp apps/lumivo-qml/ProfileInstance.cpp apps/lumivo-qml/GameSubSelfTest.cpp
    src/ui/QmlDataDirectory.cpp src/ui/QmlDiskCache.cpp)
  target_compile_definitions(lumivo_qml_ui PRIVATE LUMIVO_GAMESUB_SELFTEST_VERSION="${LUMIVO_DISPLAY_VERSION}")
  add_dependencies(lumivo_qml_ui lumivo_virtualcam_components)
  # The diagnostics dialog runs it from the program folder.
  add_dependencies(lumivo_qml_ui lumivo_frame_analyzer)
  if(LUMIVO_UPDATE_PUBLIC_KEY)
    add_dependencies(lumivo_qml_ui lumivo_portable_launcher lumivo_update_worker)
  endif()
  if(LUMIVO_UPDATE_TEST_PORT)
    target_compile_definitions(lumivo_qml_ui PRIVATE LUMIVO_PORTABLE_UPDATE_TEST=1)
  endif()
  if(LUMIVO_ENABLE_LIBDOVI)
    add_custom_target(lumivo_libdovi_runtime ALL
      COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${LUMIVO_LIBDOVI_RUNTIME}" "$<TARGET_FILE_DIR:lumivo_qml_ui>")
    add_dependencies(lumivo_qml_ui lumivo_libdovi_runtime)
  endif()
  # The QML copy is its own always-run step rather than a POST_BUILD of the link:
  # its two long E:/<non-ASCII project folder> paths on the link statement pushed that command past
  # CMake's response-file threshold, and link.exe reads response files in the
  # ANSI code page (the UTF-8 Qt library paths then fail to open).
  add_custom_target(lumivo_qml_files ALL
    COMMAND ${CMAKE_COMMAND} -E copy_directory ${CMAKE_CURRENT_SOURCE_DIR}/qml ${CMAKE_CURRENT_BINARY_DIR}/qml
    COMMENT "Copying QML")
  add_dependencies(lumivo_qml_ui lumivo_qml_files)
  # Interface translations (Settings → Interface language): one catalog, compiled in so a package
  # cannot ship without it. scripts/i18n/ builds it from the source strings.
  qt_add_resources(lumivo_qml_ui "lumivo_i18n" PREFIX "/i18n" BASE "${CMAKE_CURRENT_SOURCE_DIR}/i18n" FILES i18n/catalog.json)
  set(LUMIVO_VB_CABLE_PACKAGE "" CACHE FILEPATH "Original VB-Audio Pack46 ZIP to include for optional offline installation")
  if(LUMIVO_VB_CABLE_PACKAGE)
    file(SHA256 "${LUMIVO_VB_CABLE_PACKAGE}" lumivo_vb_cable_sha256)
    if(NOT lumivo_vb_cable_sha256 STREQUAL "bc44e8974191a5a2427d6c979e2dab08dbb09925f3f435dfa2f0ba3e45b6eb90")
      message(FATAL_ERROR "LUMIVO_VB_CABLE_PACKAGE must be the original VB-Audio Pack46 ZIP")
    endif()
    set_source_files_properties("${LUMIVO_VB_CABLE_PACKAGE}" PROPERTIES QT_RESOURCE_ALIAS "VBCABLE_Driver_Pack46.zip")
    qt_add_resources(lumivo_qml_ui "lumivo_optional_vb_cable" PREFIX "/optional-drivers"
      FILES "${LUMIVO_VB_CABLE_PACKAGE}" OPTIONS -no-compress)
  endif()
  target_compile_features(lumivo_qml_ui PRIVATE cxx_std_20)
  # Every thread without an explicit size (UI, engine, export worker) reserves the
  # image default. The 32-node EffectChain is 45 KB and the bridge, preset and
  # engine frames hold several (2026-10-18: bridge constructor 400 KB,
  # EngineController::run 385 KB), so 1 MB no longer leaves a safe margin.
  # Reserve only: pages are committed as they are touched.
  target_link_options(lumivo_qml_ui PRIVATE /STACK:8388608)
  # Qt6::CorePrivate only for QUnifiedTimer's slow mode behind --slow-animations.
  target_link_libraries(lumivo_qml_ui PRIVATE lumivo_qml_bridge lumivo_engine lumivo_startup_music Qt6::CorePrivate dbghelp ole32)

  add_executable(lumivo_qml_data_tests tests/unit/QmlDataDirectoryTests.cpp src/ui/QmlDataDirectory.cpp)
  add_executable(lumivo_capture_capability_tests tests/unit/CaptureCapabilityTests.cpp)
  add_executable(lumivo_dshow_format_discovery_tests tests/unit/DirectShowFormatDiscoveryTests.cpp)
  target_compile_features(lumivo_dshow_format_discovery_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_dshow_format_discovery_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_compile_options(lumivo_dshow_format_discovery_tests PRIVATE /utf-8)
  target_include_directories(lumivo_dshow_format_discovery_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_dshow_format_discovery_tests PRIVATE ole32 oleaut32 strmiids uuid)
  target_compile_features(lumivo_capture_capability_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_capture_capability_tests PRIVATE /utf-8)
  target_include_directories(lumivo_capture_capability_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  add_executable(lumivo_subtitle_cache_tests tests/integration/SubtitleCacheTests.cpp)
  target_compile_features(lumivo_subtitle_cache_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_subtitle_cache_tests PRIVATE /utf-8)
  target_link_libraries(lumivo_subtitle_cache_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_qml_data_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_qml_data_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  # The per-build QML disk cache folder (QmlDiskCache.h).
  add_executable(lumivo_qml_cache_tests tests/unit/QmlDiskCacheTests.cpp src/ui/QmlDiskCache.cpp)
  target_compile_features(lumivo_qml_cache_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_qml_cache_tests PRIVATE /utf-8)
  target_include_directories(lumivo_qml_cache_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_qml_cache_tests PRIVATE Qt6::Core)

  add_executable(lumivo_portable_cleanup_tests tests/unit/PortableCleanupTests.cpp src/ui/QmlDiskCache.cpp)
  target_compile_features(lumivo_portable_cleanup_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_portable_cleanup_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_portable_cleanup_tests PRIVATE UNICODE _UNICODE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_portable_cleanup_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_portable_cleanup_tests PRIVATE Qt6::Core)

  # G0.6: Theme easing curves read back through QML against the design's CSS curves.
  # Loads qml/ from the source tree; runs offscreen with the Qt bin directory on PATH.
  add_executable(lumivo_qml_easing_tests tests/qml/QmlEasingTests.cpp)
  target_compile_features(lumivo_qml_easing_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_qml_easing_tests PRIVATE LUMIVO_QML_DIR="${CMAKE_CURRENT_SOURCE_DIR}/qml")
  target_link_libraries(lumivo_qml_easing_tests PRIVATE Qt6::Gui Qt6::Qml Qt6::Quick)

  # G1.6: component smoke tests (Qt Quick Test), tests/qml/quick/tst_*.qml.
  find_package(Qt6 COMPONENTS QuickTest)
  if(TARGET Qt6::QuickTest)
    add_executable(lumivo_qml_quick_tests tests/qml/QuickSmokeTests.cpp)
    set_target_properties(lumivo_qml_quick_tests PROPERTIES AUTOMOC ON)
    target_compile_features(lumivo_qml_quick_tests PRIVATE cxx_std_20)
    target_compile_definitions(lumivo_qml_quick_tests PRIVATE
      LUMIVO_QML_DIR="${CMAKE_CURRENT_SOURCE_DIR}/qml"
      QUICK_TEST_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/quick")
    target_link_libraries(lumivo_qml_quick_tests PRIVATE Qt6::Qml Qt6::Quick Qt6::QuickTest)
  endif()
endif()

# Qt + D3D12 host probe (S3.0): answers whether Qt can host the native video
# swapchain window without costing present latency. Diagnostic only.
if(LUMIVO_BUILD_QT_PROBE AND Qt6_FOUND)
  add_executable(lumivo_qt_probe tools/qt_probe/main.cpp)
  target_compile_features(lumivo_qt_probe PRIVATE cxx_std_20)
  target_link_libraries(lumivo_qt_probe PRIVATE lumivo_engine Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::QuickControls2)
endif()

add_executable(lumivo_sr_reconstruction_tests tests/integration/SrReconstructionTests.cpp)
  target_compile_features(lumivo_sr_reconstruction_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_sr_reconstruction_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_compile_definitions(lumivo_sr_reconstruction_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN LUMIVO_PROJECT_ROOT="${CMAKE_CURRENT_SOURCE_DIR}")
  target_link_libraries(lumivo_sr_reconstruction_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_depth_response_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_depth_response_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_compile_definitions(lumivo_depth_response_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN LUMIVO_PROJECT_ROOT="${CMAKE_CURRENT_SOURCE_DIR}")
  target_link_libraries(lumivo_depth_response_tests PRIVATE lumivo_engine)
  add_executable(lumivo_bidirectional_flow_tests tests/integration/BidirectionalFlowTests.cpp)
  target_compile_features(lumivo_bidirectional_flow_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_bidirectional_flow_tests PRIVATE lumivo_pipeline lumivo_nvof)
  # sub-pixel flow refinement (FlowSubpixel.hlsl).
  add_executable(lumivo_flow_subpixel_tests tests/integration/FlowSubpixelTests.cpp)
  target_compile_features(lumivo_flow_subpixel_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_flow_subpixel_tests PRIVATE lumivo_pipeline)
  add_dependencies(lumivo_flow_subpixel_tests lumivo_shader_flow_subpixel lumivo_shader_nr_motion_median)
  target_compile_features(lumivo_motion_validation_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_motion_validation_tests PRIVATE lumivo_pipeline)
  add_executable(lumivo_repair_shader_tests tests/integration/RepairShaderTests.cpp)
  add_executable(lumivo_nr_downsample_encode_gpu_tests tests/integration/NrDownsampleEncodeGpuTests.cpp)
  target_compile_features(lumivo_nr_downsample_encode_gpu_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_nr_downsample_encode_gpu_tests PRIVATE lumivo_pipeline)
  add_executable(lumivo_nr_temporal_gpu_tests tests/integration/NrTemporalGpuTests.cpp)
  add_executable(lumivo_nr_correction_gpu_tests tests/integration/NrCorrectionGpuTests.cpp)
  target_compile_features(lumivo_nr_correction_gpu_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_correction_gpu_tests PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_correction_gpu_tests PRIVATE lumivo_pipeline)
  # Stage-4 defect-audit assertions: GPU-free checks on the architecture-spoof
  # scope and the Ampere re-label policy (see docs/NR_FG_OPTIMIZATION_PLAN_2026-09-29.md).
  # Stage-6 anti-flicker tier assertions (GPU-free: enum narrowing, flat/list
  # agreement, validation, chain-node carry).
  add_executable(lumivo_nr_antiflicker_tests tests/integration/NrAntiFlickerTests.cpp)
  target_compile_features(lumivo_nr_antiflicker_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_nr_antiflicker_tests PRIVATE lumivo_engine)
  # Stage-5 output-stabiliser acceptance (anti-flicker, default off).
  add_executable(lumivo_nr_hold_gpu_tests tests/integration/NrHoldGpuTests.cpp)
  target_compile_features(lumivo_nr_hold_gpu_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_nr_hold_gpu_tests PRIVATE lumivo_pipeline)
  # NR inference reuse: frame selection, Auto controller and settings (GPU-free),
  # and the reuse pass on real D3D12 dispatches.
  add_executable(lumivo_nr_reuse_tests tests/unit/NrReuseTests.cpp)
  target_compile_features(lumivo_nr_reuse_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_nr_reuse_tests PRIVATE lumivo_engine)
  add_executable(lumivo_nr_reuse_gpu_tests tests/integration/NrReuseGpuTests.cpp)
  target_compile_features(lumivo_nr_reuse_gpu_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_nr_reuse_gpu_tests PRIVATE lumivo_pipeline)
  add_executable(lumivo_nr_runtime_assertion_tests tests/integration/NrRuntimeAssertionTests.cpp)
  target_compile_features(lumivo_nr_runtime_assertion_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_nr_runtime_assertion_tests PRIVATE lumivo_pipeline)
  add_executable(lumivo_nr_video_quality_probe tests/integration/NrVideoQualityProbe.cpp)
  target_compile_features(lumivo_nr_video_quality_probe PRIVATE cxx_std_20)
  target_link_libraries(lumivo_nr_video_quality_probe PRIVATE lumivo_engine)
  # NR inference reuse against full inference on a real video (offline readbacks).
  add_executable(lumivo_nr_reuse_quality_probe tests/integration/NrReuseQualityProbe.cpp)
  target_compile_features(lumivo_nr_reuse_quality_probe PRIVATE cxx_std_20)
  target_link_libraries(lumivo_nr_reuse_quality_probe PRIVATE lumivo_engine)
  add_executable(lumivo_nr_dynamic_size_experiment tests/perf/NrDynamicSizeExperiment.cpp)
  target_compile_features(lumivo_nr_dynamic_size_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_dynamic_size_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_dynamic_size_experiment PRIVATE lumivo_ngx)

  add_executable(lumivo_nr_model_preset_experiment tests/perf/NrModelPresetExperiment.cpp)
  add_executable(lumivo_nr_model_weight_codec_tests EXCLUDE_FROM_ALL tests/integration/NrModelWeightCodecTests.cpp)
  target_compile_options(lumivo_nr_model_weight_codec_tests PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_model_weight_codec_tests PRIVATE lumivo_ngx)
  target_compile_features(lumivo_nr_model_preset_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_model_preset_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_model_preset_experiment PRIVATE lumivo_ngx)
  add_executable(lumivo_nr_concurrent_create_experiment tests/perf/NrConcurrentCreateExperiment.cpp)
  target_compile_features(lumivo_nr_concurrent_create_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_concurrent_create_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_concurrent_create_experiment PRIVATE lumivo_ngx)
  add_executable(lumivo_nr_rebuild_benchmark tests/perf/NrRebuildBenchmark.cpp)
  target_compile_features(lumivo_nr_rebuild_benchmark PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_rebuild_benchmark PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_rebuild_benchmark PRIVATE lumivo_engine)
  add_executable(lumivo_nr_static_input_experiment tests/perf/NrStaticInputExperiment.cpp)
  target_compile_features(lumivo_nr_static_input_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_static_input_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_static_input_experiment PRIVATE lumivo_engine bcrypt)
  add_executable(lumivo_duplicate_gpu_experiment tests/perf/DuplicateGpuExperiment.cpp)
  target_compile_features(lumivo_duplicate_gpu_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_duplicate_gpu_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_duplicate_gpu_experiment PRIVATE lumivo_engine d3dcompiler)
  add_executable(lumivo_nr_paused_residual_experiment tests/perf/NrPausedResidualExperiment.cpp)
  target_compile_features(lumivo_nr_paused_residual_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_paused_residual_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_paused_residual_experiment PRIVATE lumivo_engine bcrypt)
  add_executable(lumivo_paused_present_experiment tests/perf/PausedPresentExperiment.cpp)
  target_compile_features(lumivo_paused_present_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_paused_present_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_paused_present_experiment PRIVATE lumivo_engine)
  add_executable(lumivo_nr_gpu_competition_load tests/perf/NrGpuCompetitionLoad.cpp)
  target_compile_features(lumivo_nr_gpu_competition_load PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_gpu_competition_load PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_gpu_competition_load PRIVATE lumivo_engine)
  add_executable(lumivo_nr_recent_cache_experiment tests/perf/NrRecentCacheExperiment.cpp)
  add_executable(lumivo_nr_prewarm_experiment tests/perf/NrPrewarmExperiment.cpp)
  target_compile_features(lumivo_nr_prewarm_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_prewarm_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_prewarm_experiment PRIVATE lumivo_engine)
  add_executable(lumivo_ngx_compute_queue_experiment tests/perf/NgxComputeQueueExperiment.cpp)
  target_compile_features(lumivo_ngx_compute_queue_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_ngx_compute_queue_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_ngx_compute_queue_experiment PRIVATE lumivo_engine)
  add_executable(lumivo_nr_graph_queue_experiment tests/perf/NrGraphQueueExperiment.cpp)
  target_compile_features(lumivo_nr_graph_queue_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_graph_queue_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_graph_queue_experiment PRIVATE lumivo_engine)
  add_executable(lumivo_nr_mixed_resolution_experiment tests/perf/NrMixedResolutionExperiment.cpp)
  target_compile_features(lumivo_nr_mixed_resolution_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_mixed_resolution_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_mixed_resolution_experiment PRIVATE lumivo_engine)
  add_executable(lumivo_nr_auto_controller_tests tests/perf/AutoNrControllerTests.cpp)
  target_compile_features(lumivo_nr_auto_controller_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_nr_auto_controller_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  add_executable(lumivo_nr_auto_pool_experiment tests/perf/NrAutoPoolExperiment.cpp)
  target_compile_features(lumivo_nr_auto_pool_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_auto_pool_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_auto_pool_experiment PRIVATE lumivo_engine)
  add_executable(lumivo_nr_letterbox_experiment tests/perf/NrLetterboxExperiment.cpp)
  target_compile_features(lumivo_nr_letterbox_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_letterbox_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_letterbox_experiment PRIVATE lumivo_engine)
  add_executable(lumivo_nr_queue_migration_experiment tests/perf/NrQueueMigrationExperiment.cpp)
  target_compile_features(lumivo_nr_queue_migration_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_queue_migration_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_queue_migration_experiment PRIVATE lumivo_engine)
  add_executable(lumivo_nr_export_pipeline_experiment tests/perf/NrExportPipelineExperiment.cpp)
  target_compile_features(lumivo_nr_export_pipeline_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_export_pipeline_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_export_pipeline_experiment PRIVATE lumivo_engine)
  target_compile_features(lumivo_nr_recent_cache_experiment PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_recent_cache_experiment PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_recent_cache_experiment PRIVATE lumivo_engine bcrypt)
  add_executable(lumivo_nr_core_cache_contract_tests tests/perf/NrCoreCacheContractTests.cpp)
  target_compile_features(lumivo_nr_core_cache_contract_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_core_cache_contract_tests PRIVATE /utf-8)
  target_link_libraries(lumivo_nr_core_cache_contract_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_nr_temporal_gpu_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_nr_temporal_gpu_tests PRIVATE lumivo_pipeline)
  add_executable(lumivo_gpu_timing_tests tests/integration/GpuTimingTests.cpp)
  target_compile_features(lumivo_gpu_timing_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_gpu_timing_tests PRIVATE lumivo_pipeline)
  target_compile_features(lumivo_repair_shader_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_repair_shader_tests PRIVATE lumivo_pipeline)
  target_include_directories(lumivo_repair_fg_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
  target_compile_features(lumivo_repair_fg_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_repair_fg_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN LUMIVO_PROJECT_ROOT="${CMAKE_CURRENT_SOURCE_DIR}")
  target_link_libraries(lumivo_repair_fg_tests PRIVATE lumivo_pipeline lumivo_sinks lumivo_nvof)

  # Headless quality-core runner (Playbook R3.3): the phase5 gate's quality
  add_library(lumivo_engine STATIC src/engine/EngineController.cpp src/engine/EngineWatchdog.cpp src/engine/CaptureDriverWorker.cpp src/engine/PreviewGpuSession.cpp src/engine/CaptureGraphPreparation.cpp src/engine/EngineControllerImage.cpp src/engine/PosterFrame.cpp src/engine/EffectChain.cpp src/engine/PresetLibrary.cpp src/ui/PlayerUiFacade.cpp src/engine/TiledImageProcessor.cpp src/engine/PresetStore.cpp src/engine/VideoPresenter.cpp src/engine/DisplayStateService.cpp src/engine/VideoExportJob.cpp src/engine/ExportStreams.cpp src/engine/ExportQueue.cpp src/engine/ExportJobManager.cpp src/engine/Subtitles.cpp src/engine/FgCompatibilityProbe.cpp src/engine/LiveRecorder.cpp src/engine/LiveScreenshot.cpp src/engine/ReplayBuffer.cpp)
  target_sources(lumivo_pipeline PRIVATE src/guidance/AmdOpticalFlow.cpp
    src/guidance/GpuDisOpticalFlow.cpp third_party/gpu-dis/src/gpu/native_strict_dis_provider.cpp)
  target_include_directories(lumivo_pipeline PRIVATE third_party/gpu-dis/src/gpu)
  include(cmake/LumivoGpuDis.cmake)
  lumivo_add_compute_shader(lumivo_shader_gpu_dis_luma GpuDisLuma)
  lumivo_add_compute_shader(lumivo_shader_gpu_dis_validate GpuDisValidate)
  add_dependencies(lumivo_pipeline lumivo_shader_gpu_dis lumivo_shader_gpu_dis_luma lumivo_shader_gpu_dis_validate)
  if(EXISTS "${LUMIVO_FIDELITYFX_ROOT}/bin/ffx_sdk/ffx_opticalflow_x64.lib")
    target_compile_definitions(lumivo_pipeline PRIVATE LUMIVO_HAS_AMD_OF=1)
    target_include_directories(lumivo_pipeline PRIVATE "${LUMIVO_FIDELITYFX_ROOT}/include")
    target_link_libraries(lumivo_pipeline PRIVATE
      "${LUMIVO_FIDELITYFX_ROOT}/bin/ffx_sdk/ffx_opticalflow_x64.lib"
      "${LUMIVO_FIDELITYFX_ROOT}/bin/ffx_sdk/ffx_backend_dx12_x64.lib")
  endif()
  target_compile_features(lumivo_engine PUBLIC cxx_std_20)
  target_sources(lumivo_engine PRIVATE src/engine/NrLabRecipe.cpp)
  target_sources(lumivo_engine PRIVATE src/engine/GpuOverlayPass.cpp)
  target_sources(lumivo_engine PRIVATE src/engine/VirtualCamera.cpp src/virtualcam/CameraRegistration.cpp)
  target_link_libraries(lumivo_engine PUBLIC lumivo_virtualcam_transport advapi32)
  # On-screen text for live translation: OCR reading logic (portable, ported from
  # VI Translator, MIT) and the Windows OCR reader of the presented picture.
  target_sources(lumivo_engine PRIVATE src/engine/ScreenText.cpp src/engine/ScreenTextCapture.cpp)
  target_link_libraries(lumivo_engine PRIVATE windowsapp)
  add_dependencies(lumivo_engine lumivo_shader_virtual_camera_nv12)
  target_compile_options(lumivo_engine PRIVATE /utf-8)
  target_compile_definitions(lumivo_engine PUBLIC LUMIVO_PROJECT_ROOT="${CMAKE_CURRENT_SOURCE_DIR}" LUMIVO_SHADER_DIR="${CMAKE_BINARY_DIR}/shaders")
  target_link_libraries(lumivo_engine PUBLIC lumivo_pipeline lumivo_sources lumivo_sinks lumivo_ngx lumivo_nvof)
  target_sources(lumivo_engine PRIVATE src/engine/ConsoleAimReadback.cpp)
  add_executable(lumivo_vfg_export_probe tests/integration/VfgExportProbe.cpp)
  target_compile_features(lumivo_vfg_export_probe PRIVATE cxx_std_20)
  target_compile_options(lumivo_vfg_export_probe PRIVATE /utf-8)
  target_link_libraries(lumivo_vfg_export_probe PRIVATE lumivo_engine)
  add_executable(lumivo_video_ai_export_probe tests/integration/VideoAiExportProbe.cpp)
  target_compile_features(lumivo_video_ai_export_probe PRIVATE cxx_std_20)
  target_compile_options(lumivo_video_ai_export_probe PRIVATE /utf-8)
  target_link_libraries(lumivo_video_ai_export_probe PRIVATE lumivo_engine)
  add_executable(lumivo_preset_library_tests tests/unit/PresetLibraryTests.cpp src/engine/PresetLibrary.cpp src/engine/EffectChain.cpp)
target_link_options(lumivo_preset_library_tests PRIVATE /STACK:33554432) # Preset apply recurses over 21 KB ChainConfiguration frames; the default 1 MB stack is too close to the edge.
add_executable(lumivo_hdr_tuning_tests tests/unit/HdrOutputTuningTests.cpp src/engine/PresetLibrary.cpp src/engine/EffectChain.cpp)
target_compile_features(lumivo_hdr_tuning_tests PRIVATE cxx_std_20)
target_include_directories(lumivo_hdr_tuning_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
# lumivo_base carries /utf-8 and NOMINMAX (PresetLibrary.cpp has Chinese literals and uses std::max).
target_link_libraries(lumivo_hdr_tuning_tests PRIVATE lumivo_base)
target_link_options(lumivo_hdr_tuning_tests PRIVATE /STACK:33554432)
  target_compile_features(lumivo_preset_library_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_preset_library_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_preset_library_tests PRIVATE lumivo_base)
  add_executable(lumivo_anr_settings_tests tests/unit/AnrSettingsTests.cpp src/engine/PresetLibrary.cpp src/engine/PresetStore.cpp src/engine/EffectChain.cpp)
  target_compile_features(lumivo_anr_settings_tests PRIVATE cxx_std_20)
  target_link_libraries(lumivo_anr_settings_tests PRIVATE lumivo_base)
  target_compile_options(lumivo_anr_settings_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_anr_settings_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  add_executable(lumivo_vfg_settings_tests tests/unit/VfgSettingsTests.cpp src/engine/PresetLibrary.cpp src/engine/PresetStore.cpp src/engine/EffectChain.cpp)
  target_compile_features(lumivo_vfg_settings_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_vfg_settings_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_vfg_settings_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_vfg_settings_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_vfg_settings_tests PRIVATE lumivo_base)
  add_executable(lumivo_video_ai_settings_tests tests/unit/VideoAiSettingsTests.cpp src/engine/PresetLibrary.cpp src/engine/PresetStore.cpp src/engine/EffectChain.cpp)
  target_compile_features(lumivo_video_ai_settings_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_video_ai_settings_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_video_ai_settings_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_video_ai_settings_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_video_ai_settings_tests PRIVATE lumivo_base)
  target_link_options(lumivo_video_ai_settings_tests PRIVATE /STACK:33554432)
  add_executable(lumivo_effect_availability_tests tests/unit/EffectAvailabilityTests.cpp)
  target_compile_features(lumivo_effect_availability_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_effect_availability_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)

  # FSR SR provider version parsing/match/ranking: header-only and pure std, so it
  # needs neither FFX nor the engine.
  add_executable(lumivo_ffx_version_select_tests tests/unit/FfxVersionSelectTests.cpp)
  target_compile_features(lumivo_ffx_version_select_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_ffx_version_select_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  add_test(NAME lumivo_ffx_version_select_tests COMMAND lumivo_ffx_version_select_tests)

  add_executable(lumivo_effect_chain_tests tests/unit/EffectChainTests.cpp src/engine/EffectChain.cpp)
  target_compile_features(lumivo_effect_chain_tests PRIVATE cxx_std_20)
  target_include_directories(lumivo_effect_chain_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_effect_chain_tests PRIVATE lumivo_base)
  # Large independent settings/descriptor fixtures, like the preset contracts.
  target_link_options(lumivo_effect_chain_tests PRIVATE /STACK:33554432)
  add_executable(lumivo_nr_export_size_tests tests/integration/NrExportSizeTests.cpp)
  target_compile_features(lumivo_nr_export_size_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_nr_export_size_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_nr_export_size_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_link_options(lumivo_nr_export_size_tests PRIVATE /STACK:33554432)
  target_link_libraries(lumivo_nr_export_size_tests PRIVATE lumivo_engine)

  add_executable(lumivo_repair_preset_tests tests/unit/RepairPresetTests.cpp src/engine/PresetStore.cpp)
  # CPU bake of the colour grade: no GPU, no engine link - the tables the ingest
  # shader reads are pure maths and must be verifiable without a device.
  add_executable(lumivo_color_grade_tests tests/unit/ColorGradeTableTests.cpp)
  target_compile_features(lumivo_color_grade_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_color_grade_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_color_grade_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_color_grade_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_color_grade_tests PRIVATE lumivo_pipeline)
  # GPU contract for the v4 colour chain: identity when off/neutral, exposure,
  # curve, saturation and hue, all through a real graph and its ingest pass.
  add_executable(lumivo_color_grade_gpu_tests tests/integration/ColorGradeGpuTests.cpp src/engine/EffectChain.cpp)
  target_compile_features(lumivo_color_grade_gpu_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_color_grade_gpu_tests PRIVATE /utf-8 /WX-)
  target_compile_definitions(lumivo_color_grade_gpu_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_color_grade_gpu_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include ${FFMPEG_INCLUDE_DIRS})
  target_link_libraries(lumivo_color_grade_gpu_tests PRIVATE lumivo_pipeline lumivo_sinks)
  # Byte-exact regression for the effect insertion slots (colour today, more
  # effects later): one frame per configuration through the real graph, printed
  # as SHA-256 so a build from before a change can be compared with one after it.
  add_executable(lumivo_effect_slot_regression_tests tests/integration/EffectSlotRegressionTests.cpp)
  # GPU quality / HDR / temporal / slot / tiled / timing checks of the anti-aliasing effect (#53).
  add_executable(lumivo_anti_alias_gpu_tests tests/integration/AntiAliasGpuTests.cpp)
  target_compile_features(lumivo_anti_alias_gpu_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_anti_alias_gpu_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_anti_alias_gpu_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_anti_alias_gpu_tests PRIVATE lumivo_engine)
  # Beauty node: face detector, passes and their tests.
  include(cmake/LumivoBeauty.cmake)
  target_compile_features(lumivo_effect_slot_regression_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_effect_slot_regression_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_effect_slot_regression_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_effect_slot_regression_tests PRIVATE lumivo_engine)
  # Adobe .cube parsing + the runtime LUT store (CPU only).
  add_executable(lumivo_color_lut_tests tests/unit/ColorLutTests.cpp src/engine/ColorLut.cpp)
  target_compile_features(lumivo_color_lut_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_color_lut_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_color_lut_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_color_lut_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_color_lut_tests PRIVATE lumivo_base bcrypt)
  # Named colour looks + .vpcolor export/import (CPU only).
  add_executable(lumivo_color_look_tests tests/unit/ColorLookTests.cpp src/engine/ColorLookStore.cpp)
  target_compile_features(lumivo_color_look_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_color_look_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_color_look_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_color_look_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_color_look_tests PRIVATE lumivo_base)
  target_compile_features(lumivo_repair_preset_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_repair_preset_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_repair_preset_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_repair_preset_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  add_executable(lumivo_replay_buffer_tests tests/unit/ReplayBufferTests.cpp src/engine/ReplayBuffer.cpp src/sink/RecordingAudioTap.cpp)
  add_executable(lumivo_virtualcam_gpu_tests tests/integration/VirtualCameraGpuTests.cpp)
  target_compile_features(lumivo_virtualcam_gpu_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_virtualcam_gpu_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_virtualcam_gpu_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_virtualcam_gpu_tests PRIVATE lumivo_engine)

  add_executable(lumivo_record_overlay_gpu_tests tests/integration/RecordOverlayGpuTests.cpp)
  target_compile_features(lumivo_record_overlay_gpu_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_record_overlay_gpu_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_record_overlay_gpu_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_include_directories(lumivo_record_overlay_gpu_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_record_overlay_gpu_tests PRIVATE lumivo_pipeline lumivo_gfx)
  add_dependencies(lumivo_record_overlay_gpu_tests lumivo_shader_record_hud)
  target_compile_features(lumivo_replay_buffer_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_replay_buffer_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_replay_buffer_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_replay_buffer_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  add_executable(lumivo_ui_contract_tests tests/unit/UiContractTests.cpp src/engine/PresetStore.cpp)
  target_compile_features(lumivo_ui_contract_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_ui_contract_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_ui_contract_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_include_directories(lumivo_ui_contract_tests PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_ui_contract_tests PRIVATE advapi32)
  add_executable(lumivo_popup_selector_tests tests/integration/PopupSelectorTests.cpp)
  add_executable(lumivo_subtitle_panel_tests tests/integration/SubtitlePanelTests.cpp)
  add_executable(lumivo_subtitle_overlay_tests tests/integration/SubtitleOverlayTests.cpp)
  target_compile_features(lumivo_subtitle_overlay_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_subtitle_overlay_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_subtitle_overlay_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_link_libraries(lumivo_subtitle_overlay_tests PRIVATE lumivo_engine gdiplus comctl32)
  target_compile_features(lumivo_subtitle_panel_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_subtitle_panel_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_subtitle_panel_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_link_libraries(lumivo_subtitle_panel_tests PRIVATE lumivo_base comctl32)
  target_compile_features(lumivo_popup_selector_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_popup_selector_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_popup_selector_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN UNICODE _UNICODE)
  target_link_libraries(lumivo_popup_selector_tests PRIVATE lumivo_base comctl32)
  add_dependencies(lumivo_engine lumivo_shader_adaptive_blit lumivo_shader_adaptive_motion
    lumivo_shader_hdr_video_sr lumivo_shader_present_motion lumivo_shader_present_blit lumivo_shader_hdr_coverage lumivo_shader_fullscreen_frame_stats lumivo_shader_overlay_composite)
  add_dependencies(lumivo_engine lumivo_shader_console_aim_luma)
  add_executable(lumivo_hdr_color_tests tests/integration/HdrColorTests.cpp)
  add_executable(lumivo_hdr_output_tuning_gpu_tests tests/integration/HdrOutputTuningGpuTests.cpp)
  target_compile_features(lumivo_hdr_output_tuning_gpu_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_hdr_output_tuning_gpu_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_hdr_output_tuning_gpu_tests PRIVATE lumivo_engine)
  add_executable(lumivo_cpu_yuv_upload_tests tests/integration/CpuYuvUploadTests.cpp)
  target_compile_features(lumivo_cpu_yuv_upload_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_cpu_yuv_upload_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_cpu_yuv_upload_tests PRIVATE lumivo_engine)
  add_executable(lumivo_multichannel_tests tests/integration/MultichannelTests.cpp)
  target_compile_features(lumivo_multichannel_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_multichannel_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_multichannel_tests PRIVATE lumivo_engine)
  add_executable(lumivo_hdr_enhancement_tests tests/integration/HdrEnhancementTests.cpp)
  add_executable(lumivo_video_hdr_tests tests/integration/VideoHdrTests.cpp)
  target_compile_features(lumivo_video_hdr_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_video_hdr_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_video_hdr_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_hdr_enhancement_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_hdr_enhancement_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_hdr_enhancement_tests PRIVATE lumivo_engine)
  add_executable(lumivo_source_fidelity_tests tests/integration/SourceFidelityTests.cpp)
  add_executable(lumivo_file_safety_tests tests/integration/FileSafetyTests.cpp)
  target_compile_features(lumivo_file_safety_tests PRIVATE cxx_std_20)
  target_compile_options(lumivo_file_safety_tests PRIVATE /utf-8)
  target_compile_definitions(lumivo_file_safety_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_file_safety_tests PRIVATE lumivo_engine)
  target_compile_features(lumivo_source_fidelity_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_source_fidelity_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_source_fidelity_tests PRIVATE lumivo_engine)
  add_executable(lumivo_hw_import_image_tests tests/integration/HardwareImportImageTests.cpp)
  target_compile_features(lumivo_hw_import_image_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_hw_import_image_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_hw_import_image_tests PRIVATE lumivo_engine)
  # Headless export harness: verifies the frame-timestamp policy (tail snap,
  # dropped-sample gap fill, hard refusal) without the GUI.
  add_executable(lumivo_export_probe tools/export_probe/main.cpp)
  target_compile_features(lumivo_export_probe PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_export_probe PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_export_probe PRIVATE lumivo_engine)
  target_compile_features(lumivo_hdr_color_tests PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_hdr_color_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_link_libraries(lumivo_hdr_color_tests PRIVATE lumivo_engine)
  if(LUMIVO_ENABLE_REMOTEPLAY)
    add_executable(lumivo_ps5_hw_image_tests tests/integration/Ps5HardwareImageTests.cpp)
    add_executable(lumivo_ps5_quality_tests tests/integration/Ps5SourceQualityTests.cpp)
    target_compile_features(lumivo_ps5_quality_tests PRIVATE cxx_std_20)
    target_compile_definitions(lumivo_ps5_quality_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
    target_link_libraries(lumivo_ps5_quality_tests PRIVATE lumivo_engine)
    target_compile_features(lumivo_ps5_hw_image_tests PRIVATE cxx_std_20)
    target_compile_definitions(lumivo_ps5_hw_image_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
    target_link_libraries(lumivo_ps5_hw_image_tests PRIVATE lumivo_engine)
    find_package(SDL3 3.4.14 EXACT CONFIG REQUIRED)
    add_executable(lumivo_remoteplay_source_tests tests/remoteplay/SourceTests.cpp)
    target_compile_features(lumivo_remoteplay_source_tests PRIVATE cxx_std_20)
    target_compile_options(lumivo_remoteplay_source_tests PRIVATE /utf-8)
    target_compile_definitions(lumivo_remoteplay_source_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
    target_include_directories(lumivo_remoteplay_source_tests PRIVATE ${FFMPEG_INCLUDE_DIRS})
    target_link_libraries(lumivo_remoteplay_source_tests PRIVATE lumivo_sources lumivo_gfx ${FFMPEG_LIBRARIES})
    add_executable(lumivo_remoteplay_boundary_tests tests/remoteplay/ProductBoundaryTests.cpp src/remoteplay/ControllerInput.cpp)
    target_compile_features(lumivo_remoteplay_boundary_tests PRIVATE cxx_std_20)
    target_link_libraries(lumivo_remoteplay_boundary_tests PRIVATE lumivo_sources SDL3::SDL3)
    add_executable(lumivo_remoteplay_trigger_filter_tests tests/remoteplay/TriggerFilterTests.cpp)
    target_compile_features(lumivo_remoteplay_trigger_filter_tests PRIVATE cxx_std_20)
    target_include_directories(lumivo_remoteplay_trigger_filter_tests PRIVATE include)
    add_executable(lumivo_gamepad_button_map_tests tests/remoteplay/GamepadButtonMapTests.cpp)
    target_compile_features(lumivo_gamepad_button_map_tests PRIVATE cxx_std_20)
    target_include_directories(lumivo_gamepad_button_map_tests PRIVATE include)
    add_test(NAME lumivo_gamepad_button_map_tests COMMAND lumivo_gamepad_button_map_tests)
    add_executable(lumivo_gyro_to_stick_tests tests/remoteplay/GyroToStickTests.cpp)
    target_compile_features(lumivo_gyro_to_stick_tests PRIVATE cxx_std_20)
    target_include_directories(lumivo_gyro_to_stick_tests PRIVATE include)
    add_test(NAME lumivo_gyro_to_stick_tests COMMAND lumivo_gyro_to_stick_tests)
    add_executable(lumivo_remoteplay_profile_tests tests/remoteplay/ProfileStoreTests.cpp)
    target_compile_features(lumivo_remoteplay_profile_tests PRIVATE cxx_std_20)
    target_compile_definitions(lumivo_remoteplay_profile_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
    target_link_libraries(lumivo_remoteplay_profile_tests PRIVATE lumivo_remoteplay_chiaki lumivo_base)
  endif()
  if(TARGET lumivo_qml_bridge AND (LUMIVO_ENABLE_REMOTEPLAY OR LUMIVO_ENABLE_XBOX))
    if(NOT TARGET SDL3::SDL3-static)
      find_package(SDL3 3.4.14 EXACT CONFIG REQUIRED)
    endif()
    # Keep the system library pragmas in QmlPlayerBridge_p.h so MSVC does
    # not put Unicode Qt paths in a response file.
    target_sources(lumivo_qml_bridge PRIVATE src/remoteplay/ControllerInput.cpp)
    target_link_libraries(lumivo_qml_bridge PUBLIC $<TARGET_LINKER_FILE:SDL3::SDL3-static>)
    target_link_libraries(lumivo_qml_bridge PRIVATE SDL3::Headers)
    if(LUMIVO_ENABLE_REMOTEPLAY)
      target_link_libraries(lumivo_qml_bridge PUBLIC lumivo_psn_service)
    endif()
  endif()

  # matrix executes through the shared product libraries only.
  add_executable(lumivo_quality_probe
    tools/quality_probe/main.cpp
    tools/nr_harness/harness_util.cpp
  )
  lumivo_apply_warnings(lumivo_quality_probe)
  target_compile_options(lumivo_quality_probe PRIVATE /WX-)
  target_compile_features(lumivo_quality_probe PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_quality_probe PRIVATE
    UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX
    LUMIVO_SHADER_DIR="${CMAKE_BINARY_DIR}/shaders")
  target_include_directories(lumivo_quality_probe PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_quality_probe PRIVATE
    lumivo_pipeline lumivo_sources lumivo_media lumivo_ngx lumivo_nvof lumivo_sinks
    ${FFMPEG_LIBRARIES} psapi dxgi shell32)
  add_dependencies(lumivo_quality_probe
    lumivo_shader_yuv_to_rgb lumivo_shader_parity_encode
    lumivo_shader_parity_decode lumivo_shader_scale_blit lumivo_shader_smart_sr_reduce lumivo_shader_smart_sr_probe_reduce lumivo_shader_smart_sr_probe_residual
    lumivo_shader_nv12_upload lumivo_shader_nvof_densify)

  # UI migration guard: per-frame output hashes for fixed stage configurations.
  add_executable(lumivo_chain_hash_probe tools/chain_hash_probe/main.cpp)
  target_compile_features(lumivo_chain_hash_probe PRIVATE cxx_std_20)
  target_compile_options(lumivo_chain_hash_probe PRIVATE /WX-)
  target_compile_definitions(lumivo_chain_hash_probe PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_include_directories(lumivo_chain_hash_probe PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
  target_link_libraries(lumivo_chain_hash_probe PRIVATE
    lumivo_pipeline lumivo_sources lumivo_media lumivo_ngx lumivo_nvof lumivo_sinks
    ${FFMPEG_LIBRARIES} dxgi shell32)
  add_dependencies(lumivo_chain_hash_probe lumivo_quality_probe)

  # Headless Remote Play probe: drives the product session stack with a saved
  # profile so codec/bitrate variants can be compared without the GUI.
  if(LUMIVO_ENABLE_REMOTEPLAY)
    add_executable(lumivo_remoteplay_probe tools/remoteplay_probe/main.cpp)
    target_compile_features(lumivo_remoteplay_probe PRIVATE cxx_std_20)
    target_compile_options(lumivo_remoteplay_probe PRIVATE /WX-)
    target_compile_definitions(lumivo_remoteplay_probe PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
    target_include_directories(lumivo_remoteplay_probe PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)
    target_link_libraries(lumivo_remoteplay_probe PRIVATE lumivo_sources lumivo_gfx ${FFMPEG_LIBRARIES})
  endif()

  # Phase 6 realtime engine probe: decode -> SR -> NR -> NVOF -> DLSSG -> present.
  if(LUMIVO_ENABLE_EXPERIMENTAL_DLSSNR AND EXISTS "${LUMIVO_NVOF_SDK_ROOT}/NvOFInterface/nvOpticalFlowCommon.h")
    add_executable(lumivo_player_probe
      tools/player_probe/main.cpp
      tools/nr_harness/harness_util.cpp
    )
    lumivo_apply_warnings(lumivo_player_probe)
    target_compile_options(lumivo_player_probe PRIVATE /WX-)
    target_compile_features(lumivo_player_probe PRIVATE cxx_std_20)
    target_compile_definitions(lumivo_player_probe PRIVATE
      UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX
      LUMIVO_SHADER_DIR="${CMAKE_BINARY_DIR}/shaders")
    target_link_libraries(lumivo_player_probe PRIVATE
      lumivo_media lumivo_gfx lumivo_ngx lumivo_nvof lumivo_parity lumivo_sinks lumivo_pipeline
      ${FFMPEG_LIBRARIES} psapi ole32 mmdevapi avrt)
    add_dependencies(lumivo_player_probe
      lumivo_shader_yuv_to_rgb lumivo_shader_parity_encode
      lumivo_shader_parity_decode lumivo_shader_scale_blit lumivo_shader_smart_sr_reduce lumivo_shader_smart_sr_probe_reduce lumivo_shader_smart_sr_probe_residual lumivo_shader_nv12_upload
      lumivo_shader_present_blit lumivo_shader_nvof_densify)
  endif()
endif()

# Clip generator: links the openh264-enabled toolchain FFmpeg ONLY.
if(LUMIVO_CLIP_TOOLS_ROOT AND EXISTS "${LUMIVO_CLIP_TOOLS_ROOT}/include/libavcodec/avcodec.h")
  add_executable(lumivo_clip_gen tools/clip_generator/main.cpp)
  lumivo_apply_warnings(lumivo_clip_gen)
  target_compile_options(lumivo_clip_gen PRIVATE /WX-)
  target_compile_features(lumivo_clip_gen PRIVATE cxx_std_20)
  target_compile_definitions(lumivo_clip_gen PRIVATE
    UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
  target_include_directories(lumivo_clip_gen PRIVATE "${LUMIVO_CLIP_TOOLS_ROOT}/include")
  target_link_directories(lumivo_clip_gen PRIVATE "${LUMIVO_CLIP_TOOLS_ROOT}/lib")
  target_link_libraries(lumivo_clip_gen PRIVATE
    lumivo_base
    "${LUMIVO_CLIP_TOOLS_ROOT}/lib/avcodec.lib"
    "${LUMIVO_CLIP_TOOLS_ROOT}/lib/avformat.lib"
    "${LUMIVO_CLIP_TOOLS_ROOT}/lib/avutil.lib")
endif()

# Layered child subtitle windows require a modern-Windows compatibility manifest.
if(TARGET lumivo_qml_ui)
  set(LUMIVO_RESOURCE_DESCRIPTION "Lumivo Video Player")
  set(LUMIVO_RESOURCE_INTERNAL_NAME "lumivo_qml_ui")
  set(LUMIVO_RESOURCE_FILENAME "lumivo_qml_ui.exe")
  configure_file(apps/lumivo/version.rc.in ${CMAKE_CURRENT_BINARY_DIR}/lumivo-qml-version.rc @ONLY)
  target_sources(lumivo_qml_ui PRIVATE ${CMAKE_CURRENT_BINARY_DIR}/lumivo-qml-version.rc)
  set(LUMIVO_RESOURCE_DESCRIPTION "Lumivo Launcher")
  set(LUMIVO_RESOURCE_INTERNAL_NAME "Lumivo")
  set(LUMIVO_RESOURCE_FILENAME "Lumivo.exe")
  configure_file(apps/lumivo/version.rc.in ${CMAKE_CURRENT_BINARY_DIR}/lumivo-portable-version.rc @ONLY)
  target_sources(lumivo_portable_launcher PRIVATE ${CMAKE_CURRENT_BINARY_DIR}/lumivo-portable-version.rc)
  set(LUMIVO_RESOURCE_DESCRIPTION "Lumivo Update Worker")
  set(LUMIVO_RESOURCE_INTERNAL_NAME "lumivo_update_worker")
  set(LUMIVO_RESOURCE_FILENAME "lumivo_update_worker.exe")
  configure_file(apps/lumivo/version.rc.in ${CMAKE_CURRENT_BINARY_DIR}/lumivo-updater-version.rc @ONLY)
  target_sources(lumivo_update_worker PRIVATE ${CMAKE_CURRENT_BINARY_DIR}/lumivo-updater-version.rc)
endif()
configure_file(apps/lumivo/resource.h ${CMAKE_CURRENT_BINARY_DIR}/lumivo-resource.h COPYONLY)
configure_file(assets/lumivo.ico ${CMAKE_CURRENT_BINARY_DIR}/lumivo.ico COPYONLY)
if(TARGET lumivo_qml_ui)
  set_source_files_properties(
    ${CMAKE_CURRENT_BINARY_DIR}/lumivo-qml-version.rc
    ${CMAKE_CURRENT_BINARY_DIR}/lumivo-portable-version.rc
    ${CMAKE_CURRENT_BINARY_DIR}/lumivo-updater-version.rc
    PROPERTIES
    OBJECT_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/assets/lumivo.ico;${CMAKE_CURRENT_SOURCE_DIR}/apps/lumivo/resource.h")
endif()
# P4-c: the QML front end hosts the same layered child subtitle window.
if(TARGET lumivo_qml_ui)
  # Copied next to the link step and named relatively: a short link line keeps
  # link.exe off the (ANSI-decoded) response file.
  configure_file(apps/lumivo/lumivo.manifest ${CMAKE_CURRENT_BINARY_DIR}/lumivo-qml.manifest COPYONLY)
  target_link_options(lumivo_qml_ui PRIVATE "/MANIFESTUAC:NO" "/MANIFESTINPUT:lumivo-qml.manifest")
  target_link_options(lumivo_portable_launcher PRIVATE "/MANIFESTUAC:NO" "/MANIFESTINPUT:lumivo-qml.manifest")
  target_link_options(lumivo_update_worker PRIVATE "/MANIFESTUAC:NO" "/MANIFESTINPUT:lumivo-qml.manifest")
endif()
# Integration tests that run EngineController need the product's 8 MiB stack:
# its run() frame alone is ~850 KiB (2.2.3), so with the 1 MiB default these
# processes overflow the stack at start-up (0xC00000FD) before testing anything.
foreach(engine_test lumivo_audio_track_output_tests lumivo_capture_latency_tests lumivo_fg_admission_tests
        lumivo_fg_settings_tests lumivo_fg_sustained_tests lumivo_file_safety_tests lumivo_network_buffer_tests
        lumivo_network_interlace_tests lumivo_nr_runtime_switch_tests lumivo_player_tracks_tests
        lumivo_playlist_window_tests lumivo_presentation_pacing_tests lumivo_scheduling_chain_tests
        lumivo_screen_capture_tests lumivo_screenshot_combination_tests)
  if(TARGET ${engine_test})
    target_link_options(${engine_test} PRIVATE /STACK:8388608)
  endif()
endforeach()
