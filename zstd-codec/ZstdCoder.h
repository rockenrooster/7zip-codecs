#ifndef ZSTD_7ZIP_CODER_H
#define ZSTD_7ZIP_CODER_H

#include "Common/MyCom.h"
#include "7zip/ICoder.h"

#include <zstd.h>

namespace NZstd7z {

Z7_CLASS_IMP_COM_4(
    CZstdEncoder,
    ICompressCoder,
    ICompressSetCoderProperties,
    ICompressWriteCoderProperties,
    ICompressSetCoderMt)
  ZSTD_CCtx *_cctx = nullptr;
  UInt32 _level;
  UInt32 _numThreads = 1;

public:
  CZstdEncoder();
  ~CZstdEncoder();
};

Z7_CLASS_IMP_COM_3(
    CZstdDecoder,
    ICompressCoder,
    ICompressSetDecoderProperties2,
    ICompressSetFinishMode)
  ZSTD_DCtx *_dctx = nullptr;
  bool _finishMode = false;

public:
  CZstdDecoder();
  ~CZstdDecoder();
};

}  // namespace NZstd7z

#endif
