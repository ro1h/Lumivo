include_guard(GLOBAL)
# Xbox home streaming (unofficial): sign-in, the streaming session API, and the
# V1 native WebRTC session (libdatachannel). The V2 enhanced media plane is the
# Chromium reference player (LumivoXboxWeb.cmake); both engines are selectable.
#
#   lumivo_xbox_protocol   WinHTTP + nlohmann-json for the services,
#                         libdatachannel (MPL-2.0) for the V1 WebRTC session.
#
# Everything comes from the vcpkg tree on CMAKE_PREFIX_PATH (x64-windows-static,
# the same OpenSSL as the rest of the build). Nothing is downloaded here.
find_package(LibDataChannel CONFIG REQUIRED)
find_package(nlohmann_json CONFIG REQUIRED)

add_library(lumivo_xbox_protocol STATIC
  "${LUMIVO_ROOT}/src/xbox/Https.cpp"
  "${LUMIVO_ROOT}/src/xbox/StreamProfile.cpp"
  "${LUMIVO_ROOT}/src/xbox/VideoLossRecovery.cpp"
  "${LUMIVO_ROOT}/src/xbox/Account.cpp"
  "${LUMIVO_ROOT}/src/xbox/StreamApi.cpp"
  "${LUMIVO_ROOT}/src/xbox/WebRtcSession.cpp")
target_compile_features(lumivo_xbox_protocol PUBLIC cxx_std_20)
set_target_properties(lumivo_xbox_protocol PROPERTIES CXX_EXTENSIONS OFF)
target_compile_definitions(lumivo_xbox_protocol PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
target_include_directories(lumivo_xbox_protocol PUBLIC "${LUMIVO_ROOT}/include")
target_link_libraries(lumivo_xbox_protocol
  PUBLIC LibDataChannel::LibDataChannel nlohmann_json::nlohmann_json lumivo_base
  PRIVATE winhttp crypt32 shell32 ole32 ws2_32)
lumivo_apply_warnings(lumivo_xbox_protocol)

add_executable(lumivo_xbox_tests "${LUMIVO_ROOT}/tests/xbox/XboxTests.cpp")
target_compile_features(lumivo_xbox_tests PRIVATE cxx_std_20)
target_compile_definitions(lumivo_xbox_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
target_link_libraries(lumivo_xbox_tests PRIVATE lumivo_xbox_protocol)
lumivo_apply_warnings(lumivo_xbox_tests)

# v2 gamepad bridge mapping (pure C++, no WebView2): pins the ControllerState ->
# JS InputFrame conversion as the exact inverse of gamepadFromController. Built
# whenever Xbox is enabled so the contract is checked even without the v2 engine.
add_executable(lumivo_xbox_web_gamepad_tests "${LUMIVO_ROOT}/tests/xbox/XboxWebGamepadTests.cpp")
target_compile_features(lumivo_xbox_web_gamepad_tests PRIVATE cxx_std_20)
target_compile_definitions(lumivo_xbox_web_gamepad_tests PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
target_link_libraries(lumivo_xbox_web_gamepad_tests PRIVATE lumivo_xbox_protocol)
lumivo_apply_warnings(lumivo_xbox_web_gamepad_tests)
