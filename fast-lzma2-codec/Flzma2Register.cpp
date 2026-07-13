#include "Flzma2Encoder.h"

#include "7zip/Common/RegisterCodec.h"

namespace NFlzma2_7z {
namespace {

// fast-lzma2 emits standard LZMA2 streams, so this encoder registers under
// the official LZMA2 method ID. Archives it produces extract with any stock
// 7-Zip through the built-in LZMA2 decoder; no decoder is registered here.
// 7-Zip prefers internal codecs when resolving by ID, so the built-in LZMA2
// encoder is unaffected; this encoder is only used when selected by name.
constexpr CMethodId kMethodIdLzma2 = 0x21ULL;

void *CreateFlzma2Encoder() {
  return static_cast<ICompressCoder *>(new CFlzma2Encoder());
}

}  // namespace

// Named "FastLZMA2" (not "FLZMA2") so it does not collide with other
// installed plugins registering the same engine.
REGISTER_CODECS_VAR {
    {nullptr, CreateFlzma2Encoder, kMethodIdLzma2, "FastLZMA2", 1, false},
};

REGISTER_CODECS(Flzma2)

}  // namespace NFlzma2_7z
