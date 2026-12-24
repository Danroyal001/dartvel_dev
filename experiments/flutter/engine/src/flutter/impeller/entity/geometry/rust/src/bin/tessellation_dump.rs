// Not an upstream file: the oracle driver over the Rust ports of
// flutter/impeller/tessellator and the stroke and fill path geometry.
//
// The same program as oracle/tessellation_dump.cc (which runs upstream's
// C++), statement for statement: the same inputs from the same splitmix64
// stream, printed the same way. tests/oracle.rs compares the two outputs
// byte for byte.
//
//   tessellation_dump <suite> <seed> <cases>

use std::fmt::Write as _;
use std::io::Write as _;

use impeller_entity_geometry::fill_path_geometry::{FillDiffRoundRectGeometry, FillPathGeometry, FillPathSourceGeometry};
use impeller_entity_geometry::geometry::{ContentContext, Entity, Geometry, GeometryResult};
use impeller_entity_geometry::stroke_path_geometry::{
    ArcStrokeGeometry, StrokeDashedLineGeometry, StrokeDiffRoundRectGeometry, StrokePathGeometry,
};
use impeller_geometry::arc::Arc;
use impeller_geometry::dashed_line_path_source::DashedLinePathSource;
use impeller_geometry::matrix::Matrix;
use impeller_geometry::path_source::{EllipsePathSource, FillType, PathReceiver, PathSource, RectPathSource};
use impeller_geometry::point::Point;
use impeller_geometry::rect::{IRect, Rect};
use impeller_geometry::round_rect::{DiffRoundRectPathSource, RoundRect, RoundRectPathSource};
use impeller_geometry::scalar::{Degrees, Radians, Scalar};
use impeller_geometry::size::Size;
use impeller_geometry::stroke_parameters::{Cap, Join, StrokeParameters};
use impeller_geometry::vector::Vector3;
use impeller_tessellator::core::{HostBuffer, VertexBuffer};
use impeller_tessellator::path_tessellator::{PathTessellator, SegmentReceiver, VertexWriter};
use impeller_tessellator::tessellator::{Tessellator, VertexGenerator};
use impeller_tessellator::testing::{DlPath, DlPathBuilder};

// ---------------------------------------------------------------- rng ------

struct Rng {
    s: u64,
}

impl Rng {
    fn next(&mut self) -> u64 {
        self.s = self.s.wrapping_add(0x9e3779b97f4a7c15);
        let mut z = self.s;
        z = (z ^ (z >> 30)).wrapping_mul(0xbf58476d1ce4e5b9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94d049bb133111eb);
        z ^ (z >> 31)
    }
    fn below(&mut self, n: u64) -> u64 {
        self.next() % n
    }
    fn chance(&mut self, one_in: u64) -> bool {
        self.below(one_in) == 0
    }
    fn unit(&mut self) -> f64 {
        (self.next() >> 11) as f64 / 9007199254740992.0
    }
}

// ---------------------------------------------------------------- out ------

struct Out {
    s: String,
}

impl Out {
    fn raw(&mut self, s: &str) {
        self.s.push_str(s);
    }
    fn f(&mut self, f: f32) {
        let _ = write!(self.s, " {:08x}", f.to_bits());
    }
    fn p(&mut self, p: Point) {
        self.f(p.x);
        self.f(p.y);
    }
    fn u(&mut self, v: u64) {
        let _ = write!(self.s, " {v}");
    }
    fn b(&mut self, v: bool) {
        self.s.push_str(if v { " t" } else { " f" });
    }
    fn bytes(&mut self, data: &[u8]) {
        const HEX: &[u8; 16] = b"0123456789abcdef";
        self.s.push(' ');
        for byte in data {
            self.s.push(HEX[(byte >> 4) as usize] as char);
            self.s.push(HEX[(byte & 15) as usize] as char);
        }
    }
    fn end(&mut self) {
        self.s.push('\n');
    }
    fn tag(&mut self, tag: &str) {
        self.s.push_str(tag);
    }
    fn rect(&mut self, rect: &Rect) {
        self.f(rect.get_left());
        self.f(rect.get_top());
        self.f(rect.get_right());
        self.f(rect.get_bottom());
    }
    fn opt_rect(&mut self, rect: &Option<Rect>) {
        match rect {
            None => self.raw(" none"),
            Some(rect) => self.rect(rect),
        }
    }
}

// ------------------------------------------------------------- inputs ------

