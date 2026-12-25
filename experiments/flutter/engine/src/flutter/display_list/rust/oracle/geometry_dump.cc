// Not an upstream file: drives unchanged upstream dl_region.cc and
// dl_rtree.cc from stdin and prints every observable result, for byte
// comparison with the Rust driver (src/bin/display_list_geometry_dump.rs).
//
// Input lines:
//   region <n1> (l t r b)*n1 <n2> (l t r b)*n2      integer rectangles
//   color <a r g b as f32 bits> <space> <opacity bits>
//   storage <n> (bytes)*n
//   rtree <n> (l t r b as f32 bits)*n <q> (l t r b f32 bits)*q
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <iostream>
#include <string>
#include <vector>

#include "flutter/display_list/dl_color.h"
#include "flutter/display_list/dl_storage.h"
#include "flutter/display_list/geometry/dl_region.h"
#include "flutter/display_list/geometry/dl_rtree.h"

using flutter::DlIRect;
using flutter::DlRect;
using flutter::DlRegion;
using flutter::DlRTree;

static void PrintIRect(const DlIRect& r) {
  printf(" [%d %d %d %d]", r.GetLeft(), r.GetTop(), r.GetRight(),
         r.GetBottom());
}

static uint32_t Bits(float f) {
  uint32_t u;
  memcpy(&u, &f, 4);
  return u;
}

static float FromBits(uint32_t u) {
  float f;
  memcpy(&f, &u, 4);
  return f;
}

static void PrintRect(const DlRect& r) {
  printf(" [%08x %08x %08x %08x]", Bits(r.GetLeft()), Bits(r.GetTop()),
         Bits(r.GetRight()), Bits(r.GetBottom()));
}

static void PrintRegion(const char* name, const DlRegion& region) {
  printf("%s empty=%d simple=%d complex=%d bounds", name, region.isEmpty(),
         region.isSimple(), region.isComplex());
  PrintIRect(region.bounds());
  printf("\n%s rects", name);
  for (auto& r : region.getRects(false)) {
    PrintIRect(r);
  }
  printf("\n%s deband", name);
  for (auto& r : region.getRects(true)) {
    PrintIRect(r);
  }
  printf("\n");
}

static std::vector<DlIRect> ReadIRects() {
  size_t n;
  std::cin >> n;
  std::vector<DlIRect> rects;
  for (size_t i = 0; i < n; i++) {
    int32_t l, t, r, b;
    std::cin >> l >> t >> r >> b;
    rects.push_back(DlIRect::MakeLTRB(l, t, r, b));
  }
  return rects;
}

static std::vector<DlRect> ReadRects() {
  size_t n;
  std::cin >> n;
  std::vector<DlRect> rects;
  for (size_t i = 0; i < n; i++) {
    uint32_t l, t, r, b;
    std::cin >> l >> t >> r >> b;
    rects.push_back(DlRect::MakeLTRB(FromBits(l), FromBits(t), FromBits(r),
                                     FromBits(b)));
  }
  return rects;
}

