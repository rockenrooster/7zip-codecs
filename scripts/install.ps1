[CmdletBinding()]
param(
    [string]$BuildDirectory = '',
    [string]$SevenZipDirectory = "$env:ProgramFiles\7-Zip"
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = Split-Path -Parent $PSScriptRoot
if (-not $BuildDirectory) {
    $BuildDirectory = Join-Path $ProjectRoot 'build-x64'
}

$SevenZipDirectory = (Resolve-Path $SevenZipDirectory).Path
$CodecDirectory = Join-Path $SevenZipDirectory 'Codecs'
New-Item -ItemType Directory -Path $CodecDirectory -Force | Out-Null

foreach ($Name in 'ZstdCodec.dll', 'FastLzma2Codec.dll', 'DensityCodec.dll', 'ZpaqCodec.dll') {
    $Dll = Join-Path $BuildDirectory "bin\Release\$Name"
    if (-not (Test-Path $Dll)) {
        throw "Missing $Dll; run scripts\build.ps1 first."
    }
    Copy-Item $Dll (Join-Path $CodecDirectory $Name) -Force
    Write-Host "Installed: $(Join-Path $CodecDirectory $Name)"
}

$SevenZip = Join-Path $SevenZipDirectory '7z.exe'
if (Test-Path $SevenZip) {
    & $SevenZip i | Select-String -Pattern 'Zstandard|FastLZMA2|Density|Zpaq'
}