fn coord(r: &mut Rng) -> f32 {
    match r.below(8) {
        0 => (r.below(101) as i32 - 50) as f32,
        1 => 0.0,
        2 => -0.0,
        _ => (r.unit() * 2000.0 - 1000.0) as f32,
    }
}

fn next_point(r: &mut Rng, cur: Point) -> Point {
    match r.below(6) {
        0 => cur,
        1 => {
            let dx = ((r.unit() - 0.5) * 0.01) as f32;
            let dy = ((r.unit() - 0.5) * 0.01) as f32;
            Point::new(cur.x + dx, cur.y + dy)
        }
        _ => {
            let x = coord(r);
            let y = coord(r);
            Point::new(x, y)
        }
    }
}

fn weight(r: &mut Rng) -> f32 {
    match r.below(6) {
        0 => 1.0,
        1 => 0.5,
        2 => 2.0,
        3 => 0.70710678,
        4 => 0.0,
        _ => (r.unit() * 10.0) as f32,
    }
}

fn random_path(r: &mut Rng) -> DlPath {
    let mut builder = DlPathBuilder::new();
    let mut cur = Point::default();
    let mut start = Point::default();
    let odd = r.chance(2);
    let convex = r.chance(2);
    if !r.chance(8) {
        let p = next_point(r, cur);
        builder.move_to(p);
        cur = p;
        start = p;
    }
    let n = r.below(14) + 1;
    for _ in 0..n {
        match r.below(16) {
            0..=4 => {
                let p = next_point(r, cur);
                builder.line_to(p);
                cur = p;
            }
            5 | 6 => {
                let cp = next_point(r, cur);
                let p = next_point(r, cur);
                builder.quadratic_curve_to(cp, p);
                cur = p;
            }
            7 | 8 => {
                let cp = next_point(r, cur);
                let p = next_point(r, cur);
                let w = weight(r);
                builder.conic_curve_to(cp, p, w);
                cur = p;
            }
            9 | 10 => {
                let cp1 = next_point(r, cur);
                let cp2 = next_point(r, cur);
                let p = next_point(r, cur);
                builder.cubic_curve_to(cp1, cp2, p);
                cur = p;
            }
            11 | 12 => {
                builder.close();
                cur = start;
            }
            13 => {
                let p = next_point(r, cur);
                builder.move_to(p);
                cur = p;
                start = p;
            }
            14 => {
                builder.line_to(cur);
            }
            _ => {
                builder.quadratic_curve_to(cur, cur);
            }
        }
    }
    builder.set_fill_type(if odd { FillType::kOdd } else { FillType::kNonZero });
    let mut path = builder.take_path();
    path.convex = convex;
    path
}

fn random_rect(r: &mut Rng) -> Rect {
    let l = coord(r);
    let t = coord(r);
    let rr = coord(r);
    let b = coord(r);
    Rect::make_ltrb(l, t, rr, b)
}

fn random_round_rect(r: &mut Rng) -> RoundRect {
    let rect = random_rect(r);
    let rx = (r.unit() * 100.0) as f32;
    let ry = (r.unit() * 100.0) as f32;
    RoundRect::make_rect_xy(&rect, rx, ry)
}

#[derive(Clone, Copy, PartialEq)]
enum SourceKind {
    Path = 0,
    Rect = 1,
    Ellipse = 2,
    RoundRect = 3,
    DiffRoundRect = 4,
    Dashed = 5,
}

struct Source {
    kind: SourceKind,
    path: DlPath,
    other: Option<Box<dyn PathSource>>,
    outer: RoundRect,
    inner: RoundRect,
    p0: Point,
    p1: Point,
    on: f32,
    off: f32,
}

impl Source {
    fn get(&self) -> &dyn PathSource {
        if self.kind == SourceKind::Path { &self.path } else { self.other.as_deref().unwrap() }
    }
}

