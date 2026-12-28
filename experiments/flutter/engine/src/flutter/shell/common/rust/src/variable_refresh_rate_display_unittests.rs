// Port of flutter/shell/common/variable_refresh_rate_display_unittests.cc.

use std::sync::{Arc, Weak};

use super::display::Display;
use super::variable_refresh_rate_display::*;
use super::variable_refresh_rate_reporter::VariableRefreshRateReporter;
use super::vsync_waiters_test::TestRefreshRateReporter;

fn weak(reporter: &Arc<TestRefreshRateReporter>) -> Weak<dyn VariableRefreshRateReporter> {
    Arc::downgrade(reporter) as Weak<dyn VariableRefreshRateReporter>
}

#[test]
fn report_correct_initial_refresh_rate() {
    let refresh_rate_reporter = Arc::new(TestRefreshRateReporter::new(60.0));
    let display = VariableRefreshRateDisplay::new(0, weak(&refresh_rate_reporter), 600.0, 800.0, 60.0);
    assert_eq!(display.get_refresh_rate(), 60.0);
}

#[test]
fn report_correct_refresh_rate_when_updated() {
    let refresh_rate_reporter = Arc::new(TestRefreshRateReporter::new(60.0));
    let display = VariableRefreshRateDisplay::new(0, weak(&refresh_rate_reporter), 600.0, 800.0, 60.0);
    refresh_rate_reporter.update_refresh_rate(30.0);
    assert_eq!(display.get_refresh_rate(), 30.0);
}

#[test]
fn report_0_if_reporter_shared_pointer_is_destroyed_after_display_creation() {
    let refresh_rate_reporter = Arc::new(TestRefreshRateReporter::new(60.0));
    let display = VariableRefreshRateDisplay::new(0, weak(&refresh_rate_reporter), 600.0, 800.0, 60.0);
    drop(refresh_rate_reporter);
    assert_eq!(display.get_refresh_rate(), 0.0);
}

#[test]
fn report_0_if_reporter_shared_pointer_is_destroyed_before_display_creation() {
    let refresh_rate_reporter = Arc::new(TestRefreshRateReporter::new(60.0));
    let reporter = weak(&refresh_rate_reporter);
    drop(refresh_rate_reporter);
    let display = VariableRefreshRateDisplay::new(0, reporter, 600.0, 800.0, 60.0);
    assert_eq!(display.get_refresh_rate(), 0.0);
}
