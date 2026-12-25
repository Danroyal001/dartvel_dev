// Not an upstream file: impeller/core/vertex_buffer.h (see ../../README).
#ifndef ORACLE_SHIM_IMPELLER_CORE_VERTEX_BUFFER_H_
#define ORACLE_SHIM_IMPELLER_CORE_VERTEX_BUFFER_H_
#include "impeller/core/buffer_view.h"
#include "impeller/core/formats.h"
namespace impeller {
struct VertexBuffer {
  BufferView vertex_buffer;
  BufferView index_buffer;
  size_t vertex_count = 0u;
  IndexType index_type = IndexType::kUnknown;
};
}  // namespace impeller
#endif
