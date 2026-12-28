// skia include/core/SkPathTypes.h, src/core/SkPathEnums.h,
// include/private/SkPathRef.h (SkPathIsAType, SkPathIsAData).

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
#[repr(u8)]
pub enum SkPathFillType {
    #[default]
    Winding,
    EvenOdd,
    InverseWinding,
    InverseEvenOdd,
}

impl SkPathFillType {
    pub fn from_u8(v: u8) -> SkPathFillType {
        match v & 3 {
            0 => SkPathFillType::Winding,
            1 => SkPathFillType::EvenOdd,
            2 => SkPathFillType::InverseWinding,
            _ => SkPathFillType::InverseEvenOdd,
        }
    }
    #[inline]
    pub fn is_even_odd(self) -> bool {
        (self as u8 & 1) != 0
    }
    #[inline]
    pub fn is_inverse(self) -> bool {
        (self as u8 & 2) != 0
    }
    #[inline]
    pub fn toggle_inverse(self) -> SkPathFillType {
        SkPathFillType::from_u8(self as u8 ^ 2)
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
#[repr(u8)]
pub enum SkPathDirection {
    #[default]
    CW,
    CCW,
}

pub const K_LINE_SEGMENT_MASK: u8 = 1 << 0;
pub const K_QUAD_SEGMENT_MASK: u8 = 1 << 1;
pub const K_CONIC_SEGMENT_MASK: u8 = 1 << 2;
pub const K_CUBIC_SEGMENT_MASK: u8 = 1 << 3;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum SkPathVerb {
    Move,
    Line,
    Quad,
    Conic,
    Cubic,
    Close,
}

impl SkPathVerb {
    pub fn from_u8(v: u8) -> Option<SkPathVerb> {
        Some(match v {
            0 => SkPathVerb::Move,
            1 => SkPathVerb::Line,
            2 => SkPathVerb::Quad,
            3 => SkPathVerb::Conic,
            4 => SkPathVerb::Cubic,
            5 => SkPathVerb::Close,
            _ => return None,
        })
    }

    /// `SkPathPriv::PtsInVerb`.
    #[inline]
    pub fn pts_in_verb(self) -> usize {
        match self {
            SkPathVerb::Move | SkPathVerb::Line => 1,
            SkPathVerb::Quad | SkPathVerb::Conic => 2,
            SkPathVerb::Cubic => 3,
            SkPathVerb::Close => 0,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum SkPathConvexity {
    ConvexCW,
    ConvexCCW,
    ConvexDegenerate,
    Concave,
    Unknown,
}

impl SkPathConvexity {
    pub fn from_u8(v: u8) -> SkPathConvexity {
        match v {
            0 => SkPathConvexity::ConvexCW,
            1 => SkPathConvexity::ConvexCCW,
            2 => SkPathConvexity::ConvexDegenerate,
            3 => SkPathConvexity::Concave,
            _ => SkPathConvexity::Unknown,
        }
    }
    #[inline]
    pub fn is_convex(self) -> bool {
        matches!(self, SkPathConvexity::ConvexCW | SkPathConvexity::ConvexCCW | SkPathConvexity::ConvexDegenerate)
    }
    pub fn opposite_convex_direction(self) -> SkPathConvexity {
        match self {
            SkPathConvexity::ConvexCW => SkPathConvexity::ConvexCCW,
            SkPathConvexity::ConvexCCW => SkPathConvexity::ConvexCW,
            other => other,
        }
    }
    pub fn from_direction(dir: SkPathDirection) -> SkPathConvexity {
        match dir {
            SkPathDirection::CW => SkPathConvexity::ConvexCW,
            SkPathDirection::CCW => SkPathConvexity::ConvexCCW,
        }
    }
    pub fn from_first_direction(dir: SkPathFirstDirection) -> SkPathConvexity {
        match dir {
            SkPathFirstDirection::CW => SkPathConvexity::ConvexCW,
            SkPathFirstDirection::CCW => SkPathConvexity::ConvexCCW,
            SkPathFirstDirection::Unknown => SkPathConvexity::ConvexDegenerate,
        }
    }
    pub fn to_direction(self) -> Option<SkPathDirection> {
        match self {
            SkPathConvexity::ConvexCW => Some(SkPathDirection::CW),
            SkPathConvexity::ConvexCCW => Some(SkPathDirection::CCW),
            _ => None,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SkPathFirstDirection {
    CW,
    CCW,
    Unknown,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum SkPathIsAType {
    #[default]
    General,
    Oval,
    RRect,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct SkPathIsAData {
    pub start_index: u8,
    pub direction: SkPathDirection,
}
