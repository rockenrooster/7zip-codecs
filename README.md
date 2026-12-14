# 7zip-codecs: external codec DLLs for 7-Zip

**Adds Zstandard, Fast LZMA2, Density and ZPAQ compression to the normal 7-Zip for Windows.** Install four DLLs and
the new methods appear in 7-Zip's **Add to Archive** dialog and on its command line, next to LZMA2 and the rest.

<p align="center">
  <img src="docs/images/compression-methods.png" width="630" alt="7-Zip's Add to Archive dialog with the Compression method list open: LZMA2, LZMA, PPMd, BZip2, then Density1, Density5, Density9, FastLZMA2, Zpaq1 to Zpaq5 and Zstandard">
</p>

There are no prebuilt downloads yet: [build](#build) the DLLs, then [install](#install) them into 7-Zip's `Codecs`
folder. Archives made with `FastLZMA2` open in any stock 7-Zip; the other methods need the DLLs to extract (see
[Compatibility notes](#compatibility-notes)).

Four Windows external-codec DLLs for 7-Zip, built from one CMake project:

| DLL | Method name(s) | Method ID(s) | Engine |
|---|---|---:|---|
| `ZstdCodec.dll` | `Zstandard` | `0x4F71101` | zstd (streaming, encoder + decoder) |
| `FastLzma2Codec.dll` | `FastLZMA2` | `0x21` (LZMA2) | fast-lzma2 encoder emitting **standard LZMA2** streams |
| `DensityCodec.dll` | `Density1` / `Density5` / `Density9` (Chameleon / Cheetah / Lion) | `0x3F3CEFAE0460000{1,2,3}` | Density (Rust) via a framed 4 MiB chunk stream |
| `ZpaqCodec.dll` | `Zpaq1` … `Zpaq5` | `0x3F6AB3E446D1000{1..5}` | libzpaq levels 1–5 via a framed 4 MiB chunk stream |

All methods appear in 7-Zip's Add-to-archive **Compression method** drop-down
for the `7z` format (files and folders): each codec reports an encoder,
exactly one stream, and an explicit `kIsFilter = false`, which is the gate
the dialog applies to external codecs. `7z i` must show them as `ED`/`E `
with no `*`.

## Compatibility notes

- `Zstandard` uses the method ID, raw-frame layout, and `{version, level}`
  coder properties established by the 7-Zip-zstd project; archives
  interoperate both directions with Modern7z / 7-Zip ZS builds.
- `FastLZMA2` archives are plain LZMA2: **stock 7-Zip extracts them with no
  codec DLLs installed**. No decoder is registered; the built-in LZMA2
  encoder/decoder are unaffected.
- `Density*` and `Zpaq*` use private method IDs and framing documented in
  [density-codec/FORMAT.md](density-codec/FORMAT.md) and
  [zpaq-codec/FORMAT.md](zpaq-codec/FORMAT.md). Archives using them need the
  matching DLL installed to extract. Frames are independent, so memory stays
  bounded and solid archives support partial extraction; see the FORMAT files
  before distributing archives.

## Prerequisites and layout

- Windows 10+, Visual Studio 2022+ with **Desktop development with C++**,
  CMake 3.24+, and (for the Density bridge) stable Rust with `rustup`.
- Source trees, by default expected as siblings of this repo:

```text
DevFolder/
  7zip-codecs/                   this repo
  Density/                       github.com/rockenrooster/density
  zpaq/                          github.com/rockenrooster/zpaq-gui (libzpaq.h/.cpp)
  _external/
    7zip-26.01/                  github.com/ip7z/7zip @ 26.01 (match your 7-Zip)
    zstd-1.5.7/                  github.com/facebook/zstd @ v1.5.7
    fast-lzma2-1.0.1/            github.com/conor42/fast-lzma2 @ v1.0.1
```

Every location can be overridden: `scripts\build.ps1` takes
`-SevenZipSource`, `-ZstdSource`, `-Fl2Source`, `-DensitySource`, and
`-ZpaqSource` (CMake cache variables of the same spirit exist for direct
CMake use). The Density Rust bridge additionally hardcodes the sibling
path in [density-codec/rust/Cargo.toml](density-codec/rust/Cargo.toml);
edit it if your Density checkout lives elsewhere.

## Build

```powershell
cd 7zip-codecs
.\scripts\build.ps1                # defaults to the sibling layout above
```

Outputs land in `build-x64\bin\Release\` (four DLLs). `-Architecture Win32`
or `ARM64` cross-builds (ARM64 zpaq uses the ZPAQL interpreter, `NOJIT`).

## Install

From an elevated PowerShell (Program Files needs admin):

```powershell
.\scripts\install.ps1
```

Then verify: `& "$env:ProgramFiles\7-Zip\7z.exe" i | Select-String "Zstandard|FastLZMA2|Density|Zpaq"`

## Use

```powershell
7z a out.7z myfolder\ -m0=Zstandard          # or any method name from the table
7z a out.7z myfolder\ -m0=FastLZMA2 -mmt=8
7z a out.7z myfolder\ -m0=Density5           # Density: 1 fastest, 5 mid, 9 best ratio
7z a out.7z myfolder\ -m0=Zpaq2
```

Levels: for the `7z` format, 7-Zip forwards the GUI **Compression level**
drop-down (Store 0, Fastest 1, Fast 3, Normal 5, Maximum 7, Ultra 9) to
every selected coder, external ones included — so the drop-down *does*
drive `Zstandard` and `FastLZMA2`, but GUI Ultra means zstd level 9, not
22. The full ranges are `x=1..22` for `Zstandard` (default 17 when no
level is given) and `x=1..10` for `FastLZMA2` (default 6; also
`d=<dict size>`), reachable from the CLI (`-mx=19` or
`-m0=Zstandard:x=19`) or the dialog's **Parameters** field (`x=19`).
`Density*` and `Zpaq*` take no level property: the choice is baked into
the method name, a GUI level pick is skipped as an optional property, and
an explicit `-m0=Density5:x=7` is rejected. `-mmt` reaches `Zstandard`
and `FastLZMA2`.

## Explorer context-menu presets (optional)

A cascading **7-Zip ext** menu — it sorts directly under the official
**7-Zip** entry — with "Add to archive..." presets for files and folders,
built on Explorer's CommandStore. Install by importing
[scripts/7z-ext.reg](scripts/7z-ext.reg) or by running
`scripts\context-menu.ps1` from an **elevated** PowerShell (the
CommandStore lives under HKLM); remove with `scripts\7z-ext-remove.reg`
or `context-menu.ps1 -Uninstall`. Both .reg files are generated from the
preset table inside the script — edit the table, then
`context-menu.ps1 -Export` regenerates them.

| Entries | Command core | Archive |
|---|---|---|
| Fast LZMA2 | `-m0=BCJ -m1=FastLZMA2:x=10` | `<name>.7z` |
| ZSTD Normal / Max -14 / Ultra -22 | `-m0=BCJ -m1=Zstandard:x=1/14/22` | `<name>.7z` |
| Density Fast / Normal / Max | `-m0=Density1/5/9` | `<name>.dense` |
| Zpaq Fast / Normal / Max | `-m0=Zpaq1/3/5` | `<name>.7z` |

Every entry produces a 7z container via `7zG.exe`; the `.dense` extension
is cosmetic (7-Zip identifies the container by signature, and its Extract
entries still appear for unknown extensions). The codec DLLs must be
installed first. On Windows 11 the menu is in the classic layer ("Show
more options" / Shift+F10). Multi-selection archives each item separately
(7-Zip's own "Add to" combines instead).

## Test

```powershell
.\scripts\smoke-test.ps1                                    # default method set
.\scripts\smoke-test.ps1 -Methods Zpaq4,Zpaq5               # the slow ones
.\scripts\smoke-test.ps1 -StockSevenZip C:\path\to\plain\7z.exe   # + stock-extract proof
```

Licensing: see [LICENSE-NOTICE.md](LICENSE-NOTICE.md).
