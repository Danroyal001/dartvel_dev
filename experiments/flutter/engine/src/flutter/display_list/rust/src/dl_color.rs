// Port of flutter/display_list/dl_color.h and dl_color.cc.
use crate::geometry::dl_geometry_types::DlScalar;

#[repr(i32)]
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum DlColorSpace {
    SRGB = 0,
    ExtendedSRGB = 1,
    DisplayP3 = 2,
}

/// A color with float components and a color space (upstream `DlColor`).
#[derive(Clone, Copy, Debug)]
pub struct DlColor {
    alpha: DlScalar,
    red: DlScalar,
    green: DlScalar,
    blue: DlScalar,
    color_space: DlColorSpace,
}

impl Default for DlColor {
    fn default() -> Self {
        DlColor { alpha: 1.0, red: 0.0, green: 0.0, blue: 0.0, color_space: DlColorSpace::SRGB }
    }
}

/// `comp * (1.0f / 255)`.
const fn to_f(comp: u8) -> DlScalar {
    comp as f32 * (1.0f32 / 255.0)
}

/// `std::round(fComp * 255)` converted to `uint8_t`. Upstream's conversion
/// is only defined for values in range; out of range (an extended-sRGB
/// component) this follows what clang emits on x86-64, a truncating
/// conversion to a 32-bit integer whose low byte is kept.
fn to_c(f_comp: DlScalar) -> u8 {
    let rounded = (f_comp * 255.0).round();
    if rounded.is_nan() || rounded >= 2147483648.0 || rounded < -2147483648.0 {
        // cvttss2si's "integer indefinite" value, 0x80000000.
        0
    } else {
        rounded as i32 as u8
    }
}

macro_rules! named_colors {
    ($($name:ident = $argb:expr),* $(,)?) => {
        $(
            #[allow(non_snake_case)]
            pub const fn $name() -> DlColor {
                DlColor::from_argb($argb)
            }
        )*
    };
}

impl DlColor {
    pub const fn new() -> Self {
        DlColor { alpha: 1.0, red: 0.0, green: 0.0, blue: 0.0, color_space: DlColorSpace::SRGB }
    }

    /// `explicit DlColor(uint32_t argb)`.
    pub const fn from_argb(argb: u32) -> Self {
        DlColor {
            alpha: to_f(((argb >> 24) & 0xff) as u8),
            red: to_f(((argb >> 16) & 0xff) as u8),
            green: to_f(((argb >> 8) & 0xff) as u8),
            blue: to_f((argb & 0xff) as u8),
            color_space: DlColorSpace::SRGB,
        }
    }

    /// `DlColor(alpha, red, green, blue, colorspace)`; alpha is clamped to
    /// [0, 1] with std::clamp semantics (NaN passes through).
    pub fn with_space(alpha: DlScalar, red: DlScalar, green: DlScalar, blue: DlScalar, colorspace: DlColorSpace) -> Self {
        let alpha = if alpha < 0.0 {
            0.0
        } else if 1.0 < alpha {
            1.0
        } else {
            alpha
        };
        DlColor { alpha, red, green, blue, color_space: colorspace }
    }

    /// Construct a 32 bit color from floating point R, G, B, and A color
    /// channels.
    #[allow(non_snake_case)]
    pub fn RGBA(r: DlScalar, g: DlScalar, b: DlScalar, a: DlScalar) -> Self {
        Self::ARGB(a, r, g, b)
    }

    /// Construct a 32 bit color from floating point A, R, G, and B color
    /// channels.
    #[allow(non_snake_case)]
    pub fn ARGB(a: DlScalar, r: DlScalar, g: DlScalar, b: DlScalar) -> Self {
        Self::with_space(a, r, g, b, DlColorSpace::SRGB)
    }

    pub fn to_alpha(opacity: DlScalar) -> u8 {
        to_c(opacity)
    }
    pub const fn to_opacity(alpha: u8) -> DlScalar {
        to_f(alpha)
    }

