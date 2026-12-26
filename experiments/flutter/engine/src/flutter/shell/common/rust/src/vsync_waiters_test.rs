// Port of the part of flutter/shell/common/vsync_waiters_test.h and .cc that
// the ported tests use: `TestRefreshRateReporter`.

use std::sync::Mutex;

use super::variable_refresh_rate_reporter::VariableRefreshRateReporter;

pub struct TestRefreshRateReporter {
    // Upstream's test writes it through a shared_ptr while the display reads
    // it through a weak_ptr; a Mutex makes that sound here.
    refresh_rate_: Mutex<f64>,
}

impl TestRefreshRateReporter {
    pub fn new(refresh_rate: f64) -> TestRefreshRateReporter {
        TestRefreshRateReporter { refresh_rate_: Mutex::new(refresh_rate) }
    }

    pub fn update_refresh_rate(&self, refresh_rate: f64) {
        *self.refresh_rate_.lock().unwrap() = refresh_rate;
    }
}

impl VariableRefreshRateReporter for TestRefreshRateReporter {
    fn get_refresh_rate(&self) -> f64 {
        *self.refresh_rate_.lock().unwrap()
    }
}
