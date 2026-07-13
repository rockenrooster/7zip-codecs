# Licensing notes

- **zstd** (facebook/zstd) is dual-licensed BSD-3-Clause / GPLv2; this
  project uses it under BSD-3-Clause. The library is statically linked into
  `ZstdCodec.dll`.
- **fast-lzma2** (conor42/fast-lzma2) is licensed BSD-3-Clause (see its
  `LICENSE`), with parts dual-licensed as described in its `COPYING`. The
  library is statically linked into `FastLzma2Codec.dll`.
- The build compiles `CodecExports.cpp` and `DllExportsCompress.cpp` from the
  separately obtained official 7-Zip source tree into each DLL. 7-Zip has its
  own license terms, including LGPL-covered code. Keep the corresponding
  7-Zip source/version and this buildable glue available with any binary
  distribution, and review the official 7-Zip license for your distribution
  model. This note is not legal advice.

No 7-Zip, zstd, or fast-lzma2 source file is copied into this repository.
