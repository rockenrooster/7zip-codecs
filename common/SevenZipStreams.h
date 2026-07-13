// Shared ISequentialInStream/ISequentialOutStream helpers for the codec DLLs.
#ifndef SEVENZIP_CODECS_STREAMS_H
#define SEVENZIP_CODECS_STREAMS_H

#include "7zip/ICoder.h"

namespace NCodecCommon {

inline HRESULT ReadUpTo(ISequentialInStream *stream,
                        Byte *buffer,
                        UInt32 capacity,
                        UInt32 &size,
                        UInt64 &processed_total) {
  size = 0;
  while (size < capacity) {
    UInt32 processed = 0;
    const UInt32 remaining = capacity - size;
    const HRESULT result = stream->Read(buffer + size, remaining, &processed);
    if (processed > remaining)
      return E_FAIL;

    size += processed;
    processed_total += processed;

    if (result != S_OK)
      return result;
    if (processed == 0)
      return S_OK;
  }
  return S_OK;
}

inline HRESULT WriteAll(ISequentialOutStream *stream,
                        const Byte *buffer,
                        size_t size,
                        UInt64 &processed_total) {
  size_t position = 0;
  while (position < size) {
    UInt32 processed = 0;
    const size_t remaining = size - position;
    const UInt32 request = remaining > 0xFFFFFFFFu
        ? 0xFFFFFFFFu
        : static_cast<UInt32>(remaining);
    const HRESULT result = stream->Write(buffer + position, request, &processed);
    if (processed > request)
      return E_FAIL;

    position += processed;
    processed_total += processed;

    if (result != S_OK)
      return result;
    if (processed == 0)
      return E_FAIL;
  }
  return S_OK;
}

inline HRESULT ReportProgress(ICompressProgressInfo *progress,
                              const UInt64 &input_size,
                              const UInt64 &output_size) {
  return progress ? progress->SetRatioInfo(&input_size, &output_size) : S_OK;
}

}  // namespace NCodecCommon

#endif