    named_colors! {
        kTransparent = 0x00000000,
        kBlack = 0xFF000000,
        kWhite = 0xFFFFFFFF,
        kRed = 0xFFFF0000,
        kGreen = 0xFF00FF00,
        kBlue = 0xFF0000FF,
        kCyan = 0xFF00FFFF,
        kMagenta = 0xFFFF00FF,
        kYellow = 0xFFFFFF00,
        kDarkGrey = 0xFF3F3F3F,
        kMidGrey = 0xFF808080,
        kLightGrey = 0xFFC0C0C0,
        kAliceBlue = 0xFFF0F8FF,
        kFuchsia = 0xFFFF00FF,
        kMaroon = 0xFF800000,
        kSkyBlue = 0xFF87CEEB,
        kCornflowerBlue = 0xFF6495ED,
        kCrimson = 0xFFFF5733,
        kAqua = 0xFF00FFFF,
        kOrange = 0xFFFFA500,
        kPurple = 0xFF800080,
        kLimeGreen = 0xFF32CD32,
        kGreenYellow = 0xFFADFF2F,
        kDarkMagenta = 0xFF8B008B,
        kOrangeRed = 0xFFFF4500,
        kDarkGreen = 0xFF006400,
        kChartreuse = 0xFF7FFF00,
    }

    pub fn is_opaque(&self) -> bool {
        self.alpha >= 1.0
    }
    pub fn is_transparent(&self) -> bool {
        self.alpha <= 0.0
    }

    pub fn get_alpha(&self) -> i32 {
        to_c(self.alpha) as i32
    }
    pub fn get_red(&self) -> i32 {
        to_c(self.red) as i32
    }
    pub fn get_green(&self) -> i32 {
        to_c(self.green) as i32
    }
    pub fn get_blue(&self) -> i32 {
        to_c(self.blue) as i32
    }

    pub fn get_alpha_f(&self) -> DlScalar {
        self.alpha
    }
    pub fn get_red_f(&self) -> DlScalar {
        self.red
    }
    pub fn get_green_f(&self) -> DlScalar {
        self.green
    }
    pub fn get_blue_f(&self) -> DlScalar {
        self.blue
    }

    pub fn get_color_space(&self) -> DlColorSpace {
        self.color_space
    }

    pub fn with_alpha(&self, alpha: u8) -> DlColor {
        DlColor::from_argb((self.argb() & 0x00FFFFFF) | ((alpha as u32) << 24))
    }
    pub fn with_red(&self, red: u8) -> DlColor {
        DlColor::from_argb((self.argb() & 0xFF00FFFF) | ((red as u32) << 16))
    }
    pub fn with_green(&self, green: u8) -> DlColor {
        DlColor::from_argb((self.argb() & 0xFFFF00FF) | ((green as u32) << 8))
    }
    pub fn with_blue(&self, blue: u8) -> DlColor {
        DlColor::from_argb((self.argb() & 0xFFFFFF00) | blue as u32)
    }

    pub fn with_alpha_f(&self, alpha: f32) -> DlColor {
        DlColor::with_space(alpha, self.red, self.green, self.blue, self.color_space)
    }
    pub fn with_red_f(&self, red: f32) -> DlColor {
        DlColor::with_space(self.alpha, red, self.green, self.blue, self.color_space)
    }
    pub fn with_green_f(&self, green: f32) -> DlColor {
        DlColor::with_space(self.alpha, self.red, green, self.blue, self.color_space)
    }
    pub fn with_blue_f(&self, blue: f32) -> DlColor {
        DlColor::with_space(self.alpha, self.red, self.green, blue, self.color_space)
    }

    /// Performs a color space transform on the color. Conversions to
    /// Display P3 are not implemented upstream (FML_CHECK); they panic here.
    pub fn with_color_space(&self, color_space: DlColorSpace) -> DlColor {
        use DlColorSpace::*;
        match (self.color_space, color_space) {
            (SRGB, SRGB) => *self,
            (SRGB, ExtendedSRGB) => {
                DlColor::with_space(self.alpha, self.red, self.green, self.blue, ExtendedSRGB)
            }
            (ExtendedSRGB, SRGB) => DlColor::with_space(
                self.alpha,
                clamp01(self.red),
                clamp01(self.green),
                clamp01(self.blue),
                SRGB,
            ),
            (ExtendedSRGB, ExtendedSRGB) => *self,
            (SRGB, DisplayP3) | (ExtendedSRGB, DisplayP3) => panic!("not implemented"),
            (DisplayP3, SRGB) => p3_to_extended_srgb(self).with_color_space(SRGB),
            (DisplayP3, ExtendedSRGB) => p3_to_extended_srgb(self),
            (DisplayP3, DisplayP3) => *self,
        }
    }

    pub fn modulate_opacity(&self, opacity: DlScalar) -> DlColor {
        if opacity <= 0.0 {
            self.with_alpha(0)
        } else if opacity >= 1.0 {
            *self
        } else {
            // `withAlpha(round(getAlpha() * opacity))`: int * float is float,
            // round(float), then the implicit conversion to uint8_t.
            self.with_alpha((self.get_alpha() as f32 * opacity).round() as u8)
        }
    }

