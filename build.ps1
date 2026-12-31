# Builds OBS <Version> with <Version>.patch applied and packs it the way ScreenLoop unpacks it:
# programs and libraries at the top level, plugins in core/, shaders in data/.
param(
    [string]$Version = '33.0.3',
    [string]$Work = (Join-Path $PSScriptRoot 'work')
)

$ErrorActionPreference = 'Stop'
function Invoke-Native { & $args[0] @($args | Select-Object -Skip 1); if ($LASTEXITCODE -ne 0) { throw "$($args[0]) failed ($LASTEXITCODE)" } }

$src = Join-Path $Work 'obs-studio'
if (-not (Test-Path $src)) {
    # autocrlf off so the patch applies the same on every machine
    Invoke-Native git -c core.autocrlf=false clone --depth 1 --branch $Version https://github.com/obsproject/obs-studio $src
    Invoke-Native git -C $src submodule update --init --recursive --depth 1 deps/libdshowcapture/src
    Invoke-Native git -C $src apply (Join-Path $PSScriptRoot "$Version.patch")
}

# The x64 configure also configures a 32-bit build of the capture helpers in build_x86.
Invoke-Native cmake -S $src -B "$src/build_x64" -A x64 -T 'v143,version=14.44' `
    -DENABLE_FRONTEND=OFF -DENABLE_BROWSER=OFF -DENABLE_SCRIPTING=OFF `
    -DVIRTUALCAM_GUID=A3FCE0F5-3493-419F-958A-ABA1250EC20B "-DOBS_VERSION_OVERRIDE=$Version-screenloop"
Invoke-Native cmake --build "$src/build_x64" --config RelWithDebInfo --parallel
# Helper programs that only the OBS user interface target pulls in.
Invoke-Native cmake --build "$src/build_x64" --config RelWithDebInfo --parallel -t obs-ffmpeg-mux obs-amf-test obs-nvenc-test obs-qsv-test

$run = "$src/build_x64/rundir/RelWithDebInfo"
$out = Join-Path $Work 'package'
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory $out | Out-Null
Copy-Item "$run/bin/64bit/*" $out -Exclude *.pdb
Copy-Item "$run/core" $out -Recurse
Copy-Item "$run/data" $out -Recurse
Get-ChildItem $out -Recurse -Filter *.pdb | Remove-Item

# Third-party libraries the plugins load, from the official obs-deps download.
$deps = (Get-ChildItem "$src/.deps" -Directory -Filter 'obs-deps-*-x64').FullName
foreach ($name in 'avcodec-*', 'avdevice-*', 'avfilter-*', 'avformat-*', 'avutil-*', 'swresample-*', 'swscale-*',
        'libx264-*', 'libcurl', 'datachannel', 'librist', 'srt', 'zlib') {
    $dll = Get-Item "$deps/bin/$name.dll"   # fails loudly when a library is missing or renamed
    Copy-Item $dll $out
}

# The C++ runtime the build needs. The copy in Windows can be missing or older than the compiler,
# and an older one crashes OBS while it loads its plugins.
$vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -prerelease -products * -property installationPath
$crt = Get-Item "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" |
    Sort-Object { (Get-Item "$_\msvcp140.dll").VersionInfo.FileVersionRaw } | Select-Object -Last 1
if (-not $crt -or (Get-Item "$crt\msvcp140.dll").VersionInfo.FileVersionRaw -lt [version]'14.44') { throw 'No C++ runtime 14.44 or newer to package' }
foreach ($name in 'msvcp140', 'vcruntime140', 'vcruntime140_1') { Copy-Item "$crt\$name.dll" $out }

$license = New-Item -ItemType Directory "$out/data/obs-studio/license" -Force
Copy-Item "$src/COPYING" "$license/gplv2.txt"

foreach ($required in 'obs.dll', 'obs-ffmpeg-mux.exe', 'core/obs-ffmpeg/obs-ffmpeg.dll', 'core/obs-qsv11/obs-qsv11.dll',
        'core/win-capture/win-capture.dll', 'core/win-wasapi/win-wasapi.dll', 'data/libobs/default.effect') {
    if (-not (Test-Path "$out/$required")) { throw "Package is missing $required" }
}

$zip = Join-Path $Work "OBS-$Version.zip"
if (Test-Path $zip) { Remove-Item $zip }
Compress-Archive -Path "$out/*" -DestinationPath $zip
"$zip"
(Get-FileHash $zip -Algorithm SHA256).Hash
