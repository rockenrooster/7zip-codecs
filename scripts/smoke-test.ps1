[CmdletBinding()]
param(
    [string]$SevenZip = "$env:ProgramFiles\7-Zip\7z.exe",
    [string]$WorkingDirectory = '',

    # Optional: a 7z.exe with NO codec DLLs. When given, FastLZMA2 archives
    # are additionally tested and extracted with it to prove the streams are
    # standard LZMA2.
    [string]$StockSevenZip = '',

    # Zpaq4/Zpaq5 are omitted from the default list only because they are
    # very slow; pass them explicitly for a full pass.
    [string[]]$Methods = @(
        'Zstandard', 'FastLZMA2',
        'DensityChameleon', 'DensityCheetah', 'DensityLion',
        'Zpaq1', 'Zpaq2', 'Zpaq3')
)

$ErrorActionPreference = 'Stop'
$SevenZip = (Resolve-Path $SevenZip).Path

if (-not $WorkingDirectory) {
    $WorkingDirectory = Join-Path $env:TEMP '7zip-codecs-smoke'
}
if (Test-Path $WorkingDirectory) {
    Remove-Item $WorkingDirectory -Recurse -Force
}
New-Item -ItemType Directory -Path $WorkingDirectory | Out-Null

$Inputs = Join-Path $WorkingDirectory 'inputs'
New-Item -ItemType Directory -Path $Inputs | Out-Null

[IO.File]::WriteAllBytes((Join-Path $Inputs 'empty.bin'), [byte[]]@())
[IO.File]::WriteAllText(
    (Join-Path $Inputs 'repetitive.txt'),
    [string]::new([char]'S', [int]((4MB) + 65537)),
    [Text.Encoding]::ASCII)
$RandomBytes = [byte[]]::new([int]((4MB) + 123))
$Rng = [Security.Cryptography.RandomNumberGenerator]::Create()
try { $Rng.GetBytes($RandomBytes) } finally { $Rng.Dispose() }
[IO.File]::WriteAllBytes((Join-Path $Inputs 'random.bin'), $RandomBytes)

$Files = @(Get-ChildItem $Inputs -File | Sort-Object Name)

foreach ($Method in $Methods) {
    foreach ($File in $Files) {
        $Case = "$Method-$($File.BaseName)"
        $Archive = Join-Path $WorkingDirectory "$Case.7z"
        $Output = Join-Path $WorkingDirectory "out-$Case"
        New-Item -ItemType Directory -Path $Output | Out-Null

        Push-Location $Inputs
        try {
            & $SevenZip a -t7z $Archive $File.Name "-m0=$Method" -y | Out-Host
            if ($LASTEXITCODE -ne 0) { throw "7z add failed for $Case" }
        } finally {
            Pop-Location
        }
        & $SevenZip t $Archive | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "7z test failed for $Case" }
        & $SevenZip x $Archive "-o$Output" -y | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "7z extract failed for $Case" }
        if ((Get-FileHash $File.FullName -Algorithm SHA256).Hash -ne
            (Get-FileHash (Join-Path $Output $File.Name) -Algorithm SHA256).Hash) {
            throw "SHA-256 mismatch for $Case"
        }
    }

    $SolidArchive = Join-Path $WorkingDirectory "${Method}-solid.7z"
    $SolidOutput = Join-Path $WorkingDirectory "out-${Method}-solid"
    New-Item -ItemType Directory -Path $SolidOutput | Out-Null
    Push-Location $Inputs
    try {
        & $SevenZip a -t7z $SolidArchive '*' "-m0=$Method" -ms=on -mqs=off -y | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "7z solid add failed for $Method" }
    } finally {
        Pop-Location
    }
    & $SevenZip t $SolidArchive | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "7z solid test failed for $Method" }
    & $SevenZip x $SolidArchive "-o$SolidOutput" -y | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "7z solid extract failed for $Method" }
    foreach ($File in $Files) {
        if ((Get-FileHash $File.FullName -Algorithm SHA256).Hash -ne
            (Get-FileHash (Join-Path $SolidOutput $File.Name) -Algorithm SHA256).Hash) {
            throw "SHA-256 mismatch for $Method solid archive: $($File.Name)"
        }
    }

    # Partial extraction from the solid stream exercises 7-Zip's
    # partial-decoding path, including an output boundary inside the stream.
    $PartialFile = $Files | Where-Object { $_.Length -gt 0 } | Select-Object -First 1
    $PartialOutput = Join-Path $WorkingDirectory "out-${Method}-solid-partial"
    New-Item -ItemType Directory -Path $PartialOutput | Out-Null
    & $SevenZip x $SolidArchive $PartialFile.Name "-o$PartialOutput" -y | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "7z partial solid extract failed for $Method" }
    if ((Get-FileHash $PartialFile.FullName -Algorithm SHA256).Hash -ne
        (Get-FileHash (Join-Path $PartialOutput $PartialFile.Name) -Algorithm SHA256).Hash) {
        throw "SHA-256 mismatch for $Method partial solid extraction"
    }

    if ($Method -eq 'FastLZMA2' -and $StockSevenZip) {
        $Stock = (Resolve-Path $StockSevenZip).Path
        $StockOutput = Join-Path $WorkingDirectory 'out-flzma2-stock'
        New-Item -ItemType Directory -Path $StockOutput | Out-Null
        & $Stock t $SolidArchive | Out-Host
        if ($LASTEXITCODE -ne 0) { throw 'stock 7z test of FastLZMA2 archive failed' }
        & $Stock x $SolidArchive "-o$StockOutput" -y | Out-Host
        if ($LASTEXITCODE -ne 0) { throw 'stock 7z extract of FastLZMA2 archive failed' }
        foreach ($File in $Files) {
            if ((Get-FileHash $File.FullName -Algorithm SHA256).Hash -ne
                (Get-FileHash (Join-Path $StockOutput $File.Name) -Algorithm SHA256).Hash) {
                throw "SHA-256 mismatch for stock extraction: $($File.Name)"
            }
        }
    }
}

Write-Host "All codec smoke tests passed in $WorkingDirectory"
