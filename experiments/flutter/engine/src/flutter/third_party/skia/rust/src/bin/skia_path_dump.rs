// Not an upstream file: the Rust side of the skia_path oracle; mirrors
// oracle/skia_path_dump.cc line for line (see tests/oracle.rs).
#![forbid(unsafe_code)]

use std::io::{BufRead, Write};

use skia_path::core::sk_rrect::SkRRect;
use skia_path::*;

struct Tokens<'a>(std::str::SplitWhitespace<'a>);

impl Tokens<'_> {
    fn f(&mut self) -> f32 {
        f32::from_bits(u32::from_str_radix(self.0.next().unwrap(), 16).unwrap())
    }
    fn i(&mut self) -> i32 {
        self.0.next().unwrap().parse().unwrap()
    }
    fn r(&mut self) -> SkRect {
        let (l, t, r, b) = (self.f(), self.f(), self.f(), self.f());
        SkRect::make_ltrb(l, t, r, b)
    }
    fn d(&mut self) -> SkPathDirection {
        if self.i() != 0 { SkPathDirection::CCW } else { SkPathDirection::CW }
    }
    fn ft(&mut self) -> SkPathFillType {
        SkPathFillType::from_u8((self.i() & 3) as u8)
    }
    fn radii_rrect(&mut self) -> SkRRect {
        let r = self.r();
        let mut radii = [SkVector::default(); 4];
        for v in radii.iter_mut() {
            v.x = self.f();
            v.y = self.f();
        }
        SkRRect::make_rect_radii(&r, &radii)
    }
}

struct Out(String);

impl Out {
    fn h(&mut self, f: f32) {
        self.0.push_str(&format!(" {:08x}", f.to_bits()));
    }
    fn hr(&mut self, r: &SkRect) {
        self.h(r.left);
        self.h(r.top);
        self.h(r.right);
        self.h(r.bottom);
    }
    fn s(&mut self, s: &str) {
        self.0.push_str(s);
    }

    fn rrect(&mut self, rr: &SkRRect) {
        self.s(&format!(" type={}", rr.get_type() as i32));
        self.hr(rr.rect());
        for i in 0..4 {
            self.h(rr.radii(i).x);
            self.h(rr.radii(i).y);
        }
        self.s(&format!(" valid={}", rr.is_valid() as i32));
    }

    fn iter(&mut self, path: &SkPath, force_close: bool) {
        self.s(&format!("iter{}:", force_close as i32));
        let mut iter = path.iter(force_close);
        let mut pts = [SkPoint::default(); 4];
        for _ in 0..100000 {
            let verb = iter.next(&mut pts);
            let n = match verb {
                SkPathIterVerb::Move => 1,
                SkPathIterVerb::Line => 2,
                SkPathIterVerb::Quad | SkPathIterVerb::Conic => 3,
                SkPathIterVerb::Cubic => 4,
                SkPathIterVerb::Close | SkPathIterVerb::Done => 0,
            };
            self.s(&format!(" {}", verb as i32));
            for p in pts.iter().take(n) {
                self.h(p.x);
                self.h(p.y);
            }
            if verb == SkPathIterVerb::Conic {
                self.s(" w");
                self.h(iter.conic_weight());
            }
            if verb == SkPathIterVerb::Line {
                self.s(&format!(" cl={}", iter.is_close_line() as i32));
            }
            self.s(&format!(" cc={}", iter.is_closed_contour() as i32));
            if verb == SkPathIterVerb::Done {
                break;
            }
        }
        self.s("\n");
    }

