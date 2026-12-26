// Port of flutter/fml/backtrace_stub.cc: the backtrace.h functions in a
// build without backtraces (upstream's `enable_backtrace = false`, which is
// also what wasm builds take). Built in place of backtrace.rs by the crate's
// `no_backtrace` feature.

/// `BacktraceHere(offset)`: nothing to report.
pub fn backtrace_here(_offset: usize) -> String {
    String::new()
}

/// `InstallCrashHandler()`: not supported.
pub fn install_crash_handler() {
    // Not supported.
}

pub fn is_crash_handling_supported() -> bool {
    false
}

#[cfg(test)]
mod tests {
    // Not upstream's: the stub's three answers, which upstream's
    // BacktraceTest skips over when crash handling is unsupported.
    use super::*;

    #[test]
    fn the_stub_reports_nothing_and_supports_nothing() {
        assert_eq!(backtrace_here(0), "");
        assert_eq!(backtrace_here(300), "");
        install_crash_handler();
        assert!(!is_crash_handling_supported());
    }
}
