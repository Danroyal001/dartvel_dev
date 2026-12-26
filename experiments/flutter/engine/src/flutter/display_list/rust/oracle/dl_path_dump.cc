// Not an upstream file: the C++ side of the DlPath oracle. It drives
// unchanged upstream dl_path.cc and dl_path_builder.cc (over unchanged Skia
// at the revision DEPS pins) with the command script on stdin and prints
// every observable result; src/bin/dl_path_dump.rs prints the same from the
// Rust port and tests/dl_path_oracle.rs compares them byte for byte. Floats
// are read and written as the hex bits of their IEEE value.
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>

#include "flutter/display_list/geometry/dl_path.h"
#include "flutter/display_list/geometry/dl_path_builder.h"

using namespace flutter;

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

void HP(const DlPoint& p) {
  H(p.x);
  H(p.y);
}

void HR(const DlRect& r) {
  H(r.GetLeft());
  H(r.GetTop());
  H(r.GetRight());
  H(r.GetBottom());
}

DlRect R(std::istream& in) {
  float l = F(in), t = F(in), r = F(in), b = F(in);
  return DlRect::MakeLTRB(l, t, r, b);
}

DlPoint P(std::istream& in) {
  float x = F(in), y = F(in);
  return DlPoint(x, y);
}

DlPathFillType FT(std::istream& in) {
  return I(in) ? DlPathFillType::kOdd : DlPathFillType::kNonZero;
}

DlRoundingRadii Radii(std::istream& in) {
  DlRoundingRadii radii;
  DlSize* sizes[4] = {&radii.top_left, &radii.top_right, &radii.bottom_left,
                      &radii.bottom_right};
  for (DlSize* size : sizes) {
    float width = F(in);
    float height = F(in);
    *size = DlSize(width, height);
  }
  return radii;
}

void HRadii(const DlRoundingRadii& radii) {
  H(radii.top_left.width);
  H(radii.top_left.height);
  H(radii.top_right.width);
  H(radii.top_right.height);
  H(radii.bottom_left.width);
  H(radii.bottom_left.height);
  H(radii.bottom_right.width);
  H(radii.bottom_right.height);
}

class Recorder : public DlPathReceiver {
 public:
  explicit Recorder(bool accept_conics) : accept_conics_(accept_conics) {}
  void MoveTo(const DlPoint& p2, bool will_be_closed) override {
    printf(" M");
    HP(p2);
    printf(" %d", will_be_closed);
  }
  void LineTo(const DlPoint& p2) override {
    printf(" L");
    HP(p2);
  }
  void QuadTo(const DlPoint& cp, const DlPoint& p2) override {
    printf(" Q");
    HP(cp);
    HP(p2);
  }
  bool ConicTo(const DlPoint& cp, const DlPoint& p2, DlScalar weight) override {
    if (!accept_conics_) {
      return false;
    }
    printf(" K");
    HP(cp);
    HP(p2);
    H(weight);
    return true;
  }
  void CubicTo(const DlPoint& cp1, const DlPoint& cp2,
               const DlPoint& p2) override {
    printf(" C");
    HP(cp1);
    HP(cp2);
    HP(p2);
  }
  void Close() override { printf(" Z"); }

 private:
  bool accept_conics_;
};



void Dump(const DlPath& path) {
  printf("dlpath empty=%d ft=%d convex=%d vol=%d b=", path.IsEmpty(),
         static_cast<int>(path.GetFillType()), path.IsConvex(),
         path.IsVolatile());
  HR(path.GetBounds());
  printf("\n");
  DlRect rect;
  bool closed = false;
  if (path.IsRect(&rect, &closed)) {
    printf("rect=1");
    HR(rect);
    printf(" closed=%d\n", closed);
  } else {
    printf("rect=0\n");
  }
  if (path.IsOval(&rect)) {
    printf("oval=1");
    HR(rect);
    printf("\n");
  } else {
    printf("oval=0\n");
  }
  DlRoundRect rrect;
  bool is_rrect = path.IsRoundRect(&rrect);
  printf("rrect=%d", is_rrect);
  HR(rrect.GetBounds());
  HRadii(rrect.GetRadii());
  printf("\n");
  DlPoint start, end;
  if (path.IsLine(&start, &end)) {
    printf("line=1");
    HP(start);
    HP(end);
    printf("\n");
  } else {
    printf("line=0\n");
  }
  for (bool accept : {true, false}) {
    Recorder recorder(accept);
    printf("dispatch%d:", accept);
    path.Dispatch(recorder);
    printf("\n");
  }
}

}  // namespace

