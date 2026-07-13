#ifndef FLZMA2_7ZIP_ENCODER_H
#define FLZMA2_7ZIP_ENCODER_H

#include "Common/MyCom.h"
#include "7zip/ICoder.h"

#include <fast-lzma2.h>

namespace NFlzma2_7z {

Z7_CLASS_IMP_COM_4(
    CFlzma2Encoder,
    ICompressCoder,
    ICompressSetCoderProperties,
    ICompressWriteCoderProperties,
    ICompressSetCoderMt)
  FL2_CStream *_fcs = nullptr;
  UInt32 _fcsThreads = 0;   // thread count _fcs was created with, 0 = none yet
  UInt32 _level;
  UInt32 _numThreads = 1;
  UInt64 _dictSize = 0;     // 0 = use the level's default
  UInt64 _reduceSize = 0;   // 0 = unknown input size

  HRESULT EnsureStream();

public:
  CFlzma2Encoder();
  ~CFlzma2Encoder();
};

}  // namespace NFlzma2_7z

#endif