    fn dump(&mut self, path: &SkPath) {
        self.s(&format!(
            "path ft={} vol={} fin={} empty={} last={} seg={} verbs=",
            path.get_fill_type() as i32,
            path.is_volatile() as i32,
            path.is_finite() as i32,
            path.is_empty() as i32,
            path.is_last_contour_closed() as i32,
            path.get_segment_masks()
        ));
        for v in path.verbs() {
            self.s(&format!("{}", *v as i32));
        }
        self.s(" pts=");
        for p in path.points() {
            self.h(p.x);
            self.h(p.y);
        }
        self.s(" w=");
        for w in path.conic_weights() {
            self.h(*w);
        }
        self.s(" b=");
        self.hr(path.get_bounds());
        self.s("\n");
        match path.is_rect() {
            Some((r, closed, dir)) => {
                self.s("rect=1");
                self.hr(&r);
                self.s(&format!(" closed={} dir={}\n", closed as i32, dir as i32));
            }
            None => self.s("rect=0\n"),
        }
        match path.is_oval() {
            Some(r) => {
                self.s("oval=1");
                self.hr(&r);
                self.s("\n");
            }
            None => self.s("oval=0\n"),
        }
        match path.is_rrect() {
            Some(rr) => {
                self.s("rrect=1");
                self.rrect(&rr);
                self.s("\n");
            }
            None => self.s("rrect=0\n"),
        }
        match path.is_line() {
            Some(line) => {
                self.s("line=1");
                self.h(line[0].x);
                self.h(line[0].y);
                self.h(line[1].x);
                self.h(line[1].y);
                self.s("\n");
            }
            None => self.s("line=0\n"),
        }
        self.s(&format!("convex={}\n", path.is_convex() as i32));
        self.iter(path, false);
        self.iter(path, true);
    }
}

