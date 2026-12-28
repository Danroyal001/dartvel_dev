// Not an upstream file: a stand-in for flutter::DlPath and DlPathBuilder
// (flutter/display_list/geometry/dl_path.h, dl_path_builder.h) for the
// ported tests and the oracle drivers.
//
// Upstream's DlPath wraps Skia's SkPath, which is third-party code this port
// does not take on, and the Rust DlPath belongs to the display_list port
// (another crate, in progress). Until it lands, the tests build their paths
// with this recorder, which keeps the SkPath behaviour the tessellator can
// see through `PathSource::dispatch`:
//
// - a segment with no open contour (at the start, or after a close) first
//   inserts a move to the last contour's start (or to the origin), as
//   SkPathBuilder's injected move does;
// - a move straight after a move replaces it;
// - a close is recorded once (a second close in a row is dropped) and only
//   after some verb;
// - `ConicCurveTo` applies DlPathBuilder's own weight checks (a weight that
//   is not > 0 becomes a line, a non-finite one two lines) and otherwise
//   records a conic, weight 1 included, as SkPathBuilder does;
// - dispatch walks the verbs as `SkPath::Iter(path, false)` does: each move
//   says whether its contour is closed (a close before the next move), and a
//   move that is the very last verb (a trailing move) is not reported.
//
// Bounds are those of every recorded point (SkPath::getBounds), and the
// convexity is whatever the test sets (SkPath computes it; no ported test
// reads it).

use impeller_geometry::path_source::{FillType, PathReceiver, PathSource};
use impeller_geometry::point::Point;
use impeller_geometry::rect::Rect;
use impeller_geometry::scalar::Scalar;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Verb {
    Move(Point),
    Line(Point),
    Quad(Point, Point),
    Conic(Point, Point, Scalar),
    Cubic(Point, Point, Point),
    Close,
}

/// The recorded path (`flutter::DlPath`).
#[derive(Clone, Debug, Default, PartialEq)]
pub struct DlPath {
    pub verbs: Vec<Verb>,
    pub fill_type: FillType,
    pub convex: bool,
}

impl DlPath {
    /// `DlPath::MakeRect`: `SkPath::Rect`, clockwise from the top left.
    pub fn make_rect(rect: &Rect) -> DlPath {
        let mut builder = DlPathBuilder::new();
        builder.add_rect(rect);
        let mut path = builder.take_path();
        path.convex = true;
        path
    }

    fn points(&self) -> impl Iterator<Item = Point> + '_ {
        self.verbs.iter().flat_map(|verb| {
            let points: Vec<Point> = match *verb {
                Verb::Move(p) | Verb::Line(p) => vec![p],
                Verb::Quad(cp, p) | Verb::Conic(cp, p, _) => vec![cp, p],
                Verb::Cubic(cp1, cp2, p) => vec![cp1, cp2, p],
                Verb::Close => vec![],
            };
            points
        })
    }
}

impl PathSource for DlPath {
    fn get_fill_type(&self) -> FillType {
        self.fill_type
    }

    fn get_bounds(&self) -> Rect {
        let mut points = self.points();
        let Some(first) = points.next() else {
            return Rect::default();
        };
        let (mut left, mut top, mut right, mut bottom) = (first.x, first.y, first.x, first.y);
        for p in points {
            // std::min and std::max, which keep the first of two equal operands
            // (so the sign of a zero is the first one's).
            left = impeller_geometry::cxx::min(left, p.x);
            top = impeller_geometry::cxx::min(top, p.y);
            right = impeller_geometry::cxx::max(right, p.x);
            bottom = impeller_geometry::cxx::max(bottom, p.y);
        }
        Rect::make_ltrb(left, top, right, bottom)
    }

    fn is_convex(&self) -> bool {
        self.convex
    }

