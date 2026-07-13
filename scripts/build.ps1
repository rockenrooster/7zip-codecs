[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SevenZipSource,

    [Parameter(Mandatory = $true)]
    [string]$ZstdSource,

    [Parameter(Mandatory = $true)]
    [string]$Fl2Source,

    [ValidateSet('x64', 'Win32', 'ARM64')]
    [string]$Architecture = 'x64',

    [ValidateSet('Release', 'Debug')]
    [string]$Configuration = 'Release',

    [string]$BuildDirectory = ''
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = Split-Path -Parent $PSScriptRoot

if (-not $BuildDirectory) {
    $BuildDirectory = Join-Path $ProjectRoot "build-$Architecture"
}

if (-not (Get-Command cmake -ErrorAction SilentlyContinue)) {
    throw "Required command 'cmake' was not found in PATH."
}

$SevenZipSource = (Resolve-Path $SevenZipSource).Path
$ZstdSource = (Resolve-Path $ZstdSource).Path
$Fl2Source = (Resolve-Path $Fl2Source).Path

cmake -S $ProjectRoot -B $BuildDirectory `
    -A $Architecture `
    -DSEVENZIP_SOURCE_DIR="$SevenZipSource" `
    -DZSTD_SOURCE_DIR="$ZstdSource" `
    -DFL2_SOURCE_DIR="$Fl2Source"
if ($LASTEXITCODE -ne 0) {
    throw 'CMake configuration failed.'
}

cmake --build $BuildDirectory --config $Configuration
if ($LASTEXITCODE -ne 0) {
    throw 'CMake build failed.'
}

foreach ($Name in 'ZstdCodec.dll', 'FastLzma2Codec.dll') {
    $Dll = Join-Path $BuildDirectory "bin\$Configuration\$Name"
    if (-not (Test-Path $Dll)) {
        throw "Build completed but $Name was not found."
    }
    Write-Host "Built: $Dll"
}