fn random_source(r: &mut Rng) -> Source {
    let mut s = Source {
        kind: SourceKind::Path,
        path: DlPath::default(),
        other: None,
        outer: RoundRect::default(),
        inner: RoundRect::default(),
        p0: Point::default(),
        p1: Point::default(),
        on: 0.0,
        off: 0.0,
    };
    match r.below(10) {
        0 => {
            s.kind = SourceKind::Rect;
            s.other = Some(Box::new(RectPathSource::new(&random_rect(r))));
        }
        1 => {
            s.kind = SourceKind::Ellipse;
            s.other = Some(Box::new(EllipsePathSource::new(&random_rect(r))));
        }
        2 => {
            s.kind = SourceKind::RoundRect;
            s.other = Some(Box::new(RoundRectPathSource::new(&random_round_rect(r))));
        }
        3 => {
            s.kind = SourceKind::DiffRoundRect;
            s.outer = random_round_rect(r);
            s.inner = random_round_rect(r);
            s.other = Some(Box::new(DiffRoundRectPathSource::new(&s.outer, &s.inner)));
        }
        4 => {
            s.kind = SourceKind::Dashed;
            let x0 = coord(r);
            let y0 = coord(r);
            let x1 = coord(r);
            let y1 = coord(r);
            s.p0 = Point::new(x0, y0);
            s.p1 = Point::new(x1, y1);
            s.on = (r.unit() * 50.0 + 1.0) as f32;
            s.off = (r.unit() * 50.0 + 1.0) as f32;
            s.other = Some(Box::new(DashedLinePathSource::new(s.p0, s.p1, s.on, s.off)));
        }
        _ => {
            s.kind = SourceKind::Path;
            s.path = random_path(r);
        }
    }
    s
}

fn random_matrix(r: &mut Rng) -> Matrix {
    match r.below(4) {
        0 => Matrix::default(),
        1 => {
            let s = (r.unit() * 10.0 + 0.01) as f32;
            Matrix::make_scale(Vector3::new(s, s, 1.0))
        }
        2 => {
            let sx = (r.unit() * 5.0 + 0.01) as f32;
            let sy = (r.unit() * 5.0 + 0.01) as f32;
            let angle = (r.unit() * 6.28) as f32;
            let tx = coord(r);
            let ty = coord(r);
            Matrix::make_translation(Vector3::new(tx, ty, 0.0))
                * Matrix::make_rotation_z(Radians { radians: angle })
                * Matrix::make_scale(Vector3::new(sx, sy, 1.0))
        }
        _ => {
            let s = (r.unit() * 0.1 + 0.001) as f32;
            Matrix::make_scale(Vector3::new(s, s, 1.0))
        }
    }
}

fn tolerance(r: &mut Rng) -> f32 {
    match r.below(5) {
        0 => 1.0,
        1 => (r.unit() * 4.0) as f32,
        2 => (r.unit() * 50.0) as f32,
        3 => 0.1,
        _ => (r.unit() * 0.01) as f32,
    }
}

fn stroke_scale(r: &mut Rng) -> f32 {
    match r.below(4) {
        0 => 1.0,
        1 => (r.unit() * 3.0) as f32,
        2 => 0.5,
        _ => (r.unit() * 0.1) as f32,
    }
}

fn random_stroke(r: &mut Rng) -> StrokeParameters {
    let mut stroke = StrokeParameters::default();
    stroke.width = match r.below(6) {
        0 => 0.0,
        1 => 0.5,
        2 => 1.0,
        3 => (r.unit() * 10.0) as f32,
        4 => (r.unit() * 100.0) as f32,
        _ => -1.0,
    };
    stroke.cap = [Cap::kButt, Cap::kRound, Cap::kSquare][r.below(3) as usize];
    stroke.join = [Join::kMiter, Join::kRound, Join::kBevel][r.below(3) as usize];
    stroke.miter_limit = match r.below(4) {
        0 => 4.0,
        1 => 0.5,
        2 => 1.0,
        _ => (r.unit() * 20.0) as f32,
    };
    stroke
}

fn random_degrees(r: &mut Rng) -> Degrees {
    Degrees { degrees: (r.unit() * 1440.0 - 720.0) as f32 }
}

// ----------------------------------------------------------- printers ------

struct PrintingSegments<'o> {
    o: &'o mut Out,
}

impl SegmentReceiver for PrintingSegments<'_> {
    fn begin_contour(&mut self, origin: Point, will_be_closed: bool) {
        self.o.tag("B");
        self.o.p(origin);
        self.o.b(will_be_closed);
        self.o.end();
    }
    fn record_line(&mut self, p1: Point, p2: Point) {
        self.o.tag("L");
        self.o.p(p1);
        self.o.p(p2);
        self.o.end();
    }
    fn record_quad(&mut self, p1: Point, cp: Point, p2: Point) {
        self.o.tag("Q");
        self.o.p(p1);
        self.o.p(cp);
        self.o.p(p2);
        self.o.end();
    }
    fn record_conic(&mut self, p1: Point, cp: Point, p2: Point, weight: Scalar) {
        self.o.tag("K");
        self.o.p(p1);
        self.o.p(cp);
        self.o.p(p2);
        self.o.f(weight);
        self.o.end();
    }
    fn record_cubic(&mut self, p1: Point, cp1: Point, cp2: Point, p2: Point) {
        self.o.tag("C");
        self.o.p(p1);
        self.o.p(cp1);
        self.o.p(cp2);
        self.o.p(p2);
        self.o.end();
    }
    fn end_contour(&mut self, origin: Point, with_close: bool) {
        self.o.tag("E");
        self.o.p(origin);
        self.o.b(with_close);
        self.o.end();
    }
}

