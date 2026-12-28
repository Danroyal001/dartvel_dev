// Not an upstream file: the oracle driver for the Rust ports of
// flutter/impeller/tessellator and the stroke and fill path geometry of
// flutter/impeller/entity/geometry.
//
// Links upstream's tessellator.cc, path_tessellator.cc,
// stroke_path_geometry.cc and fill_path_geometry.cc (with the geometry
// library and fml's logging; ../tests/oracle.rs has the list and the stand-in
// headers under shim/) and prints what they compute on seeded random inputs.
// src/bin/tessellation_dump.rs is the same program over the port; the two
// outputs must be byte-identical.
//
//   tessellation_dump <suite> <seed> <cases>
//
// suites: fill, circles, stroke, fillgeom (see main()).
//
// Every float is printed as its bit pattern (%08x) and every vertex and
// index buffer as its bytes, so equality is byte for byte. Both drivers draw
// every input from the same splitmix64 stream, each draw its own statement.

#include <cinttypes>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

#include "flutter/display_list/geometry/dl_path.h"
#include "impeller/entity/geometry/fill_path_geometry.h"
#include "impeller/entity/geometry/stroke_path_geometry.h"
#include "impeller/geometry/arc.h"
#include "impeller/geometry/dashed_line_path_source.h"
#include "impeller/geometry/matrix.h"
#include "impeller/geometry/path_source.h"
#include "impeller/geometry/round_rect.h"
#include "impeller/tessellator/path_tessellator.h"
#include "impeller/tessellator/tessellator.h"

namespace impeller {
class ImpellerEntityUnitTestAccessor {
 public:
  static std::vector<Point> GenerateSolidStrokeVertices(
      Tessellator& tessellator,
      const PathSource& path,
      const StrokeParameters& stroke,
      Scalar scale) {
    return StrokeSegmentsGeometry::GenerateSolidStrokeVertices(
        tessellator, path, stroke, scale);
  }
};
}  // namespace impeller

using namespace impeller;

// ---------------------------------------------------------------- rng ------

struct Rng {
  uint64_t s;
  uint64_t Next() {
    uint64_t z = (s += 0x9e3779b97f4a7c15ULL);
    z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
    z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
    return z ^ (z >> 31);
  }
  uint64_t Below(uint64_t n) { return Next() % n; }
  bool Chance(uint64_t one_in) { return Below(one_in) == 0; }
  double Unit() { return (Next() >> 11) / 9007199254740992.0; }
};

// ---------------------------------------------------------------- out ------

static std::string out;

static void Raw(const char* s) {
  out += s;
}
static void F(float f) {
  uint32_t b;
  std::memcpy(&b, &f, 4);
  char buf[16];
  std::snprintf(buf, sizeof buf, " %08x", b);
  out += buf;
}
static void P(Point p) {
  F(p.x);
  F(p.y);
}
static void U(uint64_t v) {
  char buf[32];
  std::snprintf(buf, sizeof buf, " %" PRIu64, v);
  out += buf;
}
static void B(bool v) {
  out += v ? " t" : " f";
}
static void Bytes(const uint8_t* data, size_t length) {
  static const char kHex[] = "0123456789abcdef";
  out += ' ';
  for (size_t i = 0; i < length; i++) {
    out += kHex[data[i] >> 4];
    out += kHex[data[i] & 15];
  }
}
static void End() {
  out += '\n';
}
static void Tag(const char* tag) {
  out += tag;
}
static void OptRect(const std::optional<Rect>& rect) {
  if (!rect.has_value()) {
    Raw(" none");
    return;
  }
  F(rect->GetLeft());
  F(rect->GetTop());
  F(rect->GetRight());
  F(rect->GetBottom());
}

// ------------------------------------------------------------- inputs ------

static float Coord(Rng& r) {
  switch (r.Below(8)) {
    case 0: return static_cast<float>(static_cast<int>(r.Below(101)) - 50);
    case 1: return 0.0f;
    case 2: return -0.0f;
    default: return static_cast<float>(r.Unit() * 2000.0 - 1000.0);
  }
}

