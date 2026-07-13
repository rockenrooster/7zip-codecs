#include "Flzma2Encoder.h"

#include "SevenZipStreams.h"

#include <vector>

namespace NFlzma2_7z {
namespace {

using NCodecCommon::ReadUpTo;
using NCodecCommon::ReportProgress;
using NCodecCommon::WriteAll;

constexpr UInt32 kDefaultLevel = 6;  // FL2_CLEVEL_DEFAULT
constexpr UInt32 kInputChunk = 1 << 20;
constexpr UInt32 kOutputChunk = 1 << 20;

}  // namespace

CFlzma2Encoder::CFlzma2Encoder() : _level(kDefaultLevel) {}

CFlzma2Encoder::~CFlzma2Encoder() {
  if (_fcs)
    FL2_freeCStream(_fcs);
}

HRESULT CFlzma2Encoder::EnsureStream() {
  const UInt32 want_threads = _numThreads == 0 ? 1 : _numThreads;
  if (_fcs && _fcsThreads != want_threads) {
    FL2_freeCStream(_fcs);
    _fcs = nullptr;
  }
  if (!_fcs) {
    _fcs = want_threads > 1
        ? FL2_createCStreamMt(want_threads, 0)
        : FL2_createCStream();
    if (!_fcs)
      return E_OUTOFMEMORY;
    _fcsThreads = want_threads;
  }

  if (FL2_isError(FL2_CCtx_setParameter(
          _fcs, FL2_p_compressionLevel, _level)))
    return E_FAIL;

  UInt64 dict_size = _dictSize;
  if (dict_size == 0) {
    const size_t level_dict =
        FL2_CCtx_getParameter(_fcs, FL2_p_dictionarySize);
    if (FL2_isError(level_dict))
      return E_FAIL;
    dict_size = level_dict;
  }
  // Never allocate a dictionary larger than the input the handler announced.
  if (_reduceSize != 0 && _reduceSize < dict_size)
    dict_size = _reduceSize;
  if (dict_size < FL2_DICTSIZE_MIN)
    dict_size = FL2_DICTSIZE_MIN;
  if (dict_size > FL2_DICTSIZE_MAX)
    dict_size = FL2_DICTSIZE_MAX;
  if (FL2_isError(FL2_CCtx_setParameter(
          _fcs, FL2_p_dictionarySize, static_cast<size_t>(dict_size))))
    return E_FAIL;

  // 7-Zip stores the dictionary property byte in the archive header and the
  // built-in LZMA2 decoder tolerates no trailer, so the stream itself must
  // carry neither the property byte nor fast-lzma2's optional xxhash.
  if (FL2_isError(FL2_CCtx_setParameter(_fcs, FL2_p_omitProperties, 1)))
    return E_FAIL;
#ifndef NO_XXHASH
  if (FL2_isError(FL2_CCtx_setParameter(_fcs, FL2_p_doXXHash, 0)))
    return E_FAIL;
#endif
  return S_OK;
}

Z7_COM7F_IMF(CFlzma2Encoder::SetCoderProperties(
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
        const UInt32 max_level = static_cast<UInt32>(FL2_maxCLevel());
        if (level > max_level)
          level = max_level;
        _level = level;
        break;
      }
      case NCoderPropID::kDictionarySize: {
        if (prop.vt == VT_UI4)
          _dictSize = prop.ulVal;
        else if (prop.vt == VT_UI8)
          _dictSize = prop.uhVal.QuadPart;
        else
          return E_INVALIDARG;
        break;
      }
      case NCoderPropID::kReduceSize: {
        if (prop.vt == VT_UI4)
          _reduceSize = prop.ulVal;
        else if (prop.vt == VT_UI8)
          _reduceSize = prop.uhVal.QuadPart;
        else
          return E_INVALIDARG;
        break;
      }
      case NCoderPropID::kNumThreads: {
        if (prop.vt != VT_UI4)
          return E_INVALIDARG;
        _numThreads = prop.ulVal;
        break;
      }
      case NCoderPropID::kExpectedDataSize:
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

Z7_COM7F_IMF(CFlzma2Encoder::SetNumberOfThreads(UInt32 num_threads)) {
  _numThreads = num_threads == 0 ? 1 : num_threads;
  return S_OK;
}

Z7_COM7F_IMF(CFlzma2Encoder::WriteCoderProperties(
    ISequentialOutStream *out_stream)) {
  if (!out_stream)
    return E_INVALIDARG;
  const HRESULT result = EnsureStream();
  if (result != S_OK)
    return result;
  const Byte prop = FL2_getCCtxDictProp(_fcs);
  UInt64 written = 0;
  return WriteAll(out_stream, &prop, 1, written);
}

Z7_COM7F_IMF(CFlzma2Encoder::Code(
    ISequentialInStream *in_stream,
    ISequentialOutStream *out_stream,
    const UInt64 * /* in_size */,
    const UInt64 * /* out_size */,
    ICompressProgressInfo *progress)) {
  if (!in_stream || !out_stream)
    return E_INVALIDARG;
  try {
    HRESULT result = EnsureStream();
    if (result != S_OK)
      return result;
    if (FL2_isError(FL2_initCStream(_fcs, 0)))
      return E_FAIL;

    std::vector<Byte> input(kInputChunk);
    std::vector<Byte> output(kOutputChunk);

    UInt64 input_processed = 0;
    UInt64 output_processed = 0;

    for (;;) {
      UInt32 input_size = 0;
      result = ReadUpTo(
          in_stream, input.data(), static_cast<UInt32>(input.size()),
          input_size, input_processed);
      if (result != S_OK)
        return result;
      const bool last_chunk = input_size < input.size();

      FL2_inBuffer in_buffer = {input.data(), input_size, 0};
      for (;;) {
        FL2_outBuffer out_buffer = {output.data(), output.size(), 0};
        const size_t status =
            FL2_compressStream(_fcs, &out_buffer, &in_buffer);
        if (FL2_isError(status))
          return E_FAIL;
        if (out_buffer.pos != 0) {
          result = WriteAll(
              out_stream, output.data(), out_buffer.pos, output_processed);
          if (result != S_OK)
            return result;
        }
        // A nonzero status means compressed data remains in internal
        // buffers; call again to drain. Otherwise stop once the input
        // chunk is consumed.
        if (status == 0 && in_buffer.pos == in_buffer.size)
          break;
      }

      result = ReportProgress(progress, input_processed, output_processed);
      if (result != S_OK)
        return result;

      if (last_chunk)
        break;
    }

    for (;;) {
      FL2_outBuffer out_buffer = {output.data(), output.size(), 0};
      const size_t status = FL2_endStream(_fcs, &out_buffer);
      if (FL2_isError(status))
        return E_FAIL;
      if (out_buffer.pos != 0) {
        result = WriteAll(
            out_stream, output.data(), out_buffer.pos, output_processed);
        if (result != S_OK)
          return result;
      }
      if (status == 0)
        break;
    }
    return ReportProgress(progress, input_processed, output_processed);
  } catch (const std::bad_alloc &) {
    return E_OUTOFMEMORY;
  } catch (...) {
    return E_FAIL;
  }
}

}  // namespace NFlzma2_7z
