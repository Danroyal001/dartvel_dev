// Not an upstream file: the Rust side of the DlPath oracle; mirrors
// oracle/dl_path_dump.cc (see tests/dl_path_oracle.rs).
#![forbid(unsafe_code)]

use std::cell::RefCell;
use std::io::{BufRead, Write};

use display_list::geometry::dl_geometry_types::*;
use display_list::geometry::dl_path::{DlPath, DlPathFillType};
use display_list::geometry::dl_path_builder::DlPathBuilder;
use impeller_geometry::path_source::{PathReceiver, PathSource};
use impeller_geometry::point::Point;
use impeller_geometry::scalar::Scalar;

thread_local! {
    static OUT: RefCell<String> = const { RefCell::new(String::new()) };
}

fn s(text: &str) {
    OUT.with(|o| o.borrow_mut().push_str(text));
}

fn h(f: f32) {
    s(&format!(" {:08x}", f.to_bits()));
}

fn hp(p: &DlPoint) {
    h(p.x);
    h(p.y);
}

fn hr(r: &DlRect) {
    h(r.get_left());
    h(r.get_top());
    h(r.get_right());
    h(r.get_bottom());
}

fn h_radii(radii: &DlRoundingRadii) {
    for size in [radii.top_left, radii.top_right, radii.bottom_left, radii.bottom_right] {
        h(size.width);
        h(size.height);
    }
}

struct Tokens<'a>(std::str::SplitWhitespace<'a>);

impl Tokens<'_> {
    fn f(&mut self) -> f32 {
        f32::from_bits(u32::from_str_radix(self.0.next().unwrap(), 16).unwrap())
    }
    fn i(&mut self) -> i32 {
        self.0.next().unwrap().parse().unwrap()
    }
    fn r(&mut self) -> DlRect {
        let (l, t, r, b) = (self.f(), self.f(), self.f(), self.f());
        DlRect::make_ltrb(l, t, r, b)
    }
    fn p(&mut self) -> DlPoint {
        let (x, y) = (self.f(), self.f());
        DlPoint { x, y }
    }
    fn ft(&mut self) -> DlPathFillType {
        if self.i() != 0 { DlPathFillType::kOdd } else { DlPathFillType::kNonZero }
    }
    fn radii(&mut self) -> DlRoundingRadii {
        let mut next = || {
            let (w, ht) = (self.f(), self.f());
            DlSize::new(w, ht)
        };
        let top_left = next();
        let top_right = next();
        let bottom_left = next();
        let bottom_right = next();
        DlRoundingRadii { top_left, top_right, bottom_left, bottom_right }
    }
}

struct Recorder {
    accept_conics: bool,
}

impl PathReceiver for Recorder {
    fn move_to(&mut self, p2: &Point, will_be_closed: bool) {
        s(" M");
        hp(p2);
        s(&format!(" {}", will_be_closed as i32));
    }
    fn line_to(&mut self, p2: &Point) {
        s(" L");
        hp(p2);
    }
    fn quad_to(&mut self, cp: &Point, p2: &Point) {
        s(" Q");
        hp(cp);
        hp(p2);
    }
    fn conic_to(&mut self, cp: &Point, p2: &Point, weight: Scalar) -> bool {
        if !self.accept_conics {
            return false;
        }
        s(" K");
        hp(cp);
        hp(p2);
        h(weight);
        true
    }
    fn cubic_to(&mut self, cp1: &Point, cp2: &Point, p2: &Point) {
        s(" C");
        hp(cp1);
        hp(cp2);
        hp(p2);
    }
    fn close(&mut self) {
        s(" Z");
    }
}

fn dump(path: &DlPath) {
    s(&format!(
        "dlpath empty={} ft={} convex={} vol={} b=",
        path.is_empty() as i32,
        path.get_fill_type() as i32,
        path.is_convex() as i32,
        path.is_volatile() as i32
    ));
    hr(&path.get_bounds());
    s("\n");
    let mut rect = DlRect::default();
    let mut closed = false;
    if path.is_rect(Some(&mut rect), Some(&mut closed)) {
        s("rect=1");
        hr(&rect);
        s(&format!(" closed={}\n", closed as i32));
    } else {
        s("rect=0\n");
    }
    if path.is_oval(Some(&mut rect)) {
        s("oval=1");
        hr(&rect);
        s("\n");
    } else {
        s("oval=0\n");
    }
    let mut rrect = DlRoundRect::default();
    let is_rrect = path.is_round_rect(Some(&mut rrect));
    s(&format!("rrect={}", is_rrect as i32));
    hr(rrect.get_bounds());
    h_radii(rrect.get_radii());
    s("\n");
    let (mut start, mut end) = (DlPoint::default(), DlPoint::default());
    if path.is_line(&mut start, &mut end) {
        s("line=1");
        hp(&start);
        hp(&end);
        s("\n");
    } else {
        s("line=0\n");
    }
    for accept in [true, false] {
        s(&format!("dispatch{}:", accept as i32));
        path.dispatch(&mut Recorder { accept_conics: accept });
        s("\n");
    }
}

