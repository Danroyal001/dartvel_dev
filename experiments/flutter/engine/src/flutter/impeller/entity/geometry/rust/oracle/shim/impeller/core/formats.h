// Not an upstream file: the two enums of impeller/core/formats.h the
// tessellator uses, with upstream's values and order (see ../../README).
#ifndef ORACLE_SHIM_IMPELLER_CORE_FORMATS_H_
#define ORACLE_SHIM_IMPELLER_CORE_FORMATS_H_
#include <cstddef>
#include <cstdint>
namespace impeller {
enum class IndexType : uint8_t { kUnknown, k16bit, k32bit, kNone };
enum class PrimitiveType : uint8_t {
  kTriangle,
  kTriangleStrip,
  kLine,
  kLineStrip,
  kPoint,
  kTriangleFan,
};
struct Range {
  size_t offset = 0u;
  size_t length = 0u;
};
}  // namespace impeller
#endif
