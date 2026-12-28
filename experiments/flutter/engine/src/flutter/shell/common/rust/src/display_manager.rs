// Port of flutter/shell/common/display_manager.h and display_manager.cc.

use std::sync::Mutex;

use super::display::{Display, K_UNKNOWN_DISPLAY_REFRESH_RATE};

/// Manages lifecycle of the connected displays. This class is thread-safe.
#[derive(Default)]
pub struct DisplayManager {
    /// Guards `displays_` vector.
    displays_: Mutex<Vec<Box<dyn Display>>>,
}

impl DisplayManager {
    pub fn new() -> Self {
        DisplayManager::default()
    }

    /// Returns the display refresh rate of the main display. In cases where
    /// there is only one display connected, it will return that. We do not
    /// yet support cases where there are multiple displays.
    ///
    /// When there are no registered displays, it returns
    /// `kUnknownDisplayRefreshRate`.
    pub fn get_main_display_refresh_rate(&self) -> f64 {
        let displays = self.displays_.lock().unwrap_or_else(|e| e.into_inner());
        match displays.first() {
            None => K_UNKNOWN_DISPLAY_REFRESH_RATE,
            Some(display) => display.get_refresh_rate(),
        }
    }

    /// Handles the display updates.
    pub fn handle_display_updates(&self, displays: Vec<Box<dyn Display>>) {
        *self.displays_.lock().unwrap_or_else(|e| e.into_inner()) = displays;
    }
}