static Point NextPoint(Rng& r, Point cur) {
  switch (r.Below(6)) {
    case 0: return cur;
    case 1: {
      float dx = static_cast<float>((r.Unit() - 0.5) * 0.01);
      float dy = static_cast<float>((r.Unit() - 0.5) * 0.01);
      return Point(cur.x + dx, cur.y + dy);
    }
    default: {
      float x = Coord(r);
      float y = Coord(r);
      return Point(x, y);
    }
  }
}

static float Weight(Rng& r) {
  switch (r.Below(6)) {
    case 0: return 1.0f;
    case 1: return 0.5f;
    case 2: return 2.0f;
    case 3: return 0.70710678f;
    case 4: return 0.0f;
    default: return static_cast<float>(r.Unit() * 10.0);
  }
}

static flutter::DlPath RandomPath(Rng& r) {
  flutter::DlPathBuilder builder;
  Point cur;
  Point start;
  bool odd = r.Chance(2);
  bool convex = r.Chance(2);
  if (!r.Chance(8)) {
    Point p = NextPoint(r, cur);
    builder.MoveTo(p);
    cur = start = p;
  }
  uint64_t n = r.Below(14) + 1;
  for (uint64_t i = 0; i < n; i++) {
    switch (r.Below(16)) {
      case 0: case 1: case 2: case 3: case 4: {
        Point p = NextPoint(r, cur);
        builder.LineTo(p);
        cur = p;
        break;
      }
      case 5: case 6: {
        Point cp = NextPoint(r, cur);
        Point p = NextPoint(r, cur);
        builder.QuadraticCurveTo(cp, p);
        cur = p;
        break;
      }
      case 7: case 8: {
        Point cp = NextPoint(r, cur);
        Point p = NextPoint(r, cur);
        float w = Weight(r);
        builder.ConicCurveTo(cp, p, w);
        cur = p;
        break;
      }
      case 9: case 10: {
        Point cp1 = NextPoint(r, cur);
        Point cp2 = NextPoint(r, cur);
        Point p = NextPoint(r, cur);
        builder.CubicCurveTo(cp1, cp2, p);
        cur = p;
        break;
      }
      case 11: case 12:
        builder.Close();
        cur = start;
        break;
      case 13: {
        Point p = NextPoint(r, cur);
        builder.MoveTo(p);
        cur = start = p;
        break;
      }
      case 14:
        builder.LineTo(cur);
        break;
      default:
        builder.QuadraticCurveTo(cur, cur);
        break;
    }
  }
  builder.SetFillType(odd ? FillType::kOdd : FillType::kNonZero);
  flutter::DlPath path = builder.TakePath();
  path.convex = convex;
  return path;
}

static Rect RandomRect(Rng& r) {
  float l = Coord(r);
  float t = Coord(r);
  float rr = Coord(r);
  float b = Coord(r);
  return Rect::MakeLTRB(l, t, rr, b);
}

static RoundRect RandomRoundRect(Rng& r) {
  Rect rect = RandomRect(r);
  float rx = static_cast<float>(r.Unit() * 100.0);
  float ry = static_cast<float>(r.Unit() * 100.0);
  return RoundRect::MakeRectXY(rect, rx, ry);
}

enum SourceKind { kPath, kRect, kEllipse, kRoundRect, kDiffRoundRect, kDashed };

struct Source {
  SourceKind kind;
  flutter::DlPath path;
  std::unique_ptr<PathSource> other;
  RoundRect outer, inner;
  Point p0, p1;
  float on = 0, off = 0;
  const PathSource& Get() const {
    if (kind == kPath) {
      return path;
    }
    return *other;
  }
};