struct PrintingWriter<'o> {
    o: &'o mut Out,
}

impl VertexWriter for PrintingWriter<'_> {
    fn write(&mut self, point: Point) {
        self.o.tag("W");
        self.o.p(point);
        self.o.end();
    }
    fn end_contour(&mut self) {
        self.o.tag("X");
        self.o.end();
    }
}

fn print_vertex_buffer(o: &mut Out, vb: &VertexBuffer, data: &HostBuffer, indexes: &HostBuffer) {
    o.tag("V");
    o.u(vb.vertex_count as u64);
    o.u(vb.index_type as u64);
    if vb.vertex_buffer.is_valid() {
        o.bytes(data.view_bytes(&vb.vertex_buffer));
    } else {
        o.raw(" -");
    }
    if vb.index_buffer.is_valid() {
        o.bytes(indexes.view_bytes(&vb.index_buffer));
    } else {
        o.raw(" -");
    }
    o.end();
}

fn print_generator(o: &mut Out, name: &str, generator: &dyn VertexGenerator) {
    o.tag(name);
    o.u(generator.get_triangle_type() as u64);
    o.u(generator.get_vertex_count() as u64);
    let mut vertices = Vec::new();
    generator.generate_vertices(&mut |p: &Point| vertices.push(*p));
    o.u(vertices.len() as u64);
    for p in &vertices {
        o.p(*p);
    }
    o.end();
}

fn print_result(o: &mut Out, result: &GeometryResult, context: &ContentContext) {
    o.tag("R");
    o.u(result.type_ as u64);
    o.u(result.mode as u64);
    for i in 0..16 {
        o.f(result.transform.m[i]);
    }
    o.end();
    print_vertex_buffer(o, &result.vertex_buffer, &context.transients_data_buffer, &context.transients_indexes_buffer);
}

/// `FillPathFromSourceGeometry` holds a `const PathSource&`.
struct Borrowed<'a>(&'a dyn PathSource);

impl PathSource for Borrowed<'_> {
    fn get_fill_type(&self) -> FillType {
        self.0.get_fill_type()
    }
    fn get_bounds(&self) -> Rect {
        self.0.get_bounds()
    }
    fn is_convex(&self) -> bool {
        self.0.is_convex()
    }
    fn dispatch(&self, receiver: &mut dyn PathReceiver) {
        self.0.dispatch(receiver)
    }
}

// ------------------------------------------------------------- suites ------

fn suite_fill(o: &mut Out, r: &mut Rng, cases: i32) {
    let mut tessellator16 = Tessellator::new(false);
    let mut tessellator32 = Tessellator::new(true);
    for c in 0..cases {
        let source = random_source(r);
        let tolerance = tolerance(r);
        let path = source.get();
        o.tag("case");
        o.u(c as u64);
        o.u(source.kind as u64);
        o.f(tolerance);
        o.rect(&path.get_bounds());
        o.end();

        PathTessellator::path_to_filled_segments(path, &mut PrintingSegments { o });
        o.tag("stroked");
        o.end();
        PathTessellator::path_to_stroked_segments(path, &mut PrintingSegments { o });

        let (points, contours) = PathTessellator::count_fill_storage(path, tolerance);
        o.tag("N");
        o.u(points as u64);
        o.u(contours as u64);
        o.end();

        PathTessellator::path_to_filled_vertices(path, &mut PrintingWriter { o }, tolerance);
        let matrix = random_matrix(r);
        o.tag("transformed");
        o.end();
        PathTessellator::path_to_transformed_filled_vertices(path, &mut PrintingWriter { o }, &matrix);

        let mut point_buffer = Vec::new();
        let mut index_buffer: Vec<u16> = Vec::new();
        Tessellator::tessellate_convex_internal(path, &mut point_buffer, &mut index_buffer, tolerance);
        o.tag("I");
        o.u(point_buffer.len() as u64);
        for p in &point_buffer {
            o.p(*p);
        }
        o.u(index_buffer.len() as u64);
        for index in &index_buffer {
            o.u(*index as u64);
        }
        o.end();

        for tessellator in [&mut tessellator16, &mut tessellator32] {
            for (restart, fan) in [(false, false), (true, false), (true, true)] {
                let mut data = HostBuffer::new();
                let mut indexes = HostBuffer::new();
                let vb = tessellator.tessellate_convex(path, &mut data, &mut indexes, tolerance, restart, fan);
                print_vertex_buffer(o, &vb, &data, &indexes);
            }
        }
    }
}

