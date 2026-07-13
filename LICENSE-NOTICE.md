# Licensing notes

- **zstd** (facebook/zstd) is dual-licensed BSD-3-Clause / GPLv2; this
  project uses it under BSD-3-Clause. Statically linked into
  `ZstdCodec.dll`.
- **fast-lzma2** (conor42/fast-lzma2) is licensed BSD-3-Clause (see its
  `LICENSE`), with parts dual-licensed as described in its `COPYING`.
  Statically linked into `FastLzma2Codec.dll`.
- **Density** (rockenrooster/density) is licensed `MIT OR Apache-2.0`. The
  Rust bridge in `density-codec/rust` is intended to stay under the same
  dual-license terms. Statically linked into `DensityCodec.dll`.
- **libzpaq** (from zpaq 7.15) is public domain, except the portion of
  `libzpaq.cpp` identified as `divsufsort.c` from libdivsufsort-lite, which
  carries its own permissive license embedded in the file. Compiled into
  `ZpaqCodec.dll`.
- The build compiles `CodecExports.cpp` and `DllExportsCompress.cpp` from the
  separately obtained official 7-Zip source tree into each DLL. 7-Zip has its
  own license terms, including LGPL-covered code. Keep the corresponding
  7-Zip source/version and this buildable glue available with any binary
  distribution, and review the official 7-Zip license for your distribution
  model. This note is not legal advice.

No 7-Zip, zstd, fast-lzma2, Density, or zpaq source file is copied into this
repository.