int main() {
  std::string op;
  while (std::cin >> op) {
    if (op == "region") {
      auto rects1 = ReadIRects();
      auto rects2 = ReadIRects();
      DlRegion region1(rects1);
      DlRegion region2(rects2);
      PrintRegion("a", region1);
      PrintRegion("b", region2);
      printf("intersects %d %d\n", region1.intersects(region2),
             region2.intersects(region1));
      printf("intersects-rect");
      for (auto& r : region2.getRects(true)) {
        printf(" %d", region1.intersects(r));
      }
      for (auto& r : rects1) {
        printf(" %d", region2.intersects(r));
      }
      printf("\n");
      PrintRegion("union", DlRegion::MakeUnion(region1, region2));
      PrintRegion("intersection", DlRegion::MakeIntersection(region1, region2));
      if (!rects1.empty()) {
        PrintRegion("single", DlRegion(rects1[0]));
        PrintRegion("single-union",
                    DlRegion::MakeUnion(DlRegion(rects1[0]), region2));
        PrintRegion("single-intersection",
                    DlRegion::MakeIntersection(region2, DlRegion(rects1[0])));
      }
    } else if (op == "rtree") {
      auto rects = ReadRects();
      auto queries = ReadRects();
      std::vector<int> ids;
      for (size_t i = 0; i < rects.size(); i++) {
        ids.push_back(static_cast<int>(i * 7 + 3));
      }
      for (int variant = 0; variant < 3; variant++) {
        const int* id_ptr = variant == 0 ? nullptr : ids.data();
        DlRTree tree = variant == 2
                           ? DlRTree(rects.data(), rects.size(), id_ptr,
                                     [](int id) { return id % 3 != 0; }, -7)
                           : DlRTree(rects.data(), rects.size(), id_ptr);
        printf("tree %d leaves=%d nodes=%d bytes=%zu bounds", variant,
               tree.leaf_count(), tree.node_count(), tree.bytes_used());
        PrintRect(tree.bounds());
        printf("\n");
        for (int i = -1; i <= tree.leaf_count(); i++) {
          printf("leaf %d id=%d", i, tree.id(i));
          PrintRect(tree.bounds(i));
          printf("\n");
        }
        PrintRegion("tree-region", tree.region());
        for (auto& q : queries) {
          std::vector<int> results;
          tree.search(q, &results);
          printf("search");
          for (int r : results) {
            printf(" %d", r);
          }
          printf("\nconsolidate");
          for (auto& r : tree.searchAndConsolidateRects(q, true)) {
            PrintRect(r);
          }
          printf("\nconsolidate-nodeband");
          for (auto& r : tree.searchAndConsolidateRects(q, false)) {
            PrintRect(r);
          }
          printf("\n");
          PrintRegion("query-region", tree.region(q));
        }
      }
    } else if (op == "color") {
      uint32_t a, r, g, b, opacity;
      int space;
      std::cin >> a >> r >> g >> b >> space >> opacity;
      flutter::DlColor color(FromBits(a), FromBits(r), FromBits(g), FromBits(b),
                             static_cast<flutter::DlColorSpace>(space));
      auto print = [](const char* name, const flutter::DlColor& c) {
        printf("%s %08x %08x %08x %08x %d\n", name, Bits(c.getAlphaF()),
               Bits(c.getRedF()), Bits(c.getGreenF()), Bits(c.getBlueF()),
               static_cast<int>(c.getColorSpace()));
      };
      print("color", color);
      auto srgb = color.withColorSpace(flutter::DlColorSpace::kSRGB);
      print("srgb", srgb);
      if (color.getColorSpace() != flutter::DlColorSpace::kSRGB ||
          space == 0) {
        print("extended",
              color.withColorSpace(flutter::DlColorSpace::kExtendedSRGB));
      }
      printf("argb %08x opaque=%d transparent=%d\n", color.argb(),
             color.isOpaque(), color.isTransparent());
      printf("channels %d %d %d %d\n", srgb.getAlpha(), srgb.getRed(),
             srgb.getGreen(), srgb.getBlue());
      auto modulated = srgb.modulateOpacity(FromBits(opacity));
      print("modulated", modulated);
      print("with", srgb.withAlpha(0x12).withRed(0x34).withGreen(0x56).withBlue(
                        0x78));
      print("withf", color.withAlphaF(FromBits(opacity))
                         .withRedF(FromBits(b))
                         .withGreenF(FromBits(r))
                         .withBlueF(FromBits(g)));
      printf("close %d %d eq %d\n", color.isClose(srgb),
             color.isClose(srgb, FromBits(opacity)), color == srgb);
      printf("alpha %d opacity %08x\n",
             flutter::DlColor::toAlpha(srgb.getAlphaF()),
             Bits(flutter::DlColor::toOpacity(a & 0xff)));
    } else if (op == "storage") {
      size_t n;
      std::cin >> n;
      flutter::DisplayListStorage storage;
      for (size_t i = 0; i < n; i++) {
        size_t bytes;
        std::cin >> bytes;
        uint8_t* p = storage.allocate(bytes);
        for (size_t k = 0; k < bytes; k++) {
          p[k] = static_cast<uint8_t>(i + k);
        }
        printf("storage size=%zu capacity=%zu offset=%td\n",
               storage.size(), storage.capacity(), p - storage.base());
      }
      storage.trim();
      unsigned sum = 0;
      for (size_t k = 0; k < storage.size(); k++) {
        sum = sum * 31 + storage.base()[k];
      }
      printf("trim size=%zu capacity=%zu sum=%u next=%zu\n", storage.size(),
             storage.capacity(), sum,
             flutter::DisplayListStorage::NextPowerOfTwoSize(n * 1000 + 1));
    } else {
      fprintf(stderr, "unknown op %s\n", op.c_str());
      return 1;
    }
  }
  return 0;
}
