<#
Adds (or removes) per-user Explorer context-menu presets that compress the
right-clicked file or folder into "<name>.7z" using the codecs from this
repo. Everything lives under HKCU\Software\Classes, so no admin rights are
needed, but the codec DLLs themselves must already be installed (elevated
scripts\install.ps1) or the menu entries will fail with "unsupported method".

Notes:
- On Windows 11 the entries appear in the classic context menu: press
  Shift+F10 or pick "Show more options" (unless the classic menu is enabled
  system-wide).
- Explorer runs static verbs once per selected item, so multi-selection
  creates one archive per item; 7-Zip's own "Add to" combines the selection
  instead. Use "Add to archive..." for combined archives.
#>
[CmdletBinding()]
param(
    [switch]$Install,
    [switch]$Uninstall,

    # Put all presets directly in one submenu ("Zstandard - Fast ...")
    # instead of per-codec submenus, for Windows builds that don't render
    # nested cascading menus.
    [switch]$Flat,

    [string]$SevenZipDir = "$env:ProgramFiles\7-Zip"
)

$ErrorActionPreference = 'Stop'

# AllFilesystemObjects covers files and folders with one registration.
$BaseKey = 'HKCU:\Software\Classes\AllFilesystemObjects\shell\7zipCodecPresets'
$SevenZipG = Join-Path $SevenZipDir '7zG.exe'

$Groups = @(
    @{ Key = '010'; Name = 'Zstandard'; Presets = @(
        @{ Key = '010'; Label = 'Fast (level 3)';    Spec = 'Zstandard:x=3' },
        @{ Key = '020'; Label = 'Normal (level 17)'; Spec = 'Zstandard:x=17' },
        @{ Key = '030'; Label = 'Max (level 22)';    Spec = 'Zstandard:x=22' }) },
    @{ Key = '020'; Name = 'FastLZMA2'; Presets = @(
        @{ Key = '010'; Label = 'Fast (level 3)';    Spec = 'FastLZMA2:x=3' },
        @{ Key = '020'; Label = 'Normal (level 6)';  Spec = 'FastLZMA2:x=6' },
        @{ Key = '030'; Label = 'Max (level 10)';    Spec = 'FastLZMA2:x=10' }) },
    @{ Key = '030'; Name = 'Density'; Presets = @(
        @{ Key = '010'; Label = 'Fastest (Density1, Chameleon)'; Spec = 'Density1' },
        @{ Key = '020'; Label = 'Balanced (Density5, Cheetah)';  Spec = 'Density5' },
        @{ Key = '030'; Label = 'Best (Density9, Lion)';         Spec = 'Density9' }) },
    @{ Key = '040'; Name = 'Zpaq'; Presets = @(
        @{ Key = '010'; Label = 'Fast (Zpaq1)';           Spec = 'Zpaq1' },
        @{ Key = '020'; Label = 'Normal (Zpaq3)';         Spec = 'Zpaq3' },
        @{ Key = '030'; Label = 'Max (Zpaq5, very slow)'; Spec = 'Zpaq5' }) }
)

if (-not $Install -and -not $Uninstall) {
    $Install = $true
}

if ($Uninstall) {
    if (Test-Path $BaseKey) {
        Remove-Item -Path $BaseKey -Recurse -Force -Confirm:$false
        Write-Host "Removed context-menu presets ($BaseKey)."
    } else {
        Write-Host 'Nothing to remove: the presets are not installed.'
    }
    return
}

if (-not (Test-Path $SevenZipG)) {
    throw "7zG.exe not found in '$SevenZipDir'. Pass -SevenZipDir."
}

# Warn about methods the installed 7-Zip does not know yet.
$SevenZipExe = Join-Path $SevenZipDir '7z.exe'
if (Test-Path $SevenZipExe) {
    $CodecInfo = (& $SevenZipExe i) -join "`n"
    $MethodNames = @($Groups.Presets.Spec | ForEach-Object { ($_ -split ':')[0] } |
        Sort-Object -Unique)
    foreach ($Name in $MethodNames) {
        if ($CodecInfo -notmatch [regex]::Escape($Name)) {
            Write-Warning ("Method '$Name' is not registered in $SevenZipExe. " +
                'Run scripts\install.ps1 from an elevated PowerShell first, or ' +
                'the menu entry will fail.')
        }
    }
}

# Idempotent: rebuild the whole key from scratch.
if (Test-Path $BaseKey) {
    Remove-Item -Path $BaseKey -Recurse -Force -Confirm:$false
}

$null = New-Item -Path $BaseKey -Force
Set-ItemProperty -Path $BaseKey -Name MUIVerb -Value '7-Zip codec presets'
Set-ItemProperty -Path $BaseKey -Name Icon -Value "`"$SevenZipG`""
Set-ItemProperty -Path $BaseKey -Name SubCommands -Value ''

foreach ($Group in $Groups) {
    $ParentKey = $BaseKey
    if (-not $Flat) {
        $ParentKey = Join-Path $BaseKey "shell\$($Group.Key)"
        $null = New-Item -Path $ParentKey -Force
        Set-ItemProperty -Path $ParentKey -Name MUIVerb -Value $Group.Name
        Set-ItemProperty -Path $ParentKey -Name SubCommands -Value ''
    }
    foreach ($Preset in $Group.Presets) {
        $KeyName = if ($Flat) { "$($Group.Key)$($Preset.Key)" } else { $Preset.Key }
        $Label = if ($Flat) { "$($Group.Name) - $($Preset.Label)" } else { $Preset.Label }
        $LeafKey = Join-Path $ParentKey "shell\$KeyName"
        $CommandKey = Join-Path $LeafKey 'command'
        $null = New-Item -Path $CommandKey -Force
        Set-ItemProperty -Path $LeafKey -Name MUIVerb -Value $Label
        # %1 is the right-clicked file or folder; the archive lands next to it.
        Set-Item -Path $CommandKey -Value ("`"$SevenZipG`" a -t7z -m0=$($Preset.Spec) -- `"%1.7z`" `"%1`"")
    }
}

Write-Host "Installed '7-Zip codec presets' context menu for files and folders."
Write-Host 'On Windows 11, look under "Show more options" (Shift+F10).'
Write-Host 'Remove again with: scripts\context-menu.ps1 -Uninstall'
