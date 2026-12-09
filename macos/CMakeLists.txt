# macOS: the portable checks only. The player itself is Direct3D 12 and runs on
# Windows; a native Mac player needs a Metal port of the pipeline (see
# docs/MACOS_ROADMAP.md). What builds here is the code that has no Windows dependency:
# the colour / HDR / Dolby Vision arithmetic, the performance-diagnostics
# analysis, and the whole QML interface through its Qt Quick tests.
set(LUMIVO_ROOT "${PROJECT_SOURCE_DIR}")
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
include(CTest)

function(lumivo_portable_test name)
  add_executable(${name} ${ARGN})
  target_include_directories(${name} PRIVATE "${LUMIVO_ROOT}/include" "${LUMIVO_ROOT}/src")
  add_test(NAME ${name} COMMAND ${name})
endfunction()

lumivo_portable_test(lumivo_edid_peak_tests "${LUMIVO_ROOT}/tests/unit/EdidPeakTests.cpp")
lumivo_portable_test(lumivo_dovi_cm4_trim_tests "${LUMIVO_ROOT}/tests/unit/DoviCm4TrimTests.cpp")
lumivo_portable_test(lumivo_dovi_el_upsample_tests "${LUMIVO_ROOT}/tests/unit/DoviElUpsampleTests.cpp")
target_compile_definitions(lumivo_dovi_el_upsample_tests PRIVATE
  "LUMIVO_YUV_SHADER=\"${LUMIVO_ROOT}/shaders/YuvToLinearRgb.hlsl\"")
lumivo_portable_test(lumivo_content_peak_tests "${LUMIVO_ROOT}/tests/unit/ContentPeakDetectTests.cpp")
lumivo_portable_test(lumivo_dovi_enhanced_curve_tests "${LUMIVO_ROOT}/tests/unit/DoviEnhancedCurveTests.cpp")
lumivo_portable_test(lumivo_caption_presenter_tests "${LUMIVO_ROOT}/tests/unit/CaptionPresenterTests.cpp")
lumivo_portable_test(lumivo_dlssg_lite_policy_tests "${LUMIVO_ROOT}/tests/unit/DlssgLitePolicyTests.cpp")

add_library(lumivo_frame_analysis STATIC
  "${LUMIVO_ROOT}/src/diagnostics/FrameAnalysis.cpp"
  "${LUMIVO_ROOT}/src/diagnostics/FrameReport.cpp")
target_include_directories(lumivo_frame_analysis PUBLIC "${LUMIVO_ROOT}/include")
lumivo_portable_test(lumivo_frame_analysis_tests "${LUMIVO_ROOT}/tests/unit/FrameAnalysisTests.cpp")
target_link_libraries(lumivo_frame_analysis_tests PRIVATE lumivo_frame_analysis)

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