    fn dispatch(&self, receiver: &mut dyn PathReceiver) {
        let verbs = &self.verbs;
        for (index, verb) in verbs.iter().enumerate() {
            match *verb {
                Verb::Move(p) => {
                    if index + 1 == verbs.len() {
                        // A trailing move: SkPath::Iter stops here.
                        break;
                    }
                    let closed = verbs[index + 1..]
                        .iter()
                        .take_while(|v| !matches!(v, Verb::Move(_)))
                        .any(|v| matches!(v, Verb::Close));
                    receiver.move_to(&p, closed);
                }
                Verb::Line(p) => receiver.line_to(&p),
                Verb::Quad(cp, p) => receiver.quad_to(&cp, &p),
                Verb::Conic(cp, p, weight) => {
                    // Every receiver in the tessellator accepts conics.
                    let accepted = receiver.conic_to(&cp, &p, weight);
                    assert!(accepted, "test path double: receiver refused a conic");
                }
                Verb::Cubic(cp1, cp2, p) => receiver.cubic_to(&cp1, &cp2, &p),
                Verb::Close => receiver.close(),
            }
        }
    }
}

/// `flutter::DlPathBuilder` (see the file comment).
#[derive(Clone, Debug, Default)]
pub struct DlPathBuilder {
    path: DlPath,
    last_move: Option<Point>,
    needs_move: bool,
}

impl DlPathBuilder {
    pub fn new() -> DlPathBuilder {
        DlPathBuilder { path: DlPath::default(), last_move: None, needs_move: true }
    }

    pub fn set_fill_type(&mut self, fill_type: FillType) -> &mut Self {
        self.path.fill_type = fill_type;
        self
    }

    pub fn move_to(&mut self, p2: Point) -> &mut Self {
        if let Some(Verb::Move(last)) = self.path.verbs.last_mut() {
            *last = p2;
        } else {
            self.path.verbs.push(Verb::Move(p2));
        }
        self.last_move = Some(p2);
        self.needs_move = false;
        self
    }

    fn ensure_move(&mut self) {
        if self.needs_move {
            let p = self.last_move.unwrap_or_default();
            self.move_to(p);
        }
    }

    pub fn line_to(&mut self, p2: Point) -> &mut Self {
        self.ensure_move();
        self.path.verbs.push(Verb::Line(p2));
        self
    }

    pub fn quadratic_curve_to(&mut self, cp: Point, p2: Point) -> &mut Self {
        self.ensure_move();
        self.path.verbs.push(Verb::Quad(cp, p2));
        self
    }

    pub fn conic_curve_to(&mut self, cp: Point, p2: Point, weight: Scalar) -> &mut Self {
        if !(weight > 0.0) {
            return self.line_to(p2);
        } else if !weight.is_finite() {
            self.line_to(cp);
            return self.line_to(p2);
        }
        self.ensure_move();
        self.path.verbs.push(Verb::Conic(cp, p2, weight));
        self
    }

    pub fn cubic_curve_to(&mut self, cp1: Point, cp2: Point, p2: Point) -> &mut Self {
        self.ensure_move();
        self.path.verbs.push(Verb::Cubic(cp1, cp2, p2));
        self
    }

    pub fn close(&mut self) -> &mut Self {
        if let Some(last) = self.path.verbs.last() {
            if *last != Verb::Close {
                self.path.verbs.push(Verb::Close);
            }
        }
        self.needs_move = true;
        self
    }

    /// `SkPath::addRect` with its defaults: clockwise from the top left,
    /// one move, three lines and a close.
    pub fn add_rect(&mut self, rect: &Rect) -> &mut Self {
        let (l, t, r, b) = (rect.get_left(), rect.get_top(), rect.get_right(), rect.get_bottom());
        self.move_to(Point::new(l, t));
        self.line_to(Point::new(r, t));
        self.line_to(Point::new(r, b));
        self.line_to(Point::new(l, b));
        self.close()
    }

    pub fn copy_path(&self) -> DlPath {
        self.path.clone()
    }

    pub fn take_path(&mut self) -> DlPath {
        let path = std::mem::take(&mut self.path);
        *self = DlPathBuilder::new();
        path
    }
}