static Source RandomSource(Rng& r) {
  Source s;
  switch (r.Below(10)) {
    case 0:
      s.kind = kRect;
      s.other = std::make_unique<RectPathSource>(RandomRect(r));
      break;
    case 1:
      s.kind = kEllipse;
      s.other = std::make_unique<EllipsePathSource>(RandomRect(r));
      break;
    case 2:
      s.kind = kRoundRect;
      s.other = std::make_unique<RoundRectPathSource>(RandomRoundRect(r));
      break;
    case 3:
      s.kind = kDiffRoundRect;
      s.outer = RandomRoundRect(r);
      s.inner = RandomRoundRect(r);
      s.other = std::make_unique<DiffRoundRectPathSource>(s.outer, s.inner);
      break;
    case 4: {
      s.kind = kDashed;
      float x0 = Coord(r);
      float y0 = Coord(r);
      float x1 = Coord(r);
      float y1 = Coord(r);
      s.p0 = Point(x0, y0);
      s.p1 = Point(x1, y1);
      s.on = static_cast<float>(r.Unit() * 50.0 + 1.0);
      s.off = static_cast<float>(r.Unit() * 50.0 + 1.0);
      s.other = std::make_unique<DashedLinePathSource>(s.p0, s.p1, s.on, s.off);
      break;
    }
    default:
      s.kind = kPath;
      s.path = RandomPath(r);
      break;
  }
  return s;
}

static Matrix RandomMatrix(Rng& r) {
  switch (r.Below(4)) {
    case 0: return Matrix();
    case 1: {
      float s = static_cast<float>(r.Unit() * 10.0 + 0.01);
      return Matrix::MakeScale({s, s, 1});
    }
    case 2: {
      float sx = static_cast<float>(r.Unit() * 5.0 + 0.01);
      float sy = static_cast<float>(r.Unit() * 5.0 + 0.01);
      float angle = static_cast<float>(r.Unit() * 6.28);
      float tx = Coord(r);
      float ty = Coord(r);
      return Matrix::MakeTranslation({tx, ty, 0}) *
             Matrix::MakeRotationZ(Radians(angle)) *
             Matrix::MakeScale({sx, sy, 1});
    }
    default: {
      float s = static_cast<float>(r.Unit() * 0.1 + 0.001);
      return Matrix::MakeScale({s, s, 1});
    }
  }
}

static float Tolerance(Rng& r) {
  switch (r.Below(5)) {
    case 0: return 1.0f;
    case 1: return static_cast<float>(r.Unit() * 4.0);
    case 2: return static_cast<float>(r.Unit() * 50.0);
    case 3: return 0.1f;
    default: return static_cast<float>(r.Unit() * 0.01);
  }
}

static float StrokeScale(Rng& r) {
  switch (r.Below(4)) {
    case 0: return 1.0f;
    case 1: return static_cast<float>(r.Unit() * 3.0);
    case 2: return 0.5f;
    default: return static_cast<float>(r.Unit() * 0.1);
  }
}

static StrokeParameters RandomStroke(Rng& r) {
  StrokeParameters stroke;
  switch (r.Below(6)) {
    case 0: stroke.width = 0.0f; break;
    case 1: stroke.width = 0.5f; break;
    case 2: stroke.width = 1.0f; break;
    case 3: stroke.width = static_cast<float>(r.Unit() * 10.0); break;
    case 4: stroke.width = static_cast<float>(r.Unit() * 100.0); break;
    default: stroke.width = -1.0f; break;
  }
  stroke.cap = static_cast<Cap>(r.Below(3));
  stroke.join = static_cast<Join>(r.Below(3));
  switch (r.Below(4)) {
    case 0: stroke.miter_limit = 4.0f; break;
    case 1: stroke.miter_limit = 0.5f; break;
    case 2: stroke.miter_limit = 1.0f; break;
    default: stroke.miter_limit = static_cast<float>(r.Unit() * 20.0); break;
  }
  return stroke;
}

static Degrees RandomDegrees(Rng& r) {
  return Degrees(static_cast<float>(r.Unit() * 1440.0 - 720.0));
}

// ----------------------------------------------------------- printers ------

class PrintingSegments : public PathTessellator::SegmentReceiver {
 public:
  void BeginContour(Point origin, bool will_be_closed) override {
    Tag("B");
    P(origin);
    B(will_be_closed);
    End();
  }
  void RecordLine(Point p1, Point p2) override {
    Tag("L");
    P(p1);
    P(p2);
    End();
  }
  void RecordQuad(Point p1, Point cp, Point p2) override {
    Tag("Q");
    P(p1);
    P(cp);
    P(p2);
    End();
  }
  void RecordConic(Point p1, Point cp, Point p2, Scalar weight) override {
    Tag("K");
    P(p1);
    P(cp);
    P(p2);
    F(weight);
    End();
  }
  void RecordCubic(Point p1, Point cp1, Point cp2, Point p2) override {
    Tag("C");
    P(p1);
    P(cp1);
    P(cp2);
    P(p2);
    End();
  }
  void EndContour(Point origin, bool with_close) override {
    Tag("E");
    P(origin);
    B(with_close);
    End();
  }
};

