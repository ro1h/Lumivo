# macOS: the portable checks only. The player itself is Direct3D 12 and runs on
# Windows; a native Mac player needs a Metal port of the pipeline (see
# docs/MACOS_ROADMAP.md). What builds here is the code that has no Windows dependency:
# the colour / HDR / Dolby Vision arithmetic and the whole QML interface
# through its Qt Quick tests. (The performance-diagnostics analysis reads
# Windows traces with Windows CRT calls and stays Windows-only.)
set(LUMIVO_ROOT "${PROJECT_SOURCE_DIR}")
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
include(CTest)

function(lumivo_portable_test name)
  add_executable(${name} ${ARGN})
  target_include_directories(${name} PRIVATE "${LUMIVO_ROOT}/include" "${LUMIVO_ROOT}/src")
  add_test(NAME ${name} COMMAND ${name})
endfunction()

# --- The macOS upscaling engine (src/mac): Metal, MetalFX ------------------
enable_language(OBJCXX)
add_library(lumivo_mac_engine STATIC
  "${LUMIVO_ROOT}/src/mac/MacHardware.mm"
  "${LUMIVO_ROOT}/src/mac/MetalUpscaler.mm"
  "${LUMIVO_ROOT}/src/mac/MetalFxUpscaler.mm"
  "${LUMIVO_ROOT}/src/mac/CoreMlUpscaler.mm")
target_include_directories(lumivo_mac_engine PUBLIC "${LUMIVO_ROOT}/src")
target_compile_options(lumivo_mac_engine PUBLIC -fobjc-arc)
target_link_libraries(lumivo_mac_engine PUBLIC
  "-framework Foundation" "-framework Metal" "-framework MetalFX" "-framework CoreML"
  "-framework CoreVideo" "-framework QuartzCore")

# Core ML AI model: a .mlpackage made by tools/coreml/convert_realesrgan.py
# (CI does this). Compiled here with coremlc and shipped in the app; without
# it the build works and the AI engine is simply not offered.
set(LUMIVO_COREML_MODEL "" CACHE PATH "RealESRGAN-general-x4v3.mlpackage to compile into Lumivo.app")
set(LUMIVO_COREML_COMPILED "")
if(LUMIVO_COREML_MODEL)
  if(NOT EXISTS "${LUMIVO_COREML_MODEL}")
    message(FATAL_ERROR "LUMIVO_COREML_MODEL does not exist: ${LUMIVO_COREML_MODEL}")
  endif()
  set(LUMIVO_COREML_COMPILED "${CMAKE_CURRENT_BINARY_DIR}/models/RealESRGAN-general-x4v3.mlmodelc")
  file(GLOB_RECURSE _coreml_inputs "${LUMIVO_COREML_MODEL}/*")
  add_custom_command(OUTPUT "${LUMIVO_COREML_COMPILED}/coremldata.bin"
    COMMAND ${CMAKE_COMMAND} -E make_directory "${CMAKE_CURRENT_BINARY_DIR}/models"
    COMMAND xcrun coremlcompiler compile "${LUMIVO_COREML_MODEL}" "${CMAKE_CURRENT_BINARY_DIR}/models"
    DEPENDS ${_coreml_inputs}
    COMMENT "Compiling the Core ML model"
    VERBATIM)
  add_custom_target(lumivo_coreml_model ALL DEPENDS "${LUMIVO_COREML_COMPILED}/coremldata.bin")
endif()

# Correctness checks and the backend benchmark; needs a Metal GPU to run.
add_executable(lumivo_mac_upscale_bench "${LUMIVO_ROOT}/tools/mac_upscale_bench/main.mm")
target_link_libraries(lumivo_mac_upscale_bench PRIVATE lumivo_mac_engine
  "-framework AVFoundation" "-framework CoreMedia" "-framework CoreVideo")
if(TARGET lumivo_coreml_model)
  # The bench finds the compiled model next to itself (models/).
  add_dependencies(lumivo_mac_upscale_bench lumivo_coreml_model)
endif()

