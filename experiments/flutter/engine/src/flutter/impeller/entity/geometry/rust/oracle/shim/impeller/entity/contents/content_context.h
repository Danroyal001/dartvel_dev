// Not an upstream file: what the path geometry reads from ContentContext,
// Entity and RenderPass, as the Rust port's impeller_entity_geometry::geometry
// stand-ins (see ../../../README).
#ifndef ORACLE_SHIM_IMPELLER_ENTITY_CONTENTS_CONTENT_CONTEXT_H_
#define ORACLE_SHIM_IMPELLER_ENTITY_CONTENTS_CONTENT_CONTEXT_H_
#include "impeller/core/host_buffer.h"
#include "impeller/geometry/matrix.h"
#include "impeller/tessellator/tessellator.h"
namespace impeller {
class Capabilities {
 public:
  bool SupportsPrimitiveRestart() const { return primitive_restart; }
  bool SupportsTriangleFan() const { return triangle_fan; }
  bool primitive_restart = false;
  bool triangle_fan = false;
};
class ContentContext {
 public:
  explicit ContentContext(bool supports_32bit_primitive_indices)
      : tessellator(supports_32bit_primitive_indices) {}
  HostBuffer& GetTransientsDataBuffer() const { return data_buffer; }
  HostBuffer& GetTransientsIndexesBuffer() const { return indexes_buffer; }
  Tessellator& GetTessellator() const { return tessellator; }
  const Capabilities& GetDeviceCapabilities() const { return capabilities; }
  mutable Tessellator tessellator;
  mutable HostBuffer data_buffer;
  mutable HostBuffer indexes_buffer;
  Capabilities capabilities;
};
class RenderPass {
 public:
  Matrix GetOrthographicTransform() const { return orthographic_transform; }
  Matrix orthographic_transform;
};
class Entity {
 public:
  const Matrix& GetTransform() const { return transform; }
  Matrix GetShaderTransform(const RenderPass&) const { return shader_transform; }
  Matrix transform;
  Matrix shader_transform;
};
}  // namespace impeller
#endif
