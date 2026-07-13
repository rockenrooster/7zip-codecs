[CmdletBinding()]
param(
    # Source-tree locations; defaults assume the conventional sibling layout
    # described in README.md.
    [string]$SevenZipSource = '',
    [string]$ZstdSource = '',
    [string]$Fl2Source = '',
    [string]$DensitySource = '',
    [string]$ZpaqSource = '',

    [ValidateSet('x64', 'Win32', 'ARM64')]
    [string]$Architecture = 'x64',

    [ValidateSet('Release', 'Debug')]
    [string]$Configuration = 'Release',

    [string]$BuildDirectory = ''
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$Parent = Split-Path -Parent $ProjectRoot

if (-not $SevenZipSource) { $SevenZipSource = Join-Path $Parent '_external\7zip-26.01' }
if (-not $ZstdSource)     { $ZstdSource = Join-Path $Parent '_external\zstd-1.5.7' }
if (-not $Fl2Source)      { $Fl2Source = Join-Path $Parent '_external\fast-lzma2-1.0.1' }
if (-not $DensitySource)  { $DensitySource = Join-Path $Parent 'Density' }
if (-not $ZpaqSource)     { $ZpaqSource = Join-Path $Parent 'zpaq' }

foreach ($Pair in @(
        @('7-Zip source', $SevenZipSource),
        @('zstd source', $ZstdSource),
        @('fast-lzma2 source', $Fl2Source),
        @('density source', $DensitySource),
        @('zpaq source', $ZpaqSource))) {
    if (-not (Test-Path $Pair[1])) {
        throw "$($Pair[0]) not found at '$($Pair[1])'; pass the matching -*Source parameter (see README.md)."
    }
}

if (-not $BuildDirectory) {
    $BuildDirectory = Join-Path $ProjectRoot "build-$Architecture"
}

foreach ($Command in @('cargo', 'rustup')) {
    if (-not (Get-Command $Command -ErrorAction SilentlyContinue)) {
        throw "Required command '$Command' was not found in PATH."
    }
}

# MSYS2/MinGW builds of CMake treat "D:\..." as a relative POSIX path and
# break -S/-B; use a native CMake: first non-POSIX one on PATH, then the
# Kitware default install, then the Visual Studio bundled copy.
$CMakeCandidates = @(Get-Command cmake -All -ErrorAction SilentlyContinue |
        ForEach-Object Source |
        Where-Object { $_ -notmatch 'msys|mingw|cygwin|\\usr\\' })
$CMakeCandidates += "$env:ProgramFiles\CMake\bin\cmake.exe"
$VsWhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (Test-Path $VsWhere) {
    $CMakeCandidates += @(& $VsWhere -latest -products * `
        -find 'Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe' 2>$null)
}
$CMake = $CMakeCandidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $CMake) {
    throw 'No native CMake found (PATH, Program Files, or Visual Studio).'
}
Write-Host "Using CMake: $CMake"

$RustTarget = switch ($Architecture) {
    'Win32' { 'i686-pc-windows-msvc' }
    'ARM64' { 'aarch64-pc-windows-msvc' }
    default { 'x86_64-pc-windows-msvc' }
}
rustup target add $RustTarget
if ($LASTEXITCODE -ne 0) {
    throw "rustup could not install target $RustTarget."
}

$SevenZipSource = (Resolve-Path $SevenZipSource).Path
$ZstdSource = (Resolve-Path $ZstdSource).Path
$Fl2Source = (Resolve-Path $Fl2Source).Path
$DensitySource = (Resolve-Path $DensitySource).Path
$ZpaqSource = (Resolve-Path $ZpaqSource).Path

& $CMake -S $ProjectRoot -B $BuildDirectory `
    -A $Architecture `
    -DSEVENZIP_SOURCE_DIR="$SevenZipSource" `
    -DZSTD_SOURCE_DIR="$ZstdSource" `
    -DFL2_SOURCE_DIR="$Fl2Source" `
    -DDENSITY_SOURCE_DIR="$DensitySource" `
    -DZPAQ_SOURCE_DIR="$ZpaqSource" `
    -DDENSITY_RUST_TARGET="$RustTarget"
if ($LASTEXITCODE -ne 0) {
    throw 'CMake configuration failed.'
}

& $CMake --build $BuildDirectory --config $Configuration
if ($LASTEXITCODE -ne 0) {
    throw 'CMake build failed.'
}

foreach ($Name in 'ZstdCodec.dll', 'FastLzma2Codec.dll', 'DensityCodec.dll', 'ZpaqCodec.dll') {
    $Dll = Join-Path $BuildDirectory "bin\$Configuration\$Name"
    if (-not (Test-Path $Dll)) {
        throw "Build completed but $Name was not found."
    }
    Write-Host "Built: $Dll"
}