lumivo_portable_test(lumivo_edid_peak_tests "${LUMIVO_ROOT}/tests/unit/EdidPeakTests.cpp")
lumivo_portable_test(lumivo_dovi_cm4_trim_tests "${LUMIVO_ROOT}/tests/unit/DoviCm4TrimTests.cpp")
lumivo_portable_test(lumivo_dovi_el_upsample_tests "${LUMIVO_ROOT}/tests/unit/DoviElUpsampleTests.cpp")
target_compile_definitions(lumivo_dovi_el_upsample_tests PRIVATE
  "LUMIVO_YUV_SHADER=\"${LUMIVO_ROOT}/shaders/YuvToLinearRgb.hlsl\"")
lumivo_portable_test(lumivo_content_peak_tests "${LUMIVO_ROOT}/tests/unit/ContentPeakDetectTests.cpp")
lumivo_portable_test(lumivo_dovi_enhanced_curve_tests "${LUMIVO_ROOT}/tests/unit/DoviEnhancedCurveTests.cpp")
lumivo_portable_test(lumivo_caption_presenter_tests "${LUMIVO_ROOT}/tests/unit/CaptionPresenterTests.cpp")
lumivo_portable_test(lumivo_dlssg_lite_policy_tests "${LUMIVO_ROOT}/tests/unit/DlssgLitePolicyTests.cpp")


