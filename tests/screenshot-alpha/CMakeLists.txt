cmake_minimum_required(VERSION 3.24)

# Also runnable without the player's optional Qt/FFmpeg/NGX SDK dependencies.
if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
  project(LumivoScreenshotAlphaTests LANGUAGES CXX)
  set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
  set(LUMIVO_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../..")
  add_library(lumivo_screenshot_test_support STATIC
    ${LUMIVO_ROOT}/src/base/Log.cpp
    ${LUMIVO_ROOT}/src/base/NgxResult.cpp
    ${LUMIVO_ROOT}/src/gfx/D3D12DeviceContext.cpp
    ${LUMIVO_ROOT}/src/gfx/CommandSlotRing.cpp)
  target_include_directories(lumivo_screenshot_test_support PUBLIC ${LUMIVO_ROOT}/include)
  target_compile_features(lumivo_screenshot_test_support PUBLIC cxx_std_20)
  target_compile_definitions(lumivo_screenshot_test_support PUBLIC UNICODE _UNICODE NOMINMAX WIN32_LEAN_AND_MEAN)
  target_compile_options(lumivo_screenshot_test_support PUBLIC /utf-8)
  target_link_libraries(lumivo_screenshot_test_support PUBLIC d3d12 dxgi dxguid ole32 oleaut32 windowscodecs advapi32 psapi version)
  enable_testing()
  include(${LUMIVO_ROOT}/cmake/LumivoShaders.cmake)
  lumivo_find_dxc(DXC_EXE)
  set(SCALE_BLIT_SHADER "${CMAKE_CURRENT_BINARY_DIR}/ScaleBlit.dxil")
  file(GLOB SHADER_INCLUDES "${LUMIVO_ROOT}/shaders/*.hlsli")
  add_custom_command(OUTPUT "${SCALE_BLIT_SHADER}"
    COMMAND "${DXC_EXE}" -T cs_6_0 -E main -O3 -Fo "${SCALE_BLIT_SHADER}" "${LUMIVO_ROOT}/shaders/ScaleBlit.hlsl"
    DEPENDS "${LUMIVO_ROOT}/shaders/ScaleBlit.hlsl" ${SHADER_INCLUDES} VERBATIM)
  add_custom_target(lumivo_shader_scale_blit DEPENDS "${SCALE_BLIT_SHADER}")
else()
  set(LUMIVO_ROOT "${PROJECT_SOURCE_DIR}")
  set(SCALE_BLIT_SHADER "${CMAKE_BINARY_DIR}/shaders/ScaleBlit.dxil")
endif()

add_executable(lumivo_screenshot_alpha_tests
  ScreenshotAlphaTests.cpp ${LUMIVO_ROOT}/src/sink/ImageExportSink.cpp)
target_compile_features(lumivo_screenshot_alpha_tests PRIVATE cxx_std_20)
target_compile_options(lumivo_screenshot_alpha_tests PRIVATE /W4 /utf-8)
target_compile_definitions(lumivo_screenshot_alpha_tests PRIVATE LUMIVO_TEST_SCALE_BLIT="${SCALE_BLIT_SHADER}")
add_dependencies(lumivo_screenshot_alpha_tests lumivo_shader_scale_blit)
if(TARGET lumivo_screenshot_test_support)
  target_link_libraries(lumivo_screenshot_alpha_tests PRIVATE lumivo_screenshot_test_support)
else()
  target_link_libraries(lumivo_screenshot_alpha_tests PRIVATE lumivo_gfx ole32 oleaut32 windowscodecs)
endif()
add_test(NAME screenshot_alpha COMMAND lumivo_screenshot_alpha_tests "${CMAKE_CURRENT_BINARY_DIR}/results")
set_tests_properties(screenshot_alpha PROPERTIES TIMEOUT 120)
