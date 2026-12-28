// flutter/display_list/geometry/dl_path_builder.h, dl_path_builder.cc: a
// path builder over the skia_path port of SkPathBuilder.

use impeller_geometry::path_source::PathReceiver;
use impeller_geometry::point::Point;
use impeller_geometry::round_superellipse_param::RoundSuperellipseParam;
use impeller_geometry::scalar::Scalar;
use skia_path::{SkPathBuilder, SkPathDirection, SkPoint};

use crate::geometry::dl_geometry_types::*;
use crate::geometry::dl_path::{DlPath, DlPathFillType, to_sk_fill_type, to_sk_point, to_sk_rect, to_sk_rrect};

#[derive(Clone, Debug, Default)]
pub struct DlPathBuilder {
    path: SkPathBuilder,
}

struct BuilderReceiver<'a> {
    builder: &'a mut DlPathBuilder,
}

impl PathReceiver for BuilderReceiver<'_> {
    fn move_to(&mut self, p2: &Point, _will_be_closed: bool) {
        self.builder.move_to(*p2);
    }
    fn line_to(&mut self, p2: &Point) {
        self.builder.line_to(*p2);
    }
    fn quad_to(&mut self, cp: &Point, p2: &Point) {
        self.builder.quadratic_curve_to(*cp, *p2);
    }
    fn conic_to(&mut self, cp: &Point, p2: &Point, weight: Scalar) -> bool {
        self.builder.conic_curve_to(*cp, *p2, weight);
        true
    }
    fn cubic_to(&mut self, cp1: &Point, cp2: &Point, p2: &Point) {
        self.builder.cubic_curve_to(*cp1, *cp2, *p2);
    }
    fn close(&mut self) {
        self.builder.close();
    }
}

fn sk(p: DlPoint) -> SkPoint {
    SkPoint::make(p.x, p.y)
}

impl DlPathBuilder {
    pub const K_ARC_APPROXIMATION_MAGIC: DlScalar = 0.551915024494;

    pub fn new() -> DlPathBuilder {
        DlPathBuilder::default()
    }

    pub fn set_fill_type(&mut self, fill_type: DlPathFillType) -> &mut Self {
        self.path.set_fill_type(to_sk_fill_type(fill_type));
        self
    }

    pub fn move_to(&mut self, p2: DlPoint) -> &mut Self {
        self.path.move_to(sk(p2));
        self
    }

    pub fn line_to(&mut self, p2: DlPoint) -> &mut Self {
        self.path.line_to(sk(p2));
        self
    }

    pub fn quadratic_curve_to(&mut self, cp: DlPoint, p2: DlPoint) -> &mut Self {
        self.path.quad_to(sk(cp), sk(p2));
        self
    }

    pub fn conic_curve_to(&mut self, cp: DlPoint, p2: DlPoint, weight: DlScalar) -> &mut Self {
        // Skia's SkPath object used to do these checks, but SkPathBuilder does not.
        if !(weight > 0.0) {
            return self.line_to(p2);
        } else if !weight.is_finite() {
            self.line_to(cp);
            return self.line_to(p2);
        }
        self.path.conic_to(sk(cp), sk(p2), weight);
        self
    }

    pub fn cubic_curve_to(&mut self, cp1: DlPoint, cp2: DlPoint, p2: DlPoint) -> &mut Self {
        self.path.cubic_to(sk(cp1), sk(cp2), sk(p2));
        self
    }

    pub fn close(&mut self) -> &mut Self {
        self.path.close();
        self
    }

    pub fn add_rect(&mut self, rect: &DlRect) -> &mut Self {
        self.path.add_rect(&to_sk_rect(rect), SkPathDirection::CW, 0);
        self
    }

    pub fn add_oval(&mut self, bounds: &DlRect) -> &mut Self {
        self.path.add_oval(&to_sk_rect(bounds), SkPathDirection::CW, 1);
        self
    }

    pub fn add_circle(&mut self, center: DlPoint, radius: DlScalar) -> &mut Self {
        self.path.add_circle(sk(center), radius, SkPathDirection::CW);
        self
    }

    pub fn add_round_rect(&mut self, round_rect: &DlRoundRect) -> &mut Self {
        self.path.add_rrect_default(&to_sk_rrect(round_rect));
        self
    }

    pub fn add_round_superellipse(&mut self, rse: &DlRoundSuperellipse) -> &mut Self {
        let param = RoundSuperellipseParam::make_bounds_radii(rse.get_bounds(), rse.get_radii());
        {
            let mut receiver = BuilderReceiver { builder: self };
            param.dispatch(&mut receiver);
        }
        self
    }

    pub fn add_arc(&mut self, bounds: &DlRect, start: DlDegrees, sweep: DlDegrees, use_center: bool) -> &mut Self {
        if use_center {
            self.path.move_to(to_sk_point(&bounds.get_center()));
        }
        self.path.arc_to(&to_sk_rect(bounds), start.degrees, sweep.degrees, !use_center);
        if use_center {
            self.path.close();
        }
        self
    }

    pub fn add_path(&mut self, path: &DlPath) -> &mut Self {
        self.path.add_path(&path.get_sk_path());
        self
    }

    pub fn copy_path(&mut self) -> DlPath {
        DlPath::from_sk_path(self.path.snapshot())
    }

    pub fn take_path(&mut self) -> DlPath {
        DlPath::from_sk_path(self.path.detach())
    }
}