# The QML interface: Qt Quick Test, offscreen. The runner reads the Lumivo module
# and the tst_*.qml files from next to the executable, so both are staged there.
find_package(Qt6 COMPONENTS Gui Qml Quick QuickTest)
if(TARGET Qt6::QuickTest)
  add_executable(lumivo_qml_easing_tests "${LUMIVO_ROOT}/tests/qml/QmlEasingTests.cpp")
  target_compile_definitions(lumivo_qml_easing_tests PRIVATE LUMIVO_QML_DIR="${LUMIVO_ROOT}/qml")
  target_link_libraries(lumivo_qml_easing_tests PRIVATE Qt6::Gui Qt6::Qml Qt6::Quick)
  add_test(NAME lumivo_qml_easing_tests COMMAND lumivo_qml_easing_tests)

  add_executable(lumivo_qml_quick_tests "${LUMIVO_ROOT}/tests/qml/QuickSmokeTests.cpp")
  set_target_properties(lumivo_qml_quick_tests PROPERTIES AUTOMOC ON)
  target_compile_definitions(lumivo_qml_quick_tests PRIVATE
    LUMIVO_QML_DIR="${LUMIVO_ROOT}/qml"
    QUICK_TEST_SOURCE_DIR="${LUMIVO_ROOT}/tests/qml/quick")
  target_link_libraries(lumivo_qml_quick_tests PRIVATE Qt6::Qml Qt6::Quick Qt6::QuickTest)
  add_custom_command(TARGET lumivo_qml_quick_tests POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E rm -rf "$<TARGET_FILE_DIR:lumivo_qml_quick_tests>/qml" "$<TARGET_FILE_DIR:lumivo_qml_quick_tests>/qml-tests"
    COMMAND ${CMAKE_COMMAND} -E copy_directory "${LUMIVO_ROOT}/qml" "$<TARGET_FILE_DIR:lumivo_qml_quick_tests>/qml"
    COMMAND ${CMAKE_COMMAND} -E copy_directory "${LUMIVO_ROOT}/tests/qml/quick" "$<TARGET_FILE_DIR:lumivo_qml_quick_tests>/qml-tests")
  add_test(NAME lumivo_qml_quick_tests COMMAND lumivo_qml_quick_tests)
  set_tests_properties(lumivo_qml_easing_tests lumivo_qml_quick_tests PROPERTIES
    ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
else()
  message(STATUS "Qt 6 Quick Test not found: the QML interface tests are skipped")
endif()

# --- Lumivo.app --------------------------------------------------------------
find_package(Qt6 COMPONENTS Core Gui Qml Quick QuickControls2)
if(TARGET Qt6::Quick)
  # App icon: assets/lumivo-app-icon.png -> Lumivo.icns with sips and iconutil (both ship with macOS).
  set(LUMIVO_ICNS "${CMAKE_CURRENT_BINARY_DIR}/Lumivo.icns")
  set(LUMIVO_ICONSET "${CMAKE_CURRENT_BINARY_DIR}/Lumivo.iconset")
  set(_icon_commands COMMAND ${CMAKE_COMMAND} -E make_directory "${LUMIVO_ICONSET}")
  foreach(size 16 32 128 256 512)
    math(EXPR size2 "${size} * 2")
    list(APPEND _icon_commands
      COMMAND sips -z ${size} ${size} "${LUMIVO_ROOT}/assets/lumivo-app-icon.png" --out "${LUMIVO_ICONSET}/icon_${size}x${size}.png" > /dev/null
      COMMAND sips -z ${size2} ${size2} "${LUMIVO_ROOT}/assets/lumivo-app-icon.png" --out "${LUMIVO_ICONSET}/icon_${size}x${size}@2x.png" > /dev/null)
  endforeach()
  add_custom_command(OUTPUT "${LUMIVO_ICNS}" ${_icon_commands}
    COMMAND iconutil -c icns "${LUMIVO_ICONSET}" -o "${LUMIVO_ICNS}"
    DEPENDS "${LUMIVO_ROOT}/assets/lumivo-app-icon.png" VERBATIM)
  set_source_files_properties("${LUMIVO_ICNS}" PROPERTIES MACOSX_PACKAGE_LOCATION Resources)

  add_executable(Lumivo MACOSX_BUNDLE
    "${LUMIVO_ROOT}/apps/lumivo-mac/main.mm"
    "${LUMIVO_ROOT}/src/mac/MacVideoItem.h"
    "${LUMIVO_ROOT}/src/mac/MacVideoItem.mm"
    "${LUMIVO_ROOT}/src/mac/MacVideoSource.mm"
    "${LUMIVO_ICNS}")
  set_target_properties(Lumivo PROPERTIES
    AUTOMOC ON
    MACOSX_BUNDLE_INFO_PLIST "${LUMIVO_ROOT}/macos/Info.plist.in"
    MACOSX_BUNDLE_SHORT_VERSION_STRING "${PROJECT_VERSION}"
    MACOSX_BUNDLE_BUNDLE_VERSION "${PROJECT_VERSION}")
  target_compile_definitions(Lumivo PRIVATE LUMIVO_VERSION="${LUMIVO_DISPLAY_VERSION}")
  target_link_libraries(Lumivo PRIVATE lumivo_mac_engine Qt6::Gui Qt6::Qml Qt6::Quick Qt6::QuickControls2
    "-framework AVFoundation" "-framework CoreMedia" "-framework CoreVideo" "-framework QuartzCore")
  # The shared Lumivo module and the Mac shell go into Contents/Resources/qml.
  add_custom_command(TARGET Lumivo POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E rm -rf "$<TARGET_BUNDLE_CONTENT_DIR:Lumivo>/Resources/qml"
    COMMAND ${CMAKE_COMMAND} -E copy_directory "${LUMIVO_ROOT}/qml/Lumivo" "$<TARGET_BUNDLE_CONTENT_DIR:Lumivo>/Resources/qml/Lumivo"
    COMMAND ${CMAKE_COMMAND} -E copy_directory "${LUMIVO_ROOT}/qml/LumivoMac" "$<TARGET_BUNDLE_CONTENT_DIR:Lumivo>/Resources/qml/LumivoMac")
  if(LUMIVO_COREML_COMPILED)
    add_dependencies(Lumivo lumivo_coreml_model)
    add_custom_command(TARGET Lumivo POST_BUILD
      COMMAND ${CMAKE_COMMAND} -E rm -rf "$<TARGET_BUNDLE_CONTENT_DIR:Lumivo>/Resources/models"
      COMMAND ${CMAKE_COMMAND} -E copy_directory "${CMAKE_CURRENT_BINARY_DIR}/models" "$<TARGET_BUNDLE_CONTENT_DIR:Lumivo>/Resources/models")
  endif()
endif()
