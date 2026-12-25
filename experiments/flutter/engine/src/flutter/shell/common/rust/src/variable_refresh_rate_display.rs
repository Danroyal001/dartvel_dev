// Port of flutter/shell/common/variable_refresh_rate_display.h and .cc.

use std::sync::Weak;

use super::display::{Display, DisplayBase, DisplayId};
use super::variable_refresh_rate_reporter::VariableRefreshRateReporter;

fn get_initial_refresh_rate(refresh_rate_reporter: &Weak<dyn VariableRefreshRateReporter>) -> f64 {
    if let Some(reporter) = refresh_rate_reporter.upgrade() {
        return reporter.get_refresh_rate();
    }
    0.0
}

/// A Display where the refresh rate can change over time.
pub struct VariableRefreshRateDisplay {
    base_: DisplayBase,
    refresh_rate_reporter_: Weak<dyn VariableRefreshRateReporter>,
}

impl VariableRefreshRateDisplay {
    pub fn new(
        display_id: DisplayId,
        refresh_rate_reporter: Weak<dyn VariableRefreshRateReporter>,
        width: f64,
        height: f64,
        device_pixel_ratio: f64,
    ) -> Self {
        VariableRefreshRateDisplay {
            base_: DisplayBase::new(
                display_id,
                get_initial_refresh_rate(&refresh_rate_reporter),
                width,
                height,
                device_pixel_ratio,
            ),
            refresh_rate_reporter_: refresh_rate_reporter,
        }
    }
}

impl Display for VariableRefreshRateDisplay {
    fn base(&self) -> &DisplayBase {
        &self.base_
    }

    // |Display|
    fn get_refresh_rate(&self) -> f64 {
        get_initial_refresh_rate(&self.refresh_rate_reporter_)
    }
}