int main() {
  std::vector<DlPath> saved;
  DlPathBuilder builder;
  std::string line;
  while (std::getline(std::cin, line)) {
    std::istringstream in(line);
    std::string cmd;
    if (!(in >> cmd)) {
      continue;
    }
    printf("> %s\n", cmd.c_str());
    if (cmd == "b") {
      builder = DlPathBuilder();
    } else if (cmd == "ft") {
      builder.SetFillType(FT(in));
    } else if (cmd == "m") {
      builder.MoveTo(P(in));
    } else if (cmd == "l") {
      builder.LineTo(P(in));
    } else if (cmd == "q") {
      DlPoint cp = P(in);
      builder.QuadraticCurveTo(cp, P(in));
    } else if (cmd == "c") {
      DlPoint cp = P(in);
      DlPoint p2 = P(in);
      builder.ConicCurveTo(cp, p2, F(in));
    } else if (cmd == "k") {
      DlPoint cp1 = P(in);
      DlPoint cp2 = P(in);
      builder.CubicCurveTo(cp1, cp2, P(in));
    } else if (cmd == "z") {
      builder.Close();
    } else if (cmd == "ar") {
      builder.AddRect(R(in));
    } else if (cmd == "ao") {
      builder.AddOval(R(in));
    } else if (cmd == "ac") {
      DlPoint c = P(in);
      builder.AddCircle(c, F(in));
    } else if (cmd == "arr") {
      DlRect r = R(in);
      builder.AddRoundRect(DlRoundRect::MakeRectRadii(r, Radii(in)));
    } else if (cmd == "arse") {
      DlRect r = R(in);
      builder.AddRoundSuperellipse(
          DlRoundSuperellipse::MakeRectRadii(r, Radii(in)));
    } else if (cmd == "aa") {
      DlRect r = R(in);
      float s = F(in), w = F(in);
      builder.AddArc(r, DlDegrees(s), DlDegrees(w), I(in) != 0);
    } else if (cmd == "ap") {
      builder.AddPath(saved[I(in)]);
    } else if (cmd == "copy") {
      saved.push_back(builder.CopyPath());
      Dump(saved.back());
    } else if (cmd == "take") {
      saved.push_back(builder.TakePath());
      Dump(saved.back());
    } else if (cmd == "Mrect") {
      saved.push_back(DlPath::MakeRect(R(in)));
      Dump(saved.back());
    } else if (cmd == "Mxywh") {
      float x = F(in), y = F(in), w = F(in), h = F(in);
      saved.push_back(DlPath::MakeRectXYWH(x, y, w, h));
      Dump(saved.back());
    } else if (cmd == "Moval") {
      saved.push_back(DlPath::MakeOval(R(in)));
      Dump(saved.back());
    } else if (cmd == "Mcircle") {
      DlPoint c = P(in);
      saved.push_back(DlPath::MakeCircle(c, F(in)));
      Dump(saved.back());
    } else if (cmd == "Mrrect") {
      DlRect r = R(in);
      saved.push_back(
          DlPath::MakeRoundRect(DlRoundRect::MakeRectRadii(r, Radii(in))));
      Dump(saved.back());
    } else if (cmd == "Mrrxy") {
      DlRect r = R(in);
      float rx = F(in), ry = F(in);
      saved.push_back(DlPath::MakeRoundRectXY(r, rx, ry, I(in) != 0));
      Dump(saved.back());
    } else if (cmd == "Mrse") {
      DlRect r = R(in);
      saved.push_back(DlPath::MakeRoundSuperellipse(
          DlRoundSuperellipse::MakeRectRadii(r, Radii(in))));
      Dump(saved.back());
    } else if (cmd == "Mline") {
      DlPoint a = P(in);
      saved.push_back(DlPath::MakeLine(a, P(in)));
      Dump(saved.back());
    } else if (cmd == "Mpoly") {
      int n = I(in);
      std::vector<DlPoint> pts;
      for (int i = 0; i < n; i++) {
        pts.push_back(P(in));
      }
      bool close = I(in) != 0;
      DlPathFillType ft = FT(in);
      saved.push_back(DlPath::MakePoly(pts.data(), n, close, ft));
      Dump(saved.back());
    } else if (cmd == "Marc") {
      DlRect r = R(in);
      float s = F(in), w = F(in);
      saved.push_back(
          DlPath::MakeArc(r, DlDegrees(s), DlDegrees(w), I(in) != 0));
      Dump(saved.back());
    } else if (cmd == "off") {
      const DlPath& p = saved[I(in)];
      saved.push_back(p.WithOffset(P(in)));
      Dump(saved.back());
    } else if (cmd == "wft") {
      const DlPath& p = saved[I(in)];
      saved.push_back(p.WithFillType(FT(in)));
      Dump(saved.back());
    } else if (cmd == "add") {
      int a = I(in), b = I(in);
      saved.push_back(saved[a] + saved[b]);
      Dump(saved.back());
    } else if (cmd == "eq") {
      int a = I(in), b = I(in);
      printf("eq=%d\n", saved[a] == saved[b]);
    } else if (cmd == "ct") {
      const DlPath& p = saved[I(in)];
      printf("ct=%d\n", p.Contains(P(in)));
    } else {
      printf("unknown\n");
    }
  }
  return 0;
}