class PrintingWriter : public PathTessellator::VertexWriter {
 public:
  void Write(Point point) override {
    Tag("W");
    P(point);
    End();
  }
  void EndContour() override {
    Tag("X");
    End();
  }
};

static void PrintVertexBuffer(const VertexBuffer& vb,
                              const HostBuffer& data,
                              const HostBuffer& indexes) {
  Tag("V");
  U(vb.vertex_count);
  U(static_cast<uint64_t>(vb.index_type));
  if (vb.vertex_buffer) {
    Bytes(data.ViewBytes(vb.vertex_buffer), vb.vertex_buffer.GetRange().length);
  } else {
    Raw(" -");
  }
  if (vb.index_buffer) {
    Bytes(indexes.ViewBytes(vb.index_buffer), vb.index_buffer.GetRange().length);
  } else {
    Raw(" -");
  }
  End();
}

static void PrintGenerator(const char* name,
                           const Tessellator::VertexGenerator& generator) {
  Tag(name);
  U(static_cast<uint64_t>(generator.GetTriangleType()));
  U(generator.GetVertexCount());
  std::vector<Point> vertices;
  generator.GenerateVertices(
      [&vertices](const Point& p) { vertices.push_back(p); });
  U(vertices.size());
  for (const Point& p : vertices) {
    P(p);
  }
  End();
}

static void PrintResult(const GeometryResult& result,
                        const ContentContext& context) {
  Tag("R");
  U(static_cast<uint64_t>(result.type));
  U(static_cast<uint64_t>(result.mode));
  for (int i = 0; i < 16; i++) {
    F(result.transform.m[i]);
  }
  End();
  PrintVertexBuffer(result.vertex_buffer, context.data_buffer,
                    context.indexes_buffer);
}

// ------------------------------------------------------------- suites ------

static void SuiteFill(Rng& r, int cases) {
  Tessellator tessellator16(false);
  Tessellator tessellator32(true);
  for (int c = 0; c < cases; c++) {
    Source source = RandomSource(r);
    float tolerance = Tolerance(r);
    const PathSource& path = source.Get();
    Tag("case");
    U(c);
    U(source.kind);
    F(tolerance);
    OptRect(path.GetBounds());
    End();

    PrintingSegments segments;
    PathTessellator::PathToFilledSegments(path, segments);
    Tag("stroked");
    End();
    PathTessellator::PathToStrokedSegments(path, segments);

    auto [points, contours] = PathTessellator::CountFillStorage(path, tolerance);
    Tag("N");
    U(points);
    U(contours);
    End();

    PrintingWriter writer;
    PathTessellator::PathToFilledVertices(path, writer, tolerance);
    Matrix matrix = RandomMatrix(r);
    Tag("transformed");
    End();
    PathTessellator::PathToTransformedFilledVertices(path, writer, matrix);

    std::vector<Point> point_buffer;
    std::vector<uint16_t> index_buffer;
    Tessellator::TessellateConvexInternal(path, point_buffer, index_buffer,
                                          tolerance);
    Tag("I");
    U(point_buffer.size());
    for (const Point& p : point_buffer) {
      P(p);
    }
    U(index_buffer.size());
    for (uint16_t index : index_buffer) {
      U(index);
    }
    End();

    for (Tessellator* tessellator : {&tessellator16, &tessellator32}) {
      const bool modes[3][2] = {{false, false}, {true, false}, {true, true}};
      for (const auto& mode : modes) {
        HostBuffer data;
        HostBuffer indexes;
        VertexBuffer vb = tessellator->TessellateConvex(
            path, data, indexes, tolerance, mode[0], mode[1]);
        PrintVertexBuffer(vb, data, indexes);
      }
    }
  }
}

