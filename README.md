# Extra codec DLLs for 7-Zip: Zstandard and FastLZMA2

Two Windows external-codec DLLs for 7-Zip:

| DLL | Method name | Method ID | What it is |
|---|---|---:|---|
| `ZstdCodec.dll` | `Zstandard` | `0x4F71101` | zstd encoder + decoder over the streaming libzstd API |
| `FastLzma2Codec.dll` | `FastLZMA2` | `0x21` (LZMA2) | fast-lzma2 encoder emitting **standard LZMA2** streams |

## Why this exists

7-Zip's Add-to-archive dialog only lists an external codec in the
Compression-method drop-down when the codec reports an encoder, exactly one
stream, and an explicit `kIsFilter = false` property. Popular codec packs
(for example tc4shell's Modern7z) predate that last requirement — `7z i`
shows their codecs as `ED*`, where `*` means "kIsFilter not reported" — so
their methods never appear in the drop-down and are usable only from the
command line, and their separate `.zst` archive *format* appears for
single files only, never folders. These DLLs register the same engines in a
way that passes the drop-down gate (`7z i` shows them as `ED` / `E` with no
`*`), so both methods can be picked in the GUI when compressing folders
into `.7z` archives.

## Compatibility

- `Zstandard` uses the method ID and raw-zstd-frame stream layout
  established by the 7-Zip-zstd project, and stores/accepts the ecosystem's
  `{version, level}` coder properties. Archives interoperate in both
  directions with Modern7z and 7-Zip ZS builds (verified against Modern7z
  on 7-Zip 26.01).
- `FastLZMA2` archives are plain LZMA2 to any consumer: **stock 7-Zip
  extracts them with no codec DLLs installed** (verified). The DLL registers
  no decoder; 7-Zip prefers internal codecs when resolving by ID, so the
  built-in LZMA2 encoder and decoder are unaffected.

## Build

Prerequisites: Visual Studio 2022+ with C++, CMake 3.24+, and source trees
for [ip7z/7zip](https://github.com/ip7z/7zip) (tag matching your installed
7-Zip), [facebook/zstd](https://github.com/facebook/zstd) (tag `v1.5.7`),
and [conor42/fast-lzma2](https://github.com/conor42/fast-lzma2) (tag
`v1.0.1`). Then:

```powershell
.\scripts\build.ps1 `
  -SevenZipSource D:\path\to\7zip `
  -ZstdSource D:\path\to\zstd `
  -Fl2Source D:\path\to\fast-lzma2 `
  -Architecture x64
```

Outputs land in `build-x64\bin\Release\`.

## Install

From an elevated PowerShell (Program Files needs admin):

```powershell
.\scripts\install.ps1
& "$env:ProgramFiles\7-Zip\7z.exe" i | Select-String "Zstandard|FastLZMA2"
```

Both methods then appear in the Add-to-archive Compression-method
drop-down for the `7z` format (files and folders alike) and work from the
command line:

```powershell
7z a out.7z myfolder\ -m0=Zstandard
7z a out.7z myfolder\ -m0=FastLZMA2 -mmt=8
```

## Levels and options

The GUI's compression-level selector does not reach external codecs; the
defaults below apply when a method is picked in the drop-down. To set a
level, use the dialog's Parameters field or the command line:

- `Zstandard`: `x=1..22`, default `17` (the ecosystem's "Normal").
  Example parameter field: `0=Zstandard:x=19`. Multithreads via `-mmt=N`.
- `FastLZMA2`: `x=1..10`, default `6`; also accepts `d=<dictionary size>`.
  Multithreads via `-mmt=N`. Dictionary is automatically reduced for small
  inputs, and the LZMA2 dictionary property byte always matches.

## Test

```powershell
.\scripts\smoke-test.ps1                       # against the installed 7-Zip
.\scripts\smoke-test.ps1 -StockSevenZip C:\path\to\plain\7z.exe   # + stock-extract proof
```

Licensing: see [LICENSE-NOTICE.md](LICENSE-NOTICE.md).
