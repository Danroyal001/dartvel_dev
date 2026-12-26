// Not an upstream file: the C++ side of the skia_path oracle. It drives
// unchanged Skia (SkPath, SkPathBuilder, SkRRect at the revision the engine's
// DEPS pins) with the command script on stdin and prints every observable
// result; src/bin/skia_path_dump.rs prints the same from the Rust port, and
// tests/oracle.rs compares the two byte for byte. Floats are read and written
// as the hex bits of their IEEE value.
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>

#include "include/core/SkPath.h"
#include "include/core/SkPathBuilder.h"
#include "include/core/SkRRect.h"

namespace {

float F(std::istream& in) {
  std::string t;
  in >> t;
  uint32_t bits = static_cast<uint32_t>(std::stoul(t, nullptr, 16));
  float f;
  memcpy(&f, &bits, 4);
  return f;
}

int I(std::istream& in) {
  int v;
  in >> v;
  return v;
}

void H(float f) {
  uint32_t bits;
  memcpy(&bits, &f, 4);
  printf(" %08x", bits);
}

void HR(const SkRect& r) {
  H(r.fLeft);
  H(r.fTop);
  H(r.fRight);
  H(r.fBottom);
}

SkRect R(std::istream& in) {
  float l = F(in), t = F(in), r = F(in), b = F(in);
  return SkRect::MakeLTRB(l, t, r, b);
}

SkPathDirection D(std::istream& in) {
  return I(in) ? SkPathDirection::kCCW : SkPathDirection::kCW;
}

SkPathFillType FT(std::istream& in) {
  return static_cast<SkPathFillType>(I(in) & 3);
}

SkRRect RadiiRRect(std::istream& in) {
  SkRect r = R(in);
  SkVector radii[4];
  for (auto& v : radii) {
    v.fX = F(in);
    v.fY = F(in);
  }
  return SkRRect::MakeRectRadii(r, radii);
}

void DumpRRect(const SkRRect& rr) {
  printf(" type=%d", static_cast<int>(rr.getType()));
  HR(rr.rect());
  for (int i = 0; i < 4; i++) {
    H(rr.radii(static_cast<SkRRect::Corner>(i)).fX);
    H(rr.radii(static_cast<SkRRect::Corner>(i)).fY);
  }
  printf(" valid=%d", rr.isValid());
}

void DumpIter(const SkPath& path, bool force_close) {
  printf("iter%d:", force_close);
  SkPath::Iter iter(path, force_close);
  SkPoint pts[4];
  for (int guard = 0; guard < 100000; guard++) {
    SkPath::Verb verb = iter.next(pts);
    int n = 0;
    switch (verb) {
      case SkPath::kMove_Verb: n = 1; break;
      case SkPath::kLine_Verb: n = 2; break;
      case SkPath::kQuad_Verb: n = 3; break;
      case SkPath::kConic_Verb: n = 3; break;
      case SkPath::kCubic_Verb: n = 4; break;
      case SkPath::kClose_Verb: n = 0; break;
      case SkPath::kDone_Verb: n = 0; break;
    }
    printf(" %d", static_cast<int>(verb));
    for (int i = 0; i < n; i++) {
      H(pts[i].fX);
      H(pts[i].fY);
    }
    if (verb == SkPath::kConic_Verb) {
      printf(" w");
      H(iter.conicWeight());
    }
    if (verb == SkPath::kLine_Verb) {
      printf(" cl=%d", iter.isCloseLine());
    }
    printf(" cc=%d", iter.isClosedContour());
    if (verb == SkPath::kDone_Verb) {
      break;
    }
  }
  printf("\n");
}

void Dump(const SkPath& path) {
  printf("path ft=%d vol=%d fin=%d empty=%d last=%d seg=%u verbs=",
         static_cast<int>(path.getFillType()), path.isVolatile(),
         path.isFinite(), path.isEmpty(), path.isLastContourClosed(),
         path.getSegmentMasks());
  for (auto v : path.verbs()) {
    printf("%d", static_cast<int>(v));
  }
  printf(" pts=");
  for (auto p : path.points()) {
    H(p.fX);
    H(p.fY);
  }
  printf(" w=");
  for (auto w : path.conicWeights()) {
    H(w);
  }
  printf(" b=");
  HR(path.getBounds());
  printf("\n");
  SkRect r;
  bool closed = false;
  SkPathDirection dir = SkPathDirection::kCW;
  if (path.isRect(&r, &closed, &dir)) {
    printf("rect=1");
    HR(r);
    printf(" closed=%d dir=%d\n", closed, static_cast<int>(dir));
  } else {
    printf("rect=0\n");
  }
  if (path.isOval(&r)) {
    printf("oval=1");
    HR(r);
    printf("\n");
  } else {
    printf("oval=0\n");
  }
  SkRRect rr;
  if (path.isRRect(&rr)) {
    printf("rrect=1");
    DumpRRect(rr);
    printf("\n");
  } else {
    printf("rrect=0\n");
  }
  SkPoint line[2];
  if (path.isLine(line)) {
    printf("line=1");
    H(line[0].fX);
    H(line[0].fY);
    H(line[1].fX);
    H(line[1].fY);
    printf("\n");
  } else {
    printf("line=0\n");
  }
  printf("convex=%d\n", path.isConvex());
  DumpIter(path, false);
  DumpIter(path, true);
}

}  // namespace

