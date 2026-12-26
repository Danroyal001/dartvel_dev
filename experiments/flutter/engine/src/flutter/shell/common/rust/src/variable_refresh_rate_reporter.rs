// Port of flutter/shell/common/variable_refresh_rate_reporter.h.

/// Abstract class that reprents a platform specific mechanism to report
/// current refresh rates.
pub trait VariableRefreshRateReporter: Send + Sync {
    fn get_refresh_rate(&self) -> f64;
}
