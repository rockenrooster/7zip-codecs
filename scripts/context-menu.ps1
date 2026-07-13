<#
Explorer "7-Zip ext" context-menu presets for the codecs in this repo,
following the layout of Tyler's original "7z ext.reg": one cascading menu
registered on AllFilesystemObjects whose entries live in Explorer's
CommandStore ("7-Zip ext" sorts directly under the official "7-Zip" menu).
Each entry packs the right-clicked file or folder into an archive beside it
via 7zG.exe.

The CommandStore is machine-wide (HKLM), so -Install and -Uninstall need an
elevated PowerShell. Alternatively import scripts\7z-ext.reg (install) or
scripts\7z-ext-remove.reg (uninstall); -Export regenerates both files from
the preset table below, so edit the table, not the .reg files.

Notes:
- The codec DLLs must be installed (elevated scripts\install.ps1) or the
  entries fail with "unsupported method".
- On Windows 11 the menu is in the classic layer ("Show more options" /
  Shift+F10) unless the classic menu is enabled system-wide.
- Explorer runs static verbs once per selected item: multi-selection makes
  one archive per item (7-Zip's own "Add to" combines the selection).
#>
[CmdletBinding()]
param(
    [switch]$Install,
    [switch]$Uninstall,

    # Regenerate scripts\7z-ext.reg and scripts\7z-ext-remove.reg from the
    # preset table. Does not touch the registry; needs no elevation.
    [switch]$Export,

    [string]$SevenZipDir = "$env:ProgramFiles\7-Zip"
)

$ErrorActionPreference = 'Stop'

$MenuName = '7-Zip ext'
$ParentKey = "Registry::HKEY_CLASSES_ROOT\AllFilesystemObjects\shell\$MenuName"
$ParentKeyReg = "HKEY_CLASSES_ROOT\AllFilesystemObjects\shell\$MenuName"
$CommandStoreKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\CommandStore\shell'
$CommandStoreReg = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\CommandStore\shell'
# The previous per-user scheme this repo shipped; cleaned up on (un)install.
$LegacyKey = 'HKCU:\Software\Classes\AllFilesystemObjects\shell\7zipCodecPresets'
$LegacyKeyReg = 'HKEY_CURRENT_USER\Software\Classes\AllFilesystemObjects\shell\7zipCodecPresets'
$SevenZipG = Join-Path $SevenZipDir '7zG.exe'

# BCJ chains and the ZSTD level trio (1/14/22) follow the original file;
# Density keeps its .dense extension (a 7z container inside — 7-Zip's
# Extract entries and signature detection handle it fine).
$Entries = @(
    @{ Id = '7z.UltraFLZMA';    Label = 'Add to archive... (Fast LZMA2)';          Args = '-t7z -m0=BCJ -m1=FastLZMA2:x=10'; Ext = '7z';    Method = 'FastLZMA2' },
    @{ Id = '7z.UltraZSTD';     Label = 'Add to archive... (ZSTD Ultra -22)';      Args = '-t7z -m0=BCJ -m1=Zstandard:x=22'; Ext = '7z';    Method = 'Zstandard' },
    @{ Id = '7z.MaxZSTD';       Label = 'Add to archive... (ZSTD Max -14)';        Args = '-t7z -m0=BCJ -m1=Zstandard:x=14'; Ext = '7z';    Method = 'Zstandard' },
    @{ Id = '7z.NormalZSTD';    Label = 'Add to archive... (ZSTD Normal)';         Args = '-t7z -m0=BCJ -m1=Zstandard:x=1';  Ext = '7z';    Method = 'Zstandard' },
    @{ Id = '7z.FastDensity';   Label = 'Add to archive... (Density Fast)';        Args = '-t7z -m0=Density1';               Ext = 'dense'; Method = 'Density1' },
    @{ Id = '7z.NormalDensity'; Label = 'Add to archive... (Density Normal)';      Args = '-t7z -m0=Density5';               Ext = 'dense'; Method = 'Density5' },
    @{ Id = '7z.MaxDensity';    Label = 'Add to archive... (Density Max)';         Args = '-t7z -m0=Density9';               Ext = 'dense'; Method = 'Density9' },
    @{ Id = '7z.FastZpaq';      Label = 'Add to archive... (Zpaq Fast)';           Args = '-t7z -m0=Zpaq1';                  Ext = '7z';    Method = 'Zpaq1' },
    @{ Id = '7z.NormalZpaq';    Label = 'Add to archive... (Zpaq Normal)';         Args = '-t7z -m0=Zpaq3';                  Ext = '7z';    Method = 'Zpaq3' },
    @{ Id = '7z.MaxZpaq';       Label = 'Add to archive... (Zpaq Max, very slow)'; Args = '-t7z -m0=Zpaq5';                  Ext = '7z';    Method = 'Zpaq5' }
)

function Get-ArchiveCommand($Entry) {
    # %1 is the right-clicked file or folder; the archive lands next to it.
    "`"$SevenZipG`" a $($Entry.Args) -- `"%1.$($Entry.Ext)`" `"%1`""
}

function ConvertTo-RegString([string]$Value) {
    ($Value -replace '\\', '\\') -replace '"', '\"'
}

function Test-Elevated {
    ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
        ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not $Install -and -not $Uninstall -and -not $Export) {
    $Install = $true
}

if ($Export) {
    $InstallLines = [Collections.Generic.List[string]]::new()
    $InstallLines.Add('Windows Registry Editor Version 5.00')
    $InstallLines.Add('')
    $InstallLines.Add("[$ParentKeyReg]")
    $InstallLines.Add('"MUIVerb"="{0}"' -f (ConvertTo-RegString $MenuName))
    $InstallLines.Add('"Icon"="{0}"' -f (ConvertTo-RegString "`"$SevenZipG`""))
    $InstallLines.Add('"SubCommands"="{0}"' -f (($Entries.Id -join ';')))
    $InstallLines.Add('')
    foreach ($Entry in $Entries) {
        $InstallLines.Add("[$CommandStoreReg\$($Entry.Id)]")
        $InstallLines.Add('@="{0}"' -f (ConvertTo-RegString $Entry.Label))
        $InstallLines.Add('')
        $InstallLines.Add("[$CommandStoreReg\$($Entry.Id)\command]")
        $InstallLines.Add('@="{0}"' -f (ConvertTo-RegString (Get-ArchiveCommand $Entry)))
        $InstallLines.Add('')
    }

    $RemoveLines = [Collections.Generic.List[string]]::new()
    $RemoveLines.Add('Windows Registry Editor Version 5.00')
    $RemoveLines.Add('')
    $RemoveLines.Add("[-$ParentKeyReg]")
    foreach ($Entry in $Entries) {
        $RemoveLines.Add("[-$CommandStoreReg\$($Entry.Id)]")
    }
    $RemoveLines.Add("[-$LegacyKeyReg]")
    $RemoveLines.Add('')

    $RegPath = Join-Path $PSScriptRoot '7z-ext.reg'
    $RemovePath = Join-Path $PSScriptRoot '7z-ext-remove.reg'
    $InstallLines | Out-File -FilePath $RegPath -Encoding unicode
    $RemoveLines | Out-File -FilePath $RemovePath -Encoding unicode
    Write-Host "Wrote $RegPath"
    Write-Host "Wrote $RemovePath"
}

if ($Install -or $Uninstall) {
    if (-not (Test-Elevated)) {
        throw ('The CommandStore lives under HKLM: run this from an elevated ' +
            'PowerShell, or import scripts\7z-ext.reg / 7z-ext-remove.reg instead.')
    }

    # Same keys either way first: uninstall is a subset of a clean install.
    if (Test-Path $ParentKey) {
        Remove-Item -Path $ParentKey -Recurse -Force -Confirm:$false
    }
    foreach ($Entry in $Entries) {
        $IdKey = "$CommandStoreKey\$($Entry.Id)"
        if (Test-Path $IdKey) {
            Remove-Item -Path $IdKey -Recurse -Force -Confirm:$false
        }
    }
    if (Test-Path $LegacyKey) {
        Remove-Item -Path $LegacyKey -Recurse -Force -Confirm:$false
        Write-Host 'Removed the old per-user "7-Zip codec presets" menu.'
    }
}

if ($Uninstall) {
    Write-Host "Removed the '$MenuName' context menu."
    return
}

if ($Install) {
    if (-not (Test-Path $SevenZipG)) {
        throw "7zG.exe not found in '$SevenZipDir'. Pass -SevenZipDir."
    }

    # Warn about methods the installed 7-Zip does not know yet.
    $SevenZipExe = Join-Path $SevenZipDir '7z.exe'
    if (Test-Path $SevenZipExe) {
        $CodecInfo = (& $SevenZipExe i) -join "`n"
        foreach ($Name in ($Entries.Method | Sort-Object -Unique)) {
            if ($CodecInfo -notmatch [regex]::Escape($Name)) {
                Write-Warning ("Method '$Name' is not registered in $SevenZipExe. " +
                    'Run scripts\install.ps1 from an elevated PowerShell first, or ' +
                    'the menu entry will fail.')
            }
        }
    }

    $null = New-Item -Path $ParentKey -Force
    Set-ItemProperty -Path $ParentKey -Name MUIVerb -Value $MenuName
    Set-ItemProperty -Path $ParentKey -Name Icon -Value "`"$SevenZipG`""
    Set-ItemProperty -Path $ParentKey -Name SubCommands -Value ($Entries.Id -join ';')

    foreach ($Entry in $Entries) {
        $IdKey = "$CommandStoreKey\$($Entry.Id)"
        $null = New-Item -Path "$IdKey\command" -Force
        Set-Item -Path $IdKey -Value $Entry.Label
        Set-Item -Path "$IdKey\command" -Value (Get-ArchiveCommand $Entry)
    }

    Write-Host "Installed the '$MenuName' context menu for files and folders."
    Write-Host 'On Windows 11, look under "Show more options" (Shift+F10).'
    Write-Host 'Remove again with: scripts\context-menu.ps1 -Uninstall'
}