static void SuiteCircles(Rng& r, int cases) {
  Tessellator tessellator;
  for (int c = 0; c < cases; c++) {
    Matrix matrix = RandomMatrix(r);
    float cx = Coord(r);
    float cy = Coord(r);
    Point center(cx, cy);
    float radius;
    switch (r.Below(5)) {
      case 0: radius = 0.0f; break;
      case 1: radius = static_cast<float>(r.Unit() * 2.0); break;
      case 2: radius = static_cast<float>(r.Unit() * 50.0); break;
      case 3: radius = static_cast<float>(r.Unit() * 2000.0); break;
      default: radius = static_cast<float>(r.Unit() * 0.5); break;
    }
    float half_width;
    switch (r.Below(4)) {
      case 0: half_width = -1.0f; break;
      case 1: half_width = 0.0f; break;
      case 2: half_width = static_cast<float>(r.Unit() * 20.0); break;
      default: half_width = radius * 0.5f; break;
    }
    Tag("case");
    U(c);
    F(radius);
    F(half_width);
    End();
    PrintGenerator("filled", tessellator.FilledCircle(matrix, center, radius));
    PrintGenerator("stroked", tessellator.StrokedCircle(matrix, center, radius,
                                                         half_width));
    float px = Coord(r);
    float py = Coord(r);
    PrintGenerator("capline", tessellator.RoundCapLine(matrix, center,
                                                        Point(px, py), radius));
    PrintGenerator("capdot",
                   tessellator.RoundCapLine(matrix, center, center, radius));
    Rect rect = RandomRect(r);
    PrintGenerator("ellipse", tessellator.FilledEllipse(matrix, rect));
    float rx = static_cast<float>(r.Unit() * 100.0);
    float ry = static_cast<float>(r.Unit() * 100.0);
    PrintGenerator("rrect",
                   tessellator.FilledRoundRect(matrix, rect, Size(rx, ry)));

    Rect arc_bounds = RandomRect(r);
    Degrees start = RandomDegrees(r);
    Degrees sweep = RandomDegrees(r);
    bool use_center = r.Chance(2);
    Arc arc(arc_bounds, start, sweep, use_center);
    PrintGenerator("arcstrip", tessellator.FilledArc(matrix, arc, false));
    PrintGenerator("arcfan", tessellator.FilledArc(matrix, arc, true));

    float x = Coord(r);
    float y = Coord(r);
    float d = static_cast<float>(r.Unit() * 500.0 + 0.5);
    Degrees start2 = RandomDegrees(r);
    Degrees sweep2 = RandomDegrees(r);
    Cap cap = static_cast<Cap>(r.Below(3));
    float arc_half_width = static_cast<float>(r.Unit() * 300.0 + 0.01);
    Arc circle_arc(Rect::MakeXYWH(x, y, d, d), start2, sweep2, false);
    PrintGenerator("arcstroke", tessellator.StrokedArc(matrix, circle_arc, cap,
                                                        arc_half_width));
  }
}

static void SuiteStroke(Rng& r, int cases) {
  ContentContext context(true);
  RenderPass pass;
  for (int c = 0; c < cases; c++) {
    context.data_buffer.Reset();
    context.indexes_buffer.Reset();
    Source source = RandomSource(r);
    StrokeParameters stroke = RandomStroke(r);
    float scale = StrokeScale(r);
    Tag("case");
    U(c);
    U(source.kind);
    F(stroke.width);
    U(static_cast<uint64_t>(stroke.cap));
    U(static_cast<uint64_t>(stroke.join));
    F(stroke.miter_limit);
    F(scale);
    End();

    std::vector<Point> points =
        ImpellerEntityUnitTestAccessor::GenerateSolidStrokeVertices(
            context.tessellator, source.Get(), stroke, scale);
    Tag("S");
    U(points.size());
    for (const Point& p : points) {
      P(p);
    }
    End();

    Entity entity;
    entity.transform = RandomMatrix(r);
    entity.shader_transform = Matrix::MakeTranslation({1, 2, 0}) * entity.transform;

    std::unique_ptr<Geometry> geometry;
    if (source.kind == kPath) {
      geometry = std::make_unique<StrokePathGeometry>(source.path, stroke);
    } else if (source.kind == kDiffRoundRect) {
      geometry = std::make_unique<StrokeDiffRoundRectGeometry>(
          source.outer, source.inner, stroke);
    } else if (source.kind == kDashed) {
      geometry = std::make_unique<StrokeDashedLineGeometry>(
          source.p0, source.p1, source.on, source.off, stroke);
    }
    if (geometry) {
      PrintResult(geometry->GetPositionBuffer(context, entity, pass), context);
      Tag("cov");
      OptRect(geometry->GetCoverage(entity.transform));
      F(geometry->ComputeAlphaCoverage(entity.transform));
      U(static_cast<uint64_t>(geometry->GetResultMode()));
      End();
    }

    Rect arc_bounds = RandomRect(r);
    Degrees start = RandomDegrees(r);
    Degrees sweep = RandomDegrees(r);
    bool include_center = r.Chance(2);
    ArcStrokeGeometry arc_geometry(
        Arc(arc_bounds, start, sweep, include_center), stroke);
    const Geometry& arc = arc_geometry;
    PrintResult(arc.GetPositionBuffer(context, entity, pass), context);
    Tag("arccov");
    OptRect(arc.GetCoverage(entity.transform));
    F(arc.ComputeAlphaCoverage(entity.transform));
    End();
  }
}

