// Not an upstream file: the stand-in for flutter::DlPath and DlPathBuilder
// that the Rust port's tests and oracle use (impeller_tessellator's
// src/testing.rs), written again in C++ line for line so both drivers hand
// the tessellator the same path segments. See that file for the SkPath
// behaviour it keeps (injected moves, collapsed moves, single closes,
// DlPathBuilder's conic weight checks, closed-contour flags, trailing moves).
#ifndef ORACLE_SHIM_FLUTTER_DISPLAY_LIST_GEOMETRY_DL_PATH_H_
#define ORACLE_SHIM_FLUTTER_DISPLAY_LIST_GEOMETRY_DL_PATH_H_
#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <vector>
#include "impeller/geometry/path_source.h"
#include "impeller/geometry/rect.h"
namespace flutter {
using impeller::FillType;
using impeller::Point;
using impeller::Rect;
using impeller::Scalar;
struct Verb {
  enum Kind { kMove, kLine, kQuad, kConic, kCubic, kClose } kind;
  Point p1, p2, p3;  // the verb's points, its end point last
  Scalar weight = 0;
};
class DlPath : public impeller::PathSource {
 public:
  std::vector<Verb> verbs;
  FillType fill_type = FillType::kNonZero;
  bool convex = false;
  FillType GetFillType() const override { return fill_type; }
  bool IsConvex() const override { return convex; }
  Rect GetBounds() const override {
    bool any = false;
    Scalar l = 0, t = 0, r = 0, b = 0;
    auto add = [&](Point p) {
      if (!any) {
        l = r = p.x;
        t = b = p.y;
        any = true;
      } else {
        l = std::min(l, p.x);
        t = std::min(t, p.y);
        r = std::max(r, p.x);
        b = std::max(b, p.y);
      }
    };
    for (const Verb& v : verbs) {
      switch (v.kind) {
        case Verb::kMove:
        case Verb::kLine:
          add(v.p1);
          break;
        case Verb::kQuad:
        case Verb::kConic:
          add(v.p1);
          add(v.p2);
          break;
        case Verb::kCubic:
          add(v.p1);
          add(v.p2);
          add(v.p3);
          break;
        case Verb::kClose:
          break;
      }
    }
    if (!any) {
      return Rect();
    }
    return Rect::MakeLTRB(l, t, r, b);
  }
  void Dispatch(impeller::PathReceiver& receiver) const override {
    for (size_t index = 0; index < verbs.size(); index++) {
      const Verb& v = verbs[index];
      switch (v.kind) {
        case Verb::kMove: {
          if (index + 1 == verbs.size()) {
            return;  // a trailing move
          }
          bool closed = false;
          for (size_t i = index + 1; i < verbs.size(); i++) {
            if (verbs[i].kind == Verb::kMove) {
              break;
            }
            if (verbs[i].kind == Verb::kClose) {
              closed = true;
              break;
            }
          }
          receiver.MoveTo(v.p1, closed);
          break;
        }
        case Verb::kLine:
          receiver.LineTo(v.p1);
          break;
        case Verb::kQuad:
          receiver.QuadTo(v.p1, v.p2);
          break;
        case Verb::kConic:
          if (!receiver.ConicTo(v.p1, v.p2, v.weight)) {
            std::abort();  // every receiver in the tessellator accepts conics
          }
          break;
        case Verb::kCubic:
          receiver.CubicTo(v.p1, v.p2, v.p3);
          break;
        case Verb::kClose:
          receiver.Close();
          break;
      }
    }
  }
};
class DlPathBuilder {
 public:
  DlPathBuilder& SetFillType(FillType type) {
    path_.fill_type = type;
    return *this;
  }
  DlPathBuilder& MoveTo(Point p2) {
    if (!path_.verbs.empty() && path_.verbs.back().kind == Verb::kMove) {
      path_.verbs.back().p1 = p2;
    } else {
      path_.verbs.push_back({Verb::kMove, p2, {}, {}, 0});
    }
    last_move_ = p2;
    needs_move_ = false;
    return *this;
  }
  DlPathBuilder& LineTo(Point p2) {
    EnsureMove();
    path_.verbs.push_back({Verb::kLine, p2, {}, {}, 0});
    return *this;
  }
  DlPathBuilder& QuadraticCurveTo(Point cp, Point p2) {
    EnsureMove();
    path_.verbs.push_back({Verb::kQuad, cp, p2, {}, 0});
    return *this;
  }
  DlPathBuilder& ConicCurveTo(Point cp, Point p2, Scalar weight) {
    if (!(weight > 0)) {
      return LineTo(p2);
    } else if (!std::isfinite(weight)) {
      LineTo(cp);
      return LineTo(p2);
    }
    EnsureMove();
    path_.verbs.push_back({Verb::kConic, cp, p2, {}, weight});
    return *this;
  }
  DlPathBuilder& CubicCurveTo(Point cp1, Point cp2, Point p2) {
    EnsureMove();
    path_.verbs.push_back({Verb::kCubic, cp1, cp2, p2, 0});
    return *this;
  }
  DlPathBuilder& Close() {
    if (!path_.verbs.empty() && path_.verbs.back().kind != Verb::kClose) {
      path_.verbs.push_back({Verb::kClose, {}, {}, {}, 0});
    }
    needs_move_ = true;
    return *this;
  }
  DlPath TakePath() {
    DlPath path = path_;
    *this = DlPathBuilder();
    return path;
  }
  DlPath& Path() { return path_; }
 private:
  void EnsureMove() {
    if (needs_move_) {
      MoveTo(last_move_);
    }
  }
  DlPath path_;
  Point last_move_;
  bool needs_move_ = true;
};
}  // namespace flutter
#endif
