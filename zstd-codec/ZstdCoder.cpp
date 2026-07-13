#include "ZstdCoder.h"

#include "SevenZipStreams.h"

#include <vector>

namespace NZstd7z {
namespace {

using NCodecCommon::ReadUpTo;
using NCodecCommon::ReportProgress;
using NCodecCommon::WriteAll;

// Matches the "Normal" level used by the 7-Zip-zstd ecosystem, which maps the
// dialog's Normal preset to zstd level 17.
constexpr UInt32 kDefaultLevel = 17;

// Permit the largest window the format allows (2 GiB) so archives produced by
// other zstd codec builds with long-distance matching still extract. This is
// no more permissive than 7-Zip's built-in LZMA2 dictionary limits.
constexpr UInt32 kMaxWindowLog = 31;

}  // namespace

CZstdEncoder::CZstdEncoder() : _level(kDefaultLevel) {}

CZstdEncoder::~CZstdEncoder() {
  if (_cctx)
    ZSTD_freeCCtx(_cctx);
}

Z7_COM7F_IMF(CZstdEncoder::SetCoderProperties(
    const PROPID *prop_ids, const PROPVARIANT *props, UInt32 num_props)) {
  for (UInt32 i = 0; i < num_props; i++) {
    const PROPVARIANT &prop = props[i];
    switch (prop_ids[i]) {
      case NCoderPropID::kLevel: {
        if (prop.vt != VT_UI4)
          return E_INVALIDARG;
        UInt32 level = prop.ulVal;
        if (level < 1)
          level = 1;
        const UInt32 max_level = static_cast<UInt32>(ZSTD_maxCLevel());
        if (level > max_level)
          level = max_level;
        _level = level;
        break;
      }
      case NCoderPropID::kNumThreads: {
        if (prop.vt != VT_UI4)
          return E_INVALIDARG;
        _numThreads = prop.ulVal;
        break;
      }
      // Size hints the 7z handler may pass; zstd needs no action for them.
      case NCoderPropID::kReduceSize:
      case NCoderPropID::kExpectedDataSize:
      case NCoderPropID::kDictionarySize:
        break;
      // The 7z handler stamps optional props (kNumThreadGroups, ...) onto
      // every method; only PROPIDs it injects can reach here, so ignore
      // unknown ones instead of failing the whole archive operation.
      default:
        break;
    }
  }
  return S_OK;
}

Z7_COM7F_IMF(CZstdEncoder::SetNumberOfThreads(UInt32 num_threads)) {
  _numThreads = num_threads == 0 ? 1 : num_threads;
  return S_OK;
}

// The 7-Zip-zstd ecosystem stores {version major, version minor, level} as
// coder properties; its decoders reject archives without them.
Z7_COM7F_IMF(CZstdEncoder::WriteCoderProperties(
    ISequentialOutStream *out_stream)) {
  if (!out_stream)
    return E_INVALIDARG;
  const Byte props[3] = {
      static_cast<Byte>(ZSTD_VERSION_MAJOR),
      static_cast<Byte>(ZSTD_VERSION_MINOR),
      static_cast<Byte>(_level)};
  UInt64 written = 0;
  return WriteAll(out_stream, props, sizeof(props), written);
}

Z7_COM7F_IMF(CZstdEncoder::Code(
    ISequentialInStream *in_stream,
    ISequentialOutStream *out_stream,
    const UInt64 * /* in_size */,
    const UInt64 * /* out_size */,
    ICompressProgressInfo *progress)) {
  if (!in_stream || !out_stream)
    return E_INVALIDARG;
  try {
    if (!_cctx) {
      _cctx = ZSTD_createCCtx();
      if (!_cctx)
        return E_OUTOFMEMORY;
    }
    ZSTD_CCtx_reset(_cctx, ZSTD_reset_session_and_parameters);
    if (ZSTD_isError(ZSTD_CCtx_setParameter(
            _cctx, ZSTD_c_compressionLevel, static_cast<int>(_level))))
      return E_FAIL;
    if (_numThreads > 1) {
      // Worker availability is a soft requirement; fall back silently if the
      // build lacks multithreading.
      ZSTD_CCtx_setParameter(
          _cctx, ZSTD_c_nbWorkers, static_cast<int>(_numThreads));
    }

    std::vector<Byte> input(ZSTD_CStreamInSize());
    std::vector<Byte> output(ZSTD_CStreamOutSize());

    UInt64 input_processed = 0;
    UInt64 output_processed = 0;

    for (;;) {
      UInt32 input_size = 0;
      const HRESULT result = ReadUpTo(
          in_stream, input.data(), static_cast<UInt32>(input.size()),
          input_size, input_processed);
      if (result != S_OK)
        return result;
      const bool last_chunk = input_size < input.size();
      const ZSTD_EndDirective mode =
          last_chunk ? ZSTD_e_end : ZSTD_e_continue;

      ZSTD_inBuffer in_buffer = {input.data(), input_size, 0};
      for (;;) {
        ZSTD_outBuffer out_buffer = {output.data(), output.size(), 0};
        const size_t remaining =
            ZSTD_compressStream2(_cctx, &out_buffer, &in_buffer, mode);
        if (ZSTD_isError(remaining))
          return E_FAIL;
        if (out_buffer.pos != 0) {
          const HRESULT write_result = WriteAll(
              out_stream, output.data(), out_buffer.pos, output_processed);
          if (write_result != S_OK)
            return write_result;
        }
        const bool done = last_chunk
            ? (remaining == 0)
            : (in_buffer.pos == in_buffer.size);
        if (done)
          break;
      }

      const HRESULT progress_result =
          ReportProgress(progress, input_processed, output_processed);
      if (progress_result != S_OK)
        return progress_result;
      if (last_chunk)
        return S_OK;
    }
  } catch (const std::bad_alloc &) {
    return E_OUTOFMEMORY;
  } catch (...) {
    return E_FAIL;
  }
}

CZstdDecoder::CZstdDecoder() = default;

CZstdDecoder::~CZstdDecoder() {
  if (_dctx)
    ZSTD_freeDCtx(_dctx);
}

// Everything a zstd frame needs is in the frame itself, so the stored coder
// properties (version and level from this or another zstd plugin) are only
// validated for plausible size, never required.
Z7_COM7F_IMF(CZstdDecoder::SetDecoderProperties2(
    const Byte * /* props */, UInt32 size)) {
  return size <= 16 ? S_OK : E_NOTIMPL;
}

Z7_COM7F_IMF(CZstdDecoder::SetFinishMode(UInt32 finish_mode)) {
  _finishMode = finish_mode != 0;
  return S_OK;
}

Z7_COM7F_IMF(CZstdDecoder::Code(
    ISequentialInStream *in_stream,
    ISequentialOutStream *out_stream,
    const UInt64 *in_size,
    const UInt64 *out_size,
    ICompressProgressInfo *progress)) {
  if (!in_stream || !out_stream)
    return E_INVALIDARG;
  try {
    if (!_dctx) {
      _dctx = ZSTD_createDCtx();
      if (!_dctx)
        return E_OUTOFMEMORY;
    }
    ZSTD_DCtx_reset(_dctx, ZSTD_reset_session_and_parameters);
    ZSTD_DCtx_setParameter(_dctx, ZSTD_d_windowLogMax, kMaxWindowLog);

    std::vector<Byte> input(ZSTD_DStreamInSize());
    std::vector<Byte> output(ZSTD_DStreamOutSize());

    UInt64 input_processed = 0;
    UInt64 output_processed = 0;

    // Nonzero while inside a frame; a stream may hold several frames.
    size_t frame_pending = 0;

    for (;;) {
      if (!_finishMode && out_size && output_processed == *out_size)
        return ReportProgress(progress, input_processed, output_processed);

      UInt32 input_size = 0;
      const HRESULT result = ReadUpTo(
          in_stream, input.data(), static_cast<UInt32>(input.size()),
          input_size, input_processed);
      if (result != S_OK)
        return result;
      if (input_size == 0)
        break;

      ZSTD_inBuffer in_buffer = {input.data(), input_size, 0};
      while (in_buffer.pos < in_buffer.size) {
        ZSTD_outBuffer out_buffer = {output.data(), output.size(), 0};
        frame_pending =
            ZSTD_decompressStream(_dctx, &out_buffer, &in_buffer);
        if (ZSTD_isError(frame_pending))
          return S_FALSE;

        size_t write_size = out_buffer.pos;
        bool stop_after_write = false;
        if (out_size) {
          if (output_processed > *out_size)
            return S_FALSE;
          const UInt64 remaining = *out_size - output_processed;
          if (static_cast<UInt64>(write_size) > remaining) {
            if (_finishMode)
              return S_FALSE;
            write_size = static_cast<size_t>(remaining);
            stop_after_write = true;
          }
        }
        if (write_size != 0) {
          const HRESULT write_result = WriteAll(
              out_stream, output.data(), write_size, output_processed);
          if (write_result != S_OK)
            return write_result;
        }
        if (stop_after_write ||
            (!_finishMode && out_size && output_processed == *out_size))
          return ReportProgress(progress, input_processed, output_processed);
      }

      const HRESULT progress_result =
          ReportProgress(progress, input_processed, output_processed);
      if (progress_result != S_OK)
        return progress_result;
    }

    // Input ended: it must not stop in the middle of a frame.
    if (frame_pending != 0)
      return S_FALSE;
    if (out_size && output_processed != *out_size)
      return S_FALSE;
    if (in_size && input_processed != *in_size)
      return S_FALSE;
    return ReportProgress(progress, input_processed, output_processed);
  } catch (const std::bad_alloc &) {
    return E_OUTOFMEMORY;
  } catch (...) {
    return S_FALSE;
  }
}

}  // namespace NZstd7z