fn main() {
    let stdin = std::io::stdin();
    let mut saved: Vec<DlPath> = Vec::new();
    let mut builder = DlPathBuilder::new();
    for line in stdin.lock().lines() {
        let line = line.unwrap();
        let mut t = Tokens(line.split_whitespace());
        let Some(cmd) = t.0.next() else { continue };
        s(&format!("> {cmd}\n"));
        match cmd {
            "b" => builder = DlPathBuilder::new(),
            "ft" => {
                let ft = t.ft();
                builder.set_fill_type(ft);
            }
            "m" => {
                let p = t.p();
                builder.move_to(p);
            }
            "l" => {
                let p = t.p();
                builder.line_to(p);
            }
            "q" => {
                let (cp, p2) = (t.p(), t.p());
                builder.quadratic_curve_to(cp, p2);
            }
            "c" => {
                let (cp, p2, w) = (t.p(), t.p(), t.f());
                builder.conic_curve_to(cp, p2, w);
            }
            "k" => {
                let (cp1, cp2, p2) = (t.p(), t.p(), t.p());
                builder.cubic_curve_to(cp1, cp2, p2);
            }
            "z" => {
                builder.close();
            }
            "ar" => {
                let r = t.r();
                builder.add_rect(&r);
            }
            "ao" => {
                let r = t.r();
                builder.add_oval(&r);
            }
            "ac" => {
                let (c, r) = (t.p(), t.f());
                builder.add_circle(c, r);
            }
            "arr" => {
                let (r, radii) = (t.r(), t.radii());
                builder.add_round_rect(&DlRoundRect::make_rect_radii(&r, &radii));
            }
            "arse" => {
                let (r, radii) = (t.r(), t.radii());
                builder.add_round_superellipse(&DlRoundSuperellipse::make_rect_radii(&r, &radii));
            }
            "aa" => {
                let (r, st, sw, c) = (t.r(), t.f(), t.f(), t.i());
                builder.add_arc(&r, DlDegrees::new(st), DlDegrees::new(sw), c != 0);
            }
            "ap" => {
                let i = t.i() as usize;
                builder.add_path(&saved[i]);
            }
            "copy" => {
                saved.push(builder.copy_path());
                dump(saved.last().unwrap());
            }
            "take" => {
                saved.push(builder.take_path());
                dump(saved.last().unwrap());
            }
            "Mrect" => {
                let r = t.r();
                saved.push(DlPath::make_rect(&r));
                dump(saved.last().unwrap());
            }
            "Mxywh" => {
                let (x, y, w, ht) = (t.f(), t.f(), t.f(), t.f());
                saved.push(DlPath::make_rect_xywh(x, y, w, ht));
                dump(saved.last().unwrap());
            }
            "Moval" => {
                let r = t.r();
                saved.push(DlPath::make_oval(&r));
                dump(saved.last().unwrap());
            }
            "Mcircle" => {
                let (c, r) = (t.p(), t.f());
                saved.push(DlPath::make_circle(c, r));
                dump(saved.last().unwrap());
            }
            "Mrrect" => {
                let (r, radii) = (t.r(), t.radii());
                saved.push(DlPath::make_round_rect(&DlRoundRect::make_rect_radii(&r, &radii)));
                dump(saved.last().unwrap());
            }
            "Mrrxy" => {
                let (r, rx, ry, ccw) = (t.r(), t.f(), t.f(), t.i());
                saved.push(DlPath::make_round_rect_xy(&r, rx, ry, ccw != 0));
                dump(saved.last().unwrap());
            }
            "Mrse" => {
                let (r, radii) = (t.r(), t.radii());
                saved.push(DlPath::make_round_superellipse(&DlRoundSuperellipse::make_rect_radii(&r, &radii)));
                dump(saved.last().unwrap());
            }
            "Mline" => {
                let (a, b) = (t.p(), t.p());
                saved.push(DlPath::make_line(a, b));
                dump(saved.last().unwrap());
            }
            "Mpoly" => {
                let n = t.i() as usize;
                let pts: Vec<DlPoint> = (0..n).map(|_| t.p()).collect();
                let close = t.i() != 0;
                let ft = t.ft();
                saved.push(DlPath::make_poly(&pts, close, ft));
                dump(saved.last().unwrap());
            }
            "Marc" => {
                let (r, st, sw, c) = (t.r(), t.f(), t.f(), t.i());
                saved.push(DlPath::make_arc(&r, DlDegrees::new(st), DlDegrees::new(sw), c != 0));
                dump(saved.last().unwrap());
            }
            "off" => {
                let i = t.i() as usize;
                let p = t.p();
                let out = saved[i].with_offset(p);
                saved.push(out);
                dump(saved.last().unwrap());
            }
            "wft" => {
                let i = t.i() as usize;
                let ft = t.ft();
                let out = saved[i].with_fill_type(ft);
                saved.push(out);
                dump(saved.last().unwrap());
            }
            "add" => {
                let (a, b) = (t.i() as usize, t.i() as usize);
                let out = &saved[a] + &saved[b];
                saved.push(out);
                dump(saved.last().unwrap());
            }
            "eq" => {
                let (a, b) = (t.i() as usize, t.i() as usize);
                s(&format!("eq={}\n", (saved[a] == saved[b]) as i32));
            }
            "ct" => {
                let i = t.i() as usize;
                let p = t.p();
                s(&format!("ct={}\n", saved[i].contains(p) as i32));
            }
            _ => s("unknown\n"),
        }
    }
    OUT.with(|o| std::io::stdout().write_all(o.borrow().as_bytes()).unwrap());
}
