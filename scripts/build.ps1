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

foreach ($Command in @('cmake', 'cargo', 'rustup')) {
    if (-not (Get-Command $Command -ErrorAction SilentlyContinue)) {
        throw "Required command '$Command' was not found in PATH."
    }
}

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

cmake -S $ProjectRoot -B $BuildDirectory `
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

cmake --build $BuildDirectory --config $Configuration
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
