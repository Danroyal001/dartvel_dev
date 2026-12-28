// Not an upstream file: the crate root of the Rust port of
// flutter/shell/common. Each module ports the file of the same name and
// names it in its first line; `*_unittests` modules port the upstream gtest
// files of the same name. See README.md.

pub mod base64;
pub mod display;
pub mod display_manager;
pub mod pipeline;
pub mod resource_cache_limit_calculator;
pub mod thread_host;
pub mod variable_refresh_rate_display;
pub mod variable_refresh_rate_reporter;

#[cfg(test)]
mod base64_unittests;
#[cfg(test)]
mod pipeline_unittests;
#[cfg(test)]
mod resource_cache_limit_calculator_unittests;
#[cfg(test)]
mod thread_host_unittests;
#[cfg(test)]
mod variable_refresh_rate_display_unittests;
#[cfg(test)]
mod vsync_waiters_test;