static void SuiteFillGeometry(Rng& r, int cases) {
  ContentContext context16(false);
  ContentContext context32(true);
  RenderPass pass;
  pass.orthographic_transform = Matrix::MakeScale({0.5f, -0.5f, 1});
  for (int c = 0; c < cases; c++) {
    bool use32 = r.Chance(2);
    ContentContext& context = use32 ? context32 : context16;
    context.data_buffer.Reset();
    context.indexes_buffer.Reset();
    context.capabilities.primitive_restart = r.Chance(2);
    context.capabilities.triangle_fan = r.Chance(2);
    Source source = RandomSource(r);
    std::optional<Rect> inner;
    if (r.Chance(2)) {
      inner = RandomRect(r);
    }
    Tag("case");
    U(c);
    U(source.kind);
    B(use32);
    B(context.capabilities.primitive_restart);
    B(context.capabilities.triangle_fan);
    OptRect(inner);
    End();

    std::unique_ptr<Geometry> geometry;
    if (source.kind == kPath) {
      geometry = std::make_unique<FillPathGeometry>(source.path, inner);
    } else if (source.kind == kDiffRoundRect) {
      geometry =
          std::make_unique<FillDiffRoundRectGeometry>(source.outer, source.inner);
    } else {
      geometry = std::make_unique<FillPathFromSourceGeometry>(*source.other);
    }

    Entity entity;
    entity.transform = RandomMatrix(r);
    entity.shader_transform = Matrix::MakeTranslation({3, 4, 0}) * entity.transform;
    PrintResult(geometry->GetPositionBuffer(context, entity, pass), context);

    int64_t l = static_cast<int64_t>(r.Below(201)) - 100;
    int64_t t = static_cast<int64_t>(r.Below(201)) - 100;
    int64_t rr = static_cast<int64_t>(r.Below(201)) - 100;
    int64_t b = static_cast<int64_t>(r.Below(201)) - 100;
    Tag("cov");
    OptRect(geometry->GetCoverage(entity.transform));
    U(static_cast<uint64_t>(geometry->GetResultMode()));
    B(geometry->CoversArea(entity.transform, IRect::MakeLTRB(l, t, rr, b)));
    End();
  }
}

int main(int argc, char** argv) {
  if (argc != 4) {
    std::fprintf(stderr, "usage: tessellation_dump <suite> <seed> <cases>\n");
    return 2;
  }
  std::string suite = argv[1];
  Rng r{std::strtoull(argv[2], nullptr, 10)};
  int cases = std::atoi(argv[3]);
  if (suite == "fill") {
    SuiteFill(r, cases);
  } else if (suite == "circles") {
    SuiteCircles(r, cases);
  } else if (suite == "stroke") {
    SuiteStroke(r, cases);
  } else if (suite == "fillgeom") {
    SuiteFillGeometry(r, cases);
  } else {
    std::fprintf(stderr, "unknown suite %s\n", suite.c_str());
    return 2;
  }
  std::fwrite(out.data(), 1, out.size(), stdout);
  return 0;
}
