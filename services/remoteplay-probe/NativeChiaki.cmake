add_executable(lumivo_remoteplay_native_probe "${CMAKE_CURRENT_LIST_DIR}/native_main.cpp")
target_compile_features(lumivo_remoteplay_native_probe PRIVATE cxx_std_20)
target_compile_definitions(lumivo_remoteplay_native_probe PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
target_link_libraries(lumivo_remoteplay_native_probe PRIVATE lumivo_remoteplay_chiaki chiaki-lib)
add_test(NAME rp.native_core_initialization COMMAND lumivo_remoteplay_native_probe)
set_tests_properties(rp.native_core_initialization PROPERTIES TIMEOUT 30 LABELS "native-core;not-ps5")

# Optional source regressions link the production adapter and real FFmpeg.
set(LUMIVO_RP_FFMPEG_ROOT "" CACHE PATH "Existing Lumivo FFmpeg installation")
if(LUMIVO_RP_FFMPEG_ROOT)
    add_executable(lumivo_remoteplay_source_tests
        "${LUMIVO_ROOT}/tests/remoteplay/SourceTests.cpp"
        "${LUMIVO_ROOT}/src/source/RemotePlaySource.cpp"
        "${LUMIVO_ROOT}/src/base/Log.cpp")
    target_compile_features(lumivo_remoteplay_source_tests PRIVATE cxx_std_20)
    target_compile_definitions(lumivo_remoteplay_source_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
    target_include_directories(lumivo_remoteplay_source_tests SYSTEM PRIVATE "${LUMIVO_RP_FFMPEG_ROOT}/include")
    target_link_libraries(lumivo_remoteplay_source_tests PRIVATE lumivo_remoteplay_chiaki d3d12
        "${LUMIVO_RP_FFMPEG_ROOT}/lib/avcodec.lib"
        "${LUMIVO_RP_FFMPEG_ROOT}/lib/avutil.lib"
        "${LUMIVO_RP_FFMPEG_ROOT}/lib/avformat.lib")
endif()

add_executable(lumivo_remoteplay_profile_tests "${LUMIVO_ROOT}/tests/remoteplay/ProfileStoreTests.cpp")
target_compile_features(lumivo_remoteplay_profile_tests PRIVATE cxx_std_20)
target_compile_definitions(lumivo_remoteplay_profile_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
target_link_libraries(lumivo_remoteplay_profile_tests PRIVATE lumivo_remoteplay_chiaki)
add_test(NAME rp.dpapi_profile COMMAND lumivo_remoteplay_profile_tests)
set_tests_properties(rp.dpapi_profile PROPERTIES TIMEOUT 30)

option(LUMIVO_RP_BUILD_PSN_TESTS "Build PSN OAuth service tests with Qt" OFF)
if(LUMIVO_RP_BUILD_PSN_TESTS)
    include("${LUMIVO_ROOT}/cmake/LumivoPsnService.cmake")
endif()

# Compile the exact patched holepunch implementation into a lifetime regression
# executable so it can exercise an unopened websocket worker without PSN I/O.
add_executable(lumivo_remoteplay_psn_cancellation_tests
    "${LUMIVO_ROOT}/tests/remoteplay/PsnCancellationTests.c")
target_compile_definitions(lumivo_remoteplay_psn_cancellation_tests PRIVATE
    MINIUPNP_STATICLIB
    "LUMIVO_CHIAKI_HOLEPUNCH_SOURCE=\"${LUMIVO_RP_CHIAKI_SOURCE_DIR}/lib/src/remote/holepunch.c\"")
target_include_directories(lumivo_remoteplay_psn_cancellation_tests PRIVATE
    "$<TARGET_PROPERTY:chiaki-lib,INCLUDE_DIRECTORIES>")
target_link_libraries(lumivo_remoteplay_psn_cancellation_tests PRIVATE chiaki-lib)
add_test(NAME rp.psn_cancellation COMMAND lumivo_remoteplay_psn_cancellation_tests)
set_tests_properties(rp.psn_cancellation PROPERTIES TIMEOUT 30 LABELS "native-core;offline;not-ps5")
