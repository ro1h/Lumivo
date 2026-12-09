# Runs lumivo_qml_easing_tests (G0.6) with the Qt runtime on PATH for this process only.
# The project folder name in these paths is Chinese ("project"), written as [char] codes.
param([string]$Build = "E:\$([char]0x9879)$([char]0x76EE)\Lumivo\build\qt-probe-20260926",
      [string]$Qt = "E:\$([char]0x9879)$([char]0x76EE)\Lumivo\deps\qt\6.8.3\msvc2022_64",
      [string]$Out = '')
$env:PATH = "$Qt\bin;$env:PATH"
$env:TEMP = "E:\$([char]0x9879)$([char]0x76EE)\Lumivo\tmp\ui-qml-migration-20260925"; $env:TMP = $env:TEMP
$text = & (Join-Path $Build 'lumivo_qml_easing_tests.exe') 2>&1 | Out-String
$code = $LASTEXITCODE
$text.TrimEnd()
if ($Out) { $text | Set-Content -LiteralPath $Out -Encoding utf8 }
"exit=$code"
exit $code