fn main() {
    let stdin = std::io::stdin();
    let mut saved: Vec<SkPath> = Vec::new();
    let mut builder = SkPathBuilder::new();
    let mut out = Out(String::new());
    for line in stdin.lock().lines() {
        let line = line.unwrap();
        let mut t = Tokens(line.split_whitespace());
        let Some(cmd) = t.0.next() else { continue };
        out.s(&format!("> {cmd}\n"));
        match cmd {
            "b" => builder = SkPathBuilder::new(),
            "ft" => {
                let ft = t.ft();
                builder.set_fill_type(ft);
            }
            "m" => {
                let (x, y) = (t.f(), t.f());
                builder.move_to(SkPoint::make(x, y));
            }
            "l" => {
                let (x, y) = (t.f(), t.f());
                builder.line_to(SkPoint::make(x, y));
            }
            "q" => {
                let (x1, y1, x2, y2) = (t.f(), t.f(), t.f(), t.f());
                builder.quad_to(SkPoint::make(x1, y1), SkPoint::make(x2, y2));
            }
            "c" => {
                let (x1, y1, x2, y2, w) = (t.f(), t.f(), t.f(), t.f(), t.f());
                builder.conic_to(SkPoint::make(x1, y1), SkPoint::make(x2, y2), w);
            }
            "k" => {
                let (x1, y1, x2, y2, x3, y3) = (t.f(), t.f(), t.f(), t.f(), t.f(), t.f());
                builder.cubic_to(SkPoint::make(x1, y1), SkPoint::make(x2, y2), SkPoint::make(x3, y3));
            }
            "z" => {
                builder.close();
            }
            "ar" => {
                let (r, d, i) = (t.r(), t.d(), t.i());
                builder.add_rect(&r, d, i as u32);
            }
            "ao" => {
                let (r, d, i) = (t.r(), t.d(), t.i());
                builder.add_oval(&r, d, i as u32);
            }
            "ac" => {
                let (x, y, r, d) = (t.f(), t.f(), t.f(), t.d());
                builder.add_circle(SkPoint::make(x, y), r, d);
            }
            "arr" => {
                let (rr, d, i) = (t.radii_rrect(), t.d(), t.i());
                builder.add_rrect(&rr, d, i as u32);
            }
            "arxy" => {
                let (r, rx, ry, d) = (t.r(), t.f(), t.f(), t.d());
                let rr = SkRRect::make_rect_xy(&r, rx, ry);
                builder.add_rrect(&rr, d, if d == SkPathDirection::CW { 6 } else { 7 });
            }
            "at" => {
                let (r, s, w, f) = (t.r(), t.f(), t.f(), t.i());
                builder.arc_to(&r, s, w, f != 0);
            }
            "ap" => {
                let i = t.i() as usize;
                builder.add_path(&saved[i]);
            }
            "from" => {
                let i = t.i() as usize;
                builder = SkPathBuilder::from_path(&saved[i]);
            }
            "bct" => {
                let (x, y) = (t.f(), t.f());
                out.s(&format!("bct={}\n", builder.contains(SkPoint::make(x, y)) as i32));
            }
            "snap" => {
                saved.push(builder.snapshot());
                out.dump(saved.last().unwrap());
            }
            "det" => {
                saved.push(builder.detach());
                out.dump(saved.last().unwrap());
            }
            "Prect" => {
                let (r, ft, d, i) = (t.r(), t.ft(), t.d(), t.i());
                saved.push(SkPath::rect_with(&r, ft, d, i as u32));
                out.dump(saved.last().unwrap());
            }
            "Poval" => {
                let (r, d, i) = (t.r(), t.d(), t.i());
                saved.push(SkPath::oval_with(&r, d, i as u32));
                out.dump(saved.last().unwrap());
            }
            "Pcircle" => {
                let (x, y, r, d) = (t.f(), t.f(), t.f(), t.d());
                saved.push(SkPath::circle(x, y, r, d));
                out.dump(saved.last().unwrap());
            }
            "Prrect" => {
                let (rr, d, i) = (t.radii_rrect(), t.d(), t.i());
                saved.push(SkPath::rrect_with(&rr, d, i as u32));
                out.dump(saved.last().unwrap());
            }
            "Prxy" => {
                let (r, rx, ry, d) = (t.r(), t.f(), t.f(), t.d());
                saved.push(SkPath::rrect_xy(&r, rx, ry, d));
                out.dump(saved.last().unwrap());
            }
            "Ppoly" => {
                let n = t.i() as usize;
                let pts: Vec<SkPoint> = (0..n).map(|_| SkPoint::make(t.f(), t.f())).collect();
                let closed = t.i() != 0;
                let ft = t.ft();
                saved.push(SkPath::polygon(&pts, closed, ft, false));
                out.dump(saved.last().unwrap());
            }
            "Pline" => {
                let (x1, y1, x2, y2) = (t.f(), t.f(), t.f(), t.f());
                saved.push(SkPath::line(SkPoint::make(x1, y1), SkPoint::make(x2, y2)));
                out.dump(saved.last().unwrap());
            }
            "Praw" => {
                let nv = t.i() as usize;
                let verbs: Vec<i32> = (0..nv).map(|_| t.i()).collect();
                let np = t.i() as usize;
                let pts: Vec<SkPoint> = (0..np).map(|_| SkPoint::make(t.f(), t.f())).collect();
                let nc = t.i() as usize;
                let conics: Vec<f32> = (0..nc).map(|_| t.f()).collect();
                let ft = t.ft();
                // Out-of-range verbs make the path invalid upstream; the
                // generator only emits 0..=5.
                let verbs: Vec<SkPathVerb> = verbs.iter().map(|v| SkPathVerb::from_u8(*v as u8).unwrap()).collect();
                saved.push(SkPath::raw_path(&pts, &verbs, &conics, ft, false));
                out.dump(saved.last().unwrap());
            }
            "tr" => {
                let i = t.i() as usize;
                let (dx, dy) = (t.f(), t.f());
                let p = saved[i].make_offset(dx, dy);
                saved.push(p);
                out.dump(saved.last().unwrap());
            }
            "mft" => {
                let i = t.i() as usize;
                let ft = t.ft();
                let p = saved[i].make_fill_type(ft);
                saved.push(p);
                out.dump(saved.last().unwrap());
            }
            "vol" => {
                let i = t.i() as usize;
                let mut p = saved[i].clone();
                p.set_is_volatile(t.i() != 0);
                saved.push(p);
                out.dump(saved.last().unwrap());
            }
            "eq" => {
                let (a, b) = (t.i() as usize, t.i() as usize);
                out.s(&format!("eq={}\n", (saved[a] == saved[b]) as i32));
            }
            "ct" => {
                let i = t.i() as usize;
                let (x, y) = (t.f(), t.f());
                out.s(&format!("ct={}\n", saved[i].contains(x, y) as i32));
            }
            "rr" => {
                out.s("rr");
                let rr = t.radii_rrect();
                out.rrect(&rr);
                out.s("\n");
            }
            "rrxy" => {
                let (r, rx, ry) = (t.r(), t.f(), t.f());
                out.s("rr");
                out.rrect(&SkRRect::make_rect_xy(&r, rx, ry));
                out.s("\n");
            }
            "rro" => {
                out.s("rr");
                let r = t.r();
                out.rrect(&SkRRect::make_oval(&r));
                out.s("\n");
            }
            _ => out.s("unknown\n"),
        }
    }
    std::io::stdout().write_all(out.0.as_bytes()).unwrap();
}