fn suite_circles(o: &mut Out, r: &mut Rng, cases: i32) {
    let tessellator = Tessellator::default();
    for c in 0..cases {
        let matrix = random_matrix(r);
        let cx = coord(r);
        let cy = coord(r);
        let center = Point::new(cx, cy);
        let radius: f32 = match r.below(5) {
            0 => 0.0,
            1 => (r.unit() * 2.0) as f32,
            2 => (r.unit() * 50.0) as f32,
            3 => (r.unit() * 2000.0) as f32,
            _ => (r.unit() * 0.5) as f32,
        };
        let half_width: f32 = match r.below(4) {
            0 => -1.0,
            1 => 0.0,
            2 => (r.unit() * 20.0) as f32,
            _ => radius * 0.5,
        };
        o.tag("case");
        o.u(c as u64);
        o.f(radius);
        o.f(half_width);
        o.end();
        print_generator(o, "filled", &tessellator.filled_circle(&matrix, &center, radius));
        print_generator(o, "stroked", &tessellator.stroked_circle(&matrix, &center, radius, half_width));
        let px = coord(r);
        let py = coord(r);
        print_generator(o, "capline", &tessellator.round_cap_line(&matrix, &center, &Point::new(px, py), radius));
        print_generator(o, "capdot", &tessellator.round_cap_line(&matrix, &center, &center, radius));
        let rect = random_rect(r);
        print_generator(o, "ellipse", &tessellator.filled_ellipse(&matrix, &rect));
        let rx = (r.unit() * 100.0) as f32;
        let ry = (r.unit() * 100.0) as f32;
        print_generator(o, "rrect", &tessellator.filled_round_rect(&matrix, &rect, &Size::new(rx, ry)));

        let arc_bounds = random_rect(r);
        let start = random_degrees(r);
        let sweep = random_degrees(r);
        let use_center = r.chance(2);
        let arc = Arc::new(&arc_bounds, start, sweep, use_center);
        print_generator(o, "arcstrip", &tessellator.filled_arc(&matrix, &arc, false));
        print_generator(o, "arcfan", &tessellator.filled_arc(&matrix, &arc, true));

        let x = coord(r);
        let y = coord(r);
        let d = (r.unit() * 500.0 + 0.5) as f32;
        let start2 = random_degrees(r);
        let sweep2 = random_degrees(r);
        let cap = [Cap::kButt, Cap::kRound, Cap::kSquare][r.below(3) as usize];
        let arc_half_width = (r.unit() * 300.0 + 0.01) as f32;
        let circle_arc = Arc::new(&Rect::make_xywh(x, y, d, d), start2, sweep2, false);
        print_generator(o, "arcstroke", &tessellator.stroked_arc(&matrix, &circle_arc, cap, arc_half_width));
    }
}