int main() {
  std::vector<SkPath> saved;
  SkPathBuilder builder;
  std::string line;
  while (std::getline(std::cin, line)) {
    std::istringstream in(line);
    std::string cmd;
    if (!(in >> cmd)) {
      continue;
    }
    printf("> %s\n", cmd.c_str());
    if (cmd == "b") {
      builder = SkPathBuilder();
    } else if (cmd == "ft") {
      builder.setFillType(FT(in));
    } else if (cmd == "m") {
      float x = F(in), y = F(in);
      builder.moveTo({x, y});
    } else if (cmd == "l") {
      float x = F(in), y = F(in);
      builder.lineTo({x, y});
    } else if (cmd == "q") {
      float x1 = F(in), y1 = F(in), x2 = F(in), y2 = F(in);
      builder.quadTo({x1, y1}, {x2, y2});
    } else if (cmd == "c") {
      float x1 = F(in), y1 = F(in), x2 = F(in), y2 = F(in), w = F(in);
      builder.conicTo({x1, y1}, {x2, y2}, w);
    } else if (cmd == "k") {
      float x1 = F(in), y1 = F(in), x2 = F(in), y2 = F(in), x3 = F(in),
            y3 = F(in);
      builder.cubicTo({x1, y1}, {x2, y2}, {x3, y3});
    } else if (cmd == "z") {
      builder.close();
    } else if (cmd == "ar") {
      SkRect r = R(in);
      SkPathDirection d = D(in);
      builder.addRect(r, d, I(in));
    } else if (cmd == "ao") {
      SkRect r = R(in);
      SkPathDirection d = D(in);
      builder.addOval(r, d, I(in));
    } else if (cmd == "ac") {
      float x = F(in), y = F(in), r = F(in);
      builder.addCircle(x, y, r, D(in));
    } else if (cmd == "arr") {
      SkRRect rr = RadiiRRect(in);
      SkPathDirection d = D(in);
      builder.addRRect(rr, d, I(in));
    } else if (cmd == "arxy") {
      SkRect r = R(in);
      float rx = F(in), ry = F(in);
      builder.addRRect(SkRRect::MakeRectXY(r, rx, ry), D(in));
    } else if (cmd == "at") {
      SkRect r = R(in);
      float s = F(in), w = F(in);
      builder.arcTo(r, s, w, I(in) != 0);
    } else if (cmd == "ap") {
      builder.addPath(saved[I(in)]);
    } else if (cmd == "from") {
      builder = SkPathBuilder(saved[I(in)]);
    } else if (cmd == "bct") {
      float x = F(in), y = F(in);
      printf("bct=%d\n", builder.contains({x, y}));
    } else if (cmd == "snap") {
      saved.push_back(builder.snapshot());
      Dump(saved.back());
    } else if (cmd == "det") {
      saved.push_back(builder.detach());
      Dump(saved.back());
    } else if (cmd == "Prect") {
      SkRect r = R(in);
      SkPathFillType ft = FT(in);
      SkPathDirection d = D(in);
      saved.push_back(SkPath::Rect(r, ft, d, I(in)));
      Dump(saved.back());
    } else if (cmd == "Poval") {
      SkRect r = R(in);
      SkPathDirection d = D(in);
      saved.push_back(SkPath::Oval(r, d, I(in)));
      Dump(saved.back());
    } else if (cmd == "Pcircle") {
      float x = F(in), y = F(in), r = F(in);
      saved.push_back(SkPath::Circle(x, y, r, D(in)));
      Dump(saved.back());
    } else if (cmd == "Prrect") {
      SkRRect rr = RadiiRRect(in);
      SkPathDirection d = D(in);
      saved.push_back(SkPath::RRect(rr, d, I(in)));
      Dump(saved.back());
    } else if (cmd == "Prxy") {
      SkRect r = R(in);
      float rx = F(in), ry = F(in);
      saved.push_back(SkPath::RRect(r, rx, ry, D(in)));
      Dump(saved.back());
    } else if (cmd == "Ppoly") {
      int n = I(in);
      std::vector<SkPoint> pts(n);
      for (auto& p : pts) {
        p.fX = F(in);
        p.fY = F(in);
      }
      bool closed = I(in) != 0;
      SkPathFillType ft = FT(in);
      saved.push_back(SkPath::Polygon(pts, closed, ft));
      Dump(saved.back());
    } else if (cmd == "Pline") {
      float x1 = F(in), y1 = F(in), x2 = F(in), y2 = F(in);
      saved.push_back(SkPath::Line({x1, y1}, {x2, y2}));
      Dump(saved.back());
    } else if (cmd == "Praw") {
      int nv = I(in);
      std::vector<SkPathVerb> verbs(nv);
      for (auto& v : verbs) {
        v = static_cast<SkPathVerb>(I(in));
      }
      int np = I(in);
      std::vector<SkPoint> pts(np);
      for (auto& p : pts) {
        p.fX = F(in);
        p.fY = F(in);
      }
      int nc = I(in);
      std::vector<float> conics(nc);
      for (auto& c : conics) {
        c = F(in);
      }
      SkPathFillType ft = FT(in);
      saved.push_back(SkPath::Raw(pts, verbs, conics, ft));
      Dump(saved.back());
    } else if (cmd == "tr") {
      const SkPath& p = saved[I(in)];
      float dx = F(in), dy = F(in);
      saved.push_back(p.makeOffset(dx, dy));
      Dump(saved.back());
    } else if (cmd == "mft") {
      const SkPath& p = saved[I(in)];
      saved.push_back(p.makeFillType(FT(in)));
      Dump(saved.back());
    } else if (cmd == "vol") {
      SkPath p = saved[I(in)];
      p.setIsVolatile(I(in) != 0);
      saved.push_back(p);
      Dump(saved.back());
    } else if (cmd == "eq") {
      int a = I(in), b = I(in);
      printf("eq=%d\n", saved[a] == saved[b]);
    } else if (cmd == "ct") {
      const SkPath& p = saved[I(in)];
      float x = F(in), y = F(in);
      printf("ct=%d\n", p.contains(x, y));
    } else if (cmd == "rr") {
      printf("rr");
      DumpRRect(RadiiRRect(in));
      printf("\n");
    } else if (cmd == "rrxy") {
      SkRect r = R(in);
      float rx = F(in), ry = F(in);
      printf("rr");
      DumpRRect(SkRRect::MakeRectXY(r, rx, ry));
      printf("\n");
    } else if (cmd == "rro") {
      printf("rr");
      DumpRRect(SkRRect::MakeOval(R(in)));
      printf("\n");
    } else {
      printf("unknown\n");
    }
  }
  return 0;
}
