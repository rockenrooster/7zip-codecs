#include "ZstdCoder.h"

#include "7zip/Common/RegisterCodec.h"

namespace NZstd7z {
namespace {

// The method ID established by the 7-Zip-zstd project and used by other
// zstd codec plugins, so archives interoperate across implementations.
constexpr CMethodId kMethodIdZstd = 0x4F71101ULL;

void *CreateZstdDecoder() {
  return static_cast<ICompressCoder *>(new CZstdDecoder());
}
void *CreateZstdEncoder() {
  return static_cast<ICompressCoder *>(new CZstdEncoder());
}

}  // namespace

// The name is deliberately "Zstandard" rather than "ZSTD" so it does not
// collide with other installed plugins that register the same method ID.
REGISTER_CODECS_VAR {
    {CreateZstdDecoder, CreateZstdEncoder, kMethodIdZstd, "Zstandard", 1, false},
};

REGISTER_CODECS(Zstd)

}  // namespace NZstd7z