fn suite_stroke(o: &mut Out, r: &mut Rng, cases: i32) {
    let mut context = ContentContext::new(true);
    for c in 0..cases {
        context.transients_data_buffer.reset();
        context.transients_indexes_buffer.reset();
        let source = random_source(r);
        let stroke = random_stroke(r);
        let scale = stroke_scale(r);
        o.tag("case");
        o.u(c as u64);
        o.u(source.kind as u64);
        o.f(stroke.width);
        o.u(stroke.cap as u64);
        o.u(stroke.join as u64);
        o.f(stroke.miter_limit);
        o.f(scale);
        o.end();

        let points =
            StrokePathGeometry::<DlPath>::generate_solid_stroke_vertices(&context.tessellator, source.get(), &stroke, scale);
        o.tag("S");
        o.u(points.len() as u64);
        for p in &points {
            o.p(*p);
        }
        o.end();

        let transform = random_matrix(r);
        let entity = Entity {
            transform,
            shader_transform: Matrix::make_translation(Vector3::new(1.0, 2.0, 0.0)) * transform,
            orthographic_transform: Matrix::default(),
        };

        let geometry: Option<Box<dyn Geometry>> = match source.kind {
            SourceKind::Path => Some(Box::new(StrokePathGeometry::new_path(source.path.clone(), &stroke))),
            SourceKind::DiffRoundRect => {
                Some(Box::new(StrokeDiffRoundRectGeometry::new_diff_round_rect(&source.outer, &source.inner, &stroke)))
            }
            SourceKind::Dashed => Some(Box::new(StrokeDashedLineGeometry::new_dashed_line(
                source.p0, source.p1, source.on, source.off, &stroke,
            ))),
            _ => None,
        };
        if let Some(geometry) = geometry {
            let result = geometry.get_position_buffer(&mut context, &entity);
            print_result(o, &result, &context);
            o.tag("cov");
            o.opt_rect(&geometry.get_coverage(&entity.transform));
            o.f(geometry.compute_alpha_coverage(&entity.transform));
            o.u(geometry.get_result_mode() as u64);
            o.end();
        }

        let arc_bounds = random_rect(r);
        let start = random_degrees(r);
        let sweep = random_degrees(r);
        let include_center = r.chance(2);
        let arc = ArcStrokeGeometry::new_arc(&Arc::new(&arc_bounds, start, sweep, include_center), &stroke);
        let result = arc.get_position_buffer(&mut context, &entity);
        print_result(o, &result, &context);
        o.tag("arccov");
        o.opt_rect(&arc.get_coverage(&entity.transform));
        o.f(arc.compute_alpha_coverage(&entity.transform));
        o.end();
    }
}

fn suite_fill_geometry(o: &mut Out, r: &mut Rng, cases: i32) {
    let mut context16 = ContentContext::new(false);
    let mut context32 = ContentContext::new(true);
    let orthographic = Matrix::make_scale(Vector3::new(0.5, -0.5, 1.0));
    for c in 0..cases {
        let use32 = r.chance(2);
        let context = if use32 { &mut context32 } else { &mut context16 };
        context.transients_data_buffer.reset();
        context.transients_indexes_buffer.reset();
        context.supports_primitive_restart = r.chance(2);
        context.supports_triangle_fan = r.chance(2);
        let source = random_source(r);
        let mut inner = None;
        if r.chance(2) {
            inner = Some(random_rect(r));
        }
        o.tag("case");
        o.u(c as u64);
        o.u(source.kind as u64);
        o.b(use32);
        o.b(context.supports_primitive_restart);
        o.b(context.supports_triangle_fan);
        o.opt_rect(&inner);
        o.end();

        let geometry: Box<dyn Geometry + '_> = match source.kind {
            SourceKind::Path => Box::new(FillPathGeometry::new(source.path.clone(), inner)),
            SourceKind::DiffRoundRect => {
                Box::new(FillDiffRoundRectGeometry::new_diff_round_rect(&source.outer, &source.inner))
            }
            _ => Box::new(FillPathSourceGeometry::from_source(Borrowed(source.other.as_deref().unwrap()))),
        };

        let transform = random_matrix(r);
        let entity = Entity {
            transform,
            shader_transform: Matrix::make_translation(Vector3::new(3.0, 4.0, 0.0)) * transform,
            orthographic_transform: orthographic,
        };
        let result = geometry.get_position_buffer(context, &entity);
        print_result(o, &result, context);

        let l = r.below(201) as i64 - 100;
        let t = r.below(201) as i64 - 100;
        let rr = r.below(201) as i64 - 100;
        let b = r.below(201) as i64 - 100;
        o.tag("cov");
        o.opt_rect(&geometry.get_coverage(&entity.transform));
        o.u(geometry.get_result_mode() as u64);
        o.b(geometry.covers_area(&entity.transform, &IRect::make_ltrb(l, t, rr, b)));
        o.end();
    }
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if args.len() != 4 {
        eprintln!("usage: tessellation_dump <suite> <seed> <cases>");
        std::process::exit(2);
    }
    let suite = args[1].as_str();
    let mut r = Rng { s: args[2].parse().unwrap() };
    let cases: i32 = args[3].parse().unwrap();
    let mut o = Out { s: String::new() };
    match suite {
        "fill" => suite_fill(&mut o, &mut r, cases),
        "circles" => suite_circles(&mut o, &mut r, cases),
        "stroke" => suite_stroke(&mut o, &mut r, cases),
        "fillgeom" => suite_fill_geometry(&mut o, &mut r, cases),
        _ => {
            eprintln!("unknown suite {suite}");
            std::process::exit(2);
        }
    }
    std::io::stdout().write_all(o.s.as_bytes()).unwrap();
}
