// Port of flutter/shell/common/display.h and display.cc.
//
// `Display` is a class with virtual getters upstream; here it is a trait
// whose default methods are the base class's, over `DisplayBase` (its
// fields), so that `VariableRefreshRateDisplay` overrides only
// `get_refresh_rate` as upstream's subclass does. `FixedDisplay` is the
// base class itself, instantiated.

/// Unique ID per display that is stable until the Flutter application
/// restarts. See also: `flutter::Display`
pub type DisplayId = usize;

/// To be used when the display refresh rate is unknown.
pub const K_UNKNOWN_DISPLAY_REFRESH_RATE: f64 = 0.0;

/// The POD of a |Display|. This data is for a point in time and suitable
/// for copying.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct DisplayData {
    pub id: DisplayId,
    pub width: f64,
    pub height: f64,
    pub pixel_ratio: f64,
    pub refresh_rate: f64,
}

/// The fields of upstream's `Display`.
#[derive(Debug)]
pub struct DisplayBase {
    display_id_: DisplayId,
    refresh_rate_: f64,
    width_: f64,
    height_: f64,
    device_pixel_ratio_: f64,
}

impl DisplayBase {
    /// Construct a new Display object in case where the display id of the
    /// display is known.
    pub fn new(display_id: DisplayId, refresh_rate: f64, width: f64, height: f64, device_pixel_ratio: f64) -> Self {
        DisplayBase { display_id_: display_id, refresh_rate_: refresh_rate, width_: width, height_: height, device_pixel_ratio_: device_pixel_ratio }
    }
}

/// Display refers to a graphics hardware system consisting of a framebuffer,
/// typically a monitor or a screen. This class holds the various display
/// settings.
pub trait Display: Send + Sync {
    /// The base class's fields.
    fn base(&self) -> &DisplayBase;

    /// Get the display's maximum refresh rate in the unit of frame per
    /// second. Return `kUnknownDisplayRefreshRate` if the refresh rate is
    /// unknown.
    fn get_refresh_rate(&self) -> f64 {
        self.base().refresh_rate_
    }

    /// Returns the `DisplayId` of the display.
    fn get_display_id(&self) -> DisplayId {
        self.base().display_id_
    }

    /// The width of the display in physical pixels.
    fn get_width(&self) -> f64 {
        self.base().width_
    }

    /// The height of the display in physical pixels.
    fn get_height(&self) -> f64 {
        self.base().height_
    }

    /// The device pixel ratio of the display.
    fn get_device_pixel_ratio(&self) -> f64 {
        self.base().device_pixel_ratio_
    }

    fn get_display_data(&self) -> DisplayData {
        DisplayData {
            id: self.get_display_id(),
            width: self.get_width(),
            height: self.get_height(),
            pixel_ratio: self.get_device_pixel_ratio(),
            refresh_rate: self.get_refresh_rate(),
        }
    }
}

/// Upstream's `Display` constructed directly (not subclassed).
#[derive(Debug)]
pub struct FixedDisplay {
    base_: DisplayBase,
}

impl FixedDisplay {
    pub fn new(display_id: DisplayId, refresh_rate: f64, width: f64, height: f64, device_pixel_ratio: f64) -> Self {
        FixedDisplay { base_: DisplayBase::new(display_id, refresh_rate, width, height, device_pixel_ratio) }
    }
}

impl Display for FixedDisplay {
    fn base(&self) -> &DisplayBase {
        &self.base_
    }
}
