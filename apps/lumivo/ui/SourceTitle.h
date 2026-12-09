#pragma once

#include <filesystem>
#include <string>

namespace lumivo::ui {

// Physical capture sources are opened through opaque connection strings
// ("capture:<index>..." and "capture2:<hex device path>:..."). They are not
// file names. Using them as the window title leaked a multi-hundred character
// hex blob to every window list (windows list of third-party broadcast tools,
// taskbar, Alt+Tab), which made the live window impossible to recognise and
// matched the reported "cannot find Lumivo while it is capturing" symptom.
inline bool isCaptureCardSource(const std::wstring& source) {
    return source.starts_with(L"capture:") || source.starts_with(L"capture2:");
}

inline bool isRemotePlaySource(const std::wstring& source) {
    return source.starts_with(L"remoteplay:");
}

inline std::wstring windowTitleForSource(const std::wstring& source) {
    if (source.empty()) return L"Lumivo – \u672c\u5730\u5b9e\u9a8c\u7248"; // Chinese title "local experimental build" (value checked by UiContractTests)
    if (isCaptureCardSource(source)) return L"Lumivo – \u91c7\u96c6\u5361 · LIVE"; // Chinese title "capture card · LIVE"
    if (isRemotePlaySource(source)) return L"Lumivo – PS5 Remote Play";
    if (source.starts_with(L"screen:")) return L"Lumivo – \u5c4f\u5e55\u91c7\u96c6 · LIVE"; // Chinese title "screen capture · LIVE"
    return L"Lumivo – " + std::filesystem::path(source).filename().wstring();
}

} // namespace lumivo::ui
