@echo off
rem Qt 6.8.3 + D3D12 host probe (S3.0). Its own build directory so the verified
rem product build tree is never reconfigured by Qt. Non-ASCII paths come from the
rem environment: a .cmd is parsed in the ANSI code page.
rem Use scripts/build-qt-probe.ps1.
call "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
if errorlevel 1 exit /b 4
set "ROOT=%~dp0.."
if "%LUMIVO_QT_OUT%"=="" exit /b 3
set "OUT=%LUMIVO_QT_OUT%"
if not "%LUMIVO_QT_TMP%"=="" set "TEMP=%LUMIVO_QT_TMP%"
if not "%LUMIVO_QT_TMP%"=="" set "TMP=%LUMIVO_QT_TMP%"
set "CMAKE=C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe"
if not exist "%OUT%\CMakeCache.txt" (
  "%CMAKE%" --preset x64-release -S "%ROOT%" -B "%OUT%" -DLUMIVO_BUILD_QT_PROBE=ON -DLUMIVO_BUILD_QML_UI=ON -DCMAKE_PREFIX_PATH="%LUMIVO_QT_DIR%" -DLUMIVO_ENABLE_EXPERIMENTAL_DLSSNR=ON -DLUMIVO_DLSS_SDK_ROOT="%ROOT%\third_party_local\nvidia\DLSS_SDK_310.7.0" -DLUMIVO_NVOF_SDK_ROOT="%ROOT%\third_party_local\nvidia\Optical_Flow_SDK_5.0.7" -DLUMIVO_NVENC_HEADERS_ROOT="%ROOT%\third_party_local\nvidia\nv-codec-headers-13.0" -DLUMIVO_XESS_ROOT="%ROOT%\third_party_local\intel\xess-3.0.2" -DLUMIVO_FIDELITYFX_ROOT="%ROOT%\third_party_local\amd\FidelityFX-SDK\sdk" -DLUMIVO_FIDELITYFX2_ROOT="%ROOT%\third_party_local\amd\FidelityFX-SDK-2.3.0\Kits\FidelityFX" -DLUMIVO_FFMPEG_ROOT="C:\lumivo-deps\ffmpeg-ps5-dav1d-installed" -DLUMIVO_CLIP_TOOLS_ROOT="C:\lumivo-deps\tools-installed\x64-windows"
  if errorlevel 1 exit /b 5
)
if "%~1"=="" (
  "%CMAKE%" --build "%OUT%"
) else (
  "%CMAKE%" --build "%OUT%" --target %*
)
if errorlevel 1 exit /b 6
exit /b 0