    pub fn argb(&self) -> u32 {
        if self.color_space != DlColorSpace::SRGB {
            return self.with_color_space(DlColorSpace::SRGB).argb();
        }
        ((to_c(self.alpha) as u32) << 24)
            | ((to_c(self.red) as u32) << 16)
            | ((to_c(self.green) as u32) << 8)
            | to_c(self.blue) as u32
    }

    /// Checks that no difference in color components exceeds the delta
    /// (default 1/256).
    pub fn is_close(&self, other: &DlColor) -> bool {
        self.is_close_delta(other, 1.0 / 256.0)
    }

    pub fn is_close_delta(&self, other: &DlColor, delta: DlScalar) -> bool {
        self.color_space == other.color_space
            && (self.alpha - other.alpha).abs() < delta
            && (self.red - other.red).abs() < delta
            && (self.green - other.green).abs() < delta
            && (self.blue - other.blue).abs() < delta
    }
}

impl PartialEq for DlColor {
    fn eq(&self, other: &DlColor) -> bool {
        self.alpha == other.alpha
            && self.red == other.red
            && self.green == other.green
            && self.blue == other.blue
            && self.color_space == other.color_space
    }
}

/// `std::clamp(v, 0.0f, 1.0f)`.
fn clamp01(v: f32) -> f32 {
    if v < 0.0 {
        0.0
    } else if 1.0 < v {
        1.0
    } else {
        v
    }
}

const K_SRGB_GAMMA: f64 = 2.4;
const K_SRGB_LINEAR_THRESHOLD: f64 = 0.04045;
const K_SRGB_LINEAR_SLOPE: f64 = 12.92;
const K_SRGB_ENCODED_OFFSET: f64 = 0.055;
const K_SRGB_ENCODED_DIVISOR: f64 = 1.055;
const K_SRGB_LINEAR_TO_ENCODED_THRESHOLD: f64 = 0.0031308;

// sRGB electro-optical transfer function (decode: gamma-encoded to linear).
fn srgb_eotf(v: f64) -> f64 {
    if v <= K_SRGB_LINEAR_THRESHOLD {
        return v / K_SRGB_LINEAR_SLOPE;
    }
    ((v + K_SRGB_ENCODED_OFFSET) / K_SRGB_ENCODED_DIVISOR).powf(K_SRGB_GAMMA)
}

// sRGB opto-electronic transfer function (encode: linear to gamma-encoded).
fn srgb_oetf(v: f64) -> f64 {
    if v <= K_SRGB_LINEAR_TO_ENCODED_THRESHOLD {
        return v * K_SRGB_LINEAR_SLOPE;
    }
    K_SRGB_ENCODED_DIVISOR * v.powf(1.0 / K_SRGB_GAMMA) - K_SRGB_ENCODED_OFFSET
}

// Extended sRGB transfer functions: mirror around zero for negative values.
fn srgb_eotf_extended(v: f64) -> f64 {
    if v < 0.0 { -srgb_eotf(-v) } else { srgb_eotf(v) }
}

fn srgb_oetf_extended(v: f64) -> f64 {
    if v < 0.0 { -srgb_oetf(-v) } else { srgb_oetf(v) }
}

// Linear-light Display P3 to linear-light sRGB (row-major 3x3).
const K_P3_TO_SRGB_LINEAR: [f64; 9] = [
    1.2249401, -0.2249402, 0.0, -0.0420569, 1.0420571, 0.0, -0.0196376, -0.0786507, 1.0982884,
];

fn p3_to_extended_srgb(color: &DlColor) -> DlColor {
    let r_lin = srgb_eotf_extended(color.get_red_f() as f64);
    let g_lin = srgb_eotf_extended(color.get_green_f() as f64);
    let b_lin = srgb_eotf_extended(color.get_blue_f() as f64);

    let m = &K_P3_TO_SRGB_LINEAR;
    let r_srgb_lin = m[0] * r_lin + m[1] * g_lin + m[2] * b_lin;
    let g_srgb_lin = m[3] * r_lin + m[4] * g_lin + m[5] * b_lin;
    let b_srgb_lin = m[6] * r_lin + m[7] * g_lin + m[8] * b_lin;

    let r_out = srgb_oetf_extended(r_srgb_lin);
    let g_out = srgb_oetf_extended(g_srgb_lin);
    let b_out = srgb_oetf_extended(b_srgb_lin);

    DlColor::with_space(
        color.get_alpha_f(),
        r_out as f32,
        g_out as f32,
        b_out as f32,
        DlColorSpace::ExtendedSRGB,
    )
}
