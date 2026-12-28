// Not an upstream file: the part of impeller/entity/geometry/geometry.h the
// stroke and fill path geometry use (see ../../../README). The declarations
// keep upstream's signatures; ComputeStrokeAlphaCoverage is upstream's body
// from geometry.cc, which the oracle does not compile.
#ifndef ORACLE_SHIM_IMPELLER_ENTITY_GEOMETRY_GEOMETRY_H_
#define ORACLE_SHIM_IMPELLER_ENTITY_GEOMETRY_GEOMETRY_H_
#include <algorithm>
#include <optional>
#include "flutter/display_list/geometry/dl_path.h"
#include "impeller/core/formats.h"
#include "impeller/core/vertex_buffer.h"
#include "impeller/entity/contents/content_context.h"
#include "impeller/geometry/rect.h"
#include "impeller/geometry/round_rect.h"
#include "impeller/geometry/stroke_parameters.h"
namespace impeller {
[[maybe_unused]]
static constexpr Scalar kMinStrokeSize = 1.0f;
struct GeometryResult {
  enum class Mode {
    kNormal,
    kNonZero,
    kEvenOdd,
    kPreventOverdraw,
  };
  PrimitiveType type = PrimitiveType::kTriangleStrip;
  VertexBuffer vertex_buffer;
  Matrix transform;
  Mode mode = Mode::kNormal;
};
class Geometry {
 public:
  virtual ~Geometry() {}
  virtual GeometryResult GetPositionBuffer(const ContentContext& renderer,
                                           const Entity& entity,
                                           RenderPass& pass) const = 0;
  virtual GeometryResult::Mode GetResultMode() const {
    return GeometryResult::Mode::kNormal;
  }
  virtual std::optional<Rect> GetCoverage(const Matrix& transform) const = 0;
  static Scalar ComputeStrokeAlphaCoverage(const Matrix& transform,
                                           Scalar stroke_width) {
    Scalar scaled_stroke_width =
        transform.GetMaxBasisLengthXY() * stroke_width;
    if (scaled_stroke_width == 0.0 || scaled_stroke_width >= kMinStrokeSize) {
      return 1.0;
    }
    // This scalling is eyeballed from Skia.
    return std::clamp(scaled_stroke_width * 2.0f, 0.f, 1.f);
  }
  virtual bool CoversArea(const Matrix& transform, const IRect& rect) const {
    return false;
  }
  virtual Scalar ComputeAlphaCoverage(const Matrix& transform) const {
    return 1.0;
  }
};
}  // namespace impeller
#endif
