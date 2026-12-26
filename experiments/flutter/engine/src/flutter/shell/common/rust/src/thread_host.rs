// Port of flutter/shell/common/thread_host.h and thread_host.cc.
//
// `ThreadHost::Type` is `Type`, `ThreadHost::ThreadHostConfig` is
// `ThreadHostConfig`; the overloaded constructors are `new` (default
// setter, no mask), `with_mask` and `with_prefix`, and `ThreadHost`'s are
// `default`, `with_prefix` and `new`. A thread is `Option<Box<Thread>>` for
// upstream's nullable `std::unique_ptr<fml::Thread>`.

use std::sync::Arc;

use fml::thread::{Thread, ThreadConfig, ThreadConfigSetter};

#[allow(non_camel_case_types)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u64)]
pub enum Type {
    kPlatform = 1 << 0,
    kUi = 1 << 1,
    kRaster = 1 << 2,
    kIo = 1 << 3,
    kProfiler = 1 << 4,
}

fn default_setter() -> ThreadConfigSetter {
    Arc::new(Thread::set_current_thread_name)
}

/// The collection of all the thread configures, and we create custom thread
/// configure in engine to info the thread.
pub struct ThreadHostConfig {
    pub type_mask: u64,
    pub name_prefix: String,
    pub config_setter: ThreadConfigSetter,
    pub platform_config: Option<ThreadConfig>,
    pub ui_config: Option<ThreadConfig>,
    pub raster_config: Option<ThreadConfig>,
    pub io_config: Option<ThreadConfig>,
    pub profiler_config: Option<ThreadConfig>,
}

impl Default for ThreadHostConfig {
    fn default() -> Self {
        ThreadHostConfig::new()
    }
}

impl ThreadHostConfig {
    /// `ThreadHostConfig(setter = fml::Thread::SetCurrentThreadName)`.
    pub fn new() -> Self {
        ThreadHostConfig::with_setter(default_setter())
    }

    pub fn with_setter(setter: ThreadConfigSetter) -> Self {
        ThreadHostConfig::with_prefix("", 0, setter)
    }

    /// `ThreadHostConfig(mask, setter)`.
    pub fn with_mask(mask: u64, setter: ThreadConfigSetter) -> Self {
        ThreadHostConfig::with_prefix("", mask, setter)
    }

    /// `ThreadHostConfig(name_prefix, mask, setter)`.
    pub fn with_prefix(name_prefix: &str, mask: u64, setter: ThreadConfigSetter) -> Self {
        ThreadHostConfig {
            type_mask: mask,
            name_prefix: name_prefix.to_string(),
            config_setter: setter,
            platform_config: None,
            ui_config: None,
            raster_config: None,
            io_config: None,
            profiler_config: None,
        }
    }

    /// Check if need to create thread.
    pub fn is_thread_needed(&self, ty: Type) -> bool {
        self.type_mask & (ty as u64) != 0
    }

    /// Use the prefix and thread type to generator a thread name.
    pub fn make_thread_name(ty: Type, prefix: &str) -> String {
        match ty {
            Type::kPlatform => format!("{prefix}.platform"),
            Type::kUi => format!("{prefix}.ui"),
            Type::kIo => format!("{prefix}.io"),
            Type::kRaster => format!("{prefix}.raster"),
            Type::kProfiler => format!("{prefix}.profiler"),
        }
    }

    /// Specified the UI Thread Config, meanwhile set the mask.
    pub fn set_ui_config(&mut self, config: &ThreadConfig) {
        self.type_mask |= Type::kUi as u64;
        self.ui_config = Some(config.clone());
    }

    /// Specified the Platform Thread Config, meanwhile set the mask.
    pub fn set_platform_config(&mut self, config: &ThreadConfig) {
        self.type_mask |= Type::kPlatform as u64;
        self.platform_config = Some(config.clone());
    }

    /// Specified the IO Thread Config, meanwhile set the mask.
    pub fn set_raster_config(&mut self, config: &ThreadConfig) {
        self.type_mask |= Type::kRaster as u64;
        self.raster_config = Some(config.clone());
    }

    /// Specified the IO Thread Config, meanwhile set the mask.
    pub fn set_io_config(&mut self, config: &ThreadConfig) {
        self.type_mask |= Type::kIo as u64;
        self.io_config = Some(config.clone());
    }

    /// Specified the ProfilerThread  Config, meanwhile set the mask.
    pub fn set_profiler_config(&mut self, config: &ThreadConfig) {
        self.type_mask |= Type::kProfiler as u64;
        self.profiler_config = Some(config.clone());
    }
}

/// The collection of all the threads used by the engine.
#[derive(Default)]
pub struct ThreadHost {
    pub name_prefix: String,
    pub platform_thread: Option<Box<Thread>>,
    pub ui_thread: Option<Box<Thread>>,
    pub raster_thread: Option<Box<Thread>>,
    pub io_thread: Option<Box<Thread>>,
    pub profiler_thread: Option<Box<Thread>>,
}

impl ThreadHost {
    /// `ThreadHost(name_prefix, mask)`.
    pub fn with_prefix(name_prefix: &str, mask: u64) -> Self {
        ThreadHost::new(&ThreadHostConfig::with_prefix(name_prefix, mask, default_setter()))
    }

    /// `ThreadHost(host_config)`.
    pub fn new(host_config: &ThreadHostConfig) -> Self {
        let mut host = ThreadHost { name_prefix: host_config.name_prefix.clone(), ..ThreadHost::default() };
        if host_config.is_thread_needed(Type::kPlatform) {
            host.platform_thread = Some(host.create_thread(Type::kPlatform, host_config.platform_config.clone(), host_config));
        }

        if host_config.is_thread_needed(Type::kUi) {
            host.ui_thread = Some(host.create_thread(Type::kUi, host_config.ui_config.clone(), host_config));
        }

        if host_config.is_thread_needed(Type::kRaster) {
            host.raster_thread = Some(host.create_thread(Type::kRaster, host_config.raster_config.clone(), host_config));
        }

        if host_config.is_thread_needed(Type::kIo) {
            host.io_thread = Some(host.create_thread(Type::kIo, host_config.io_config.clone(), host_config));
        }

        if host_config.is_thread_needed(Type::kProfiler) {
            host.profiler_thread =
                Some(host.create_thread(Type::kProfiler, host_config.profiler_config.clone(), host_config));
        }
        host
    }

    fn create_thread(
        &self,
        ty: Type,
        thread_config: Option<ThreadConfig>,
        host_config: &ThreadHostConfig,
    ) -> Box<Thread> {
        // if not specified ThreadConfig, create a ThreadConfig.
        let thread_config = thread_config
            .unwrap_or_else(|| ThreadConfig::named(&ThreadHostConfig::make_thread_name(ty, &host_config.name_prefix)));
        Box::new(Thread::with_setter(host_config.config_setter.clone(), thread_config))
    }
}
