// Not an upstream file: upstream has no thread_host unittest (the shell's
// tests use ThreadHost without checking it). These check what
// thread_host.cc does: the names, the mask, the configs and the setter.

use std::sync::{Arc, Mutex};

use fml::synchronization::waitable_event::AutoResetWaitableEvent;
use fml::thread::{ThreadConfig, ThreadPriority};

use super::thread_host::*;

#[test]
fn make_thread_name() {
    assert_eq!(ThreadHostConfig::make_thread_name(Type::kPlatform, "io.flutter"), "io.flutter.platform");
    assert_eq!(ThreadHostConfig::make_thread_name(Type::kUi, "io.flutter"), "io.flutter.ui");
    assert_eq!(ThreadHostConfig::make_thread_name(Type::kRaster, "io.flutter"), "io.flutter.raster");
    assert_eq!(ThreadHostConfig::make_thread_name(Type::kIo, "io.flutter"), "io.flutter.io");
    assert_eq!(ThreadHostConfig::make_thread_name(Type::kProfiler, ""), ".profiler");
}

#[test]
fn the_setters_set_the_mask_and_the_config() {
    let mut config = ThreadHostConfig::new();
    assert_eq!(config.type_mask, 0);
    config.set_ui_config(&ThreadConfig::named("my ui"));
    config.set_io_config(&ThreadConfig::new("my io", ThreadPriority::kBackground));
    assert_eq!(config.type_mask, (Type::kUi as u64) | (Type::kIo as u64));
    assert!(config.is_thread_needed(Type::kUi));
    assert!(!config.is_thread_needed(Type::kRaster));
    assert_eq!(config.ui_config, Some(ThreadConfig::named("my ui")));
    assert_eq!(config.io_config.as_ref().unwrap().priority, ThreadPriority::kBackground);
    config.set_platform_config(&ThreadConfig::named("p"));
    config.set_raster_config(&ThreadConfig::named("r"));
    config.set_profiler_config(&ThreadConfig::named("f"));
    assert_eq!(config.type_mask, 0b11111);
}

#[test]
fn only_the_masked_threads_are_created() {
    let host = ThreadHost::with_prefix("test", (Type::kUi as u64) | (Type::kRaster as u64));
    assert_eq!(host.name_prefix, "test");
    assert!(host.platform_thread.is_none());
    assert!(host.ui_thread.is_some());
    assert!(host.raster_thread.is_some());
    assert!(host.io_thread.is_none());
    assert!(host.profiler_thread.is_none());
    let empty = ThreadHost::default();
    assert!(empty.ui_thread.is_none() && empty.name_prefix.is_empty());
}

#[test]
fn threads_get_their_config_or_a_named_default() {
    let seen: Arc<Mutex<Vec<ThreadConfig>>> = Arc::new(Mutex::new(Vec::new()));
    let recorder = seen.clone();
    let mut config = ThreadHostConfig::with_prefix(
        "dv",
        (Type::kPlatform as u64) | (Type::kIo as u64),
        Arc::new(move |c: &ThreadConfig| recorder.lock().unwrap().push(c.clone())),
    );
    config.set_io_config(&ThreadConfig::new("custom io", ThreadPriority::kBackground));
    let host = ThreadHost::new(&config);
    // Each thread runs the setter before it starts its loop; wait for both
    // by running a task on each.
    for thread in [host.platform_thread.as_ref().unwrap(), host.io_thread.as_ref().unwrap()] {
        let latch = Arc::new(AutoResetWaitableEvent::new());
        let signal = latch.clone();
        thread.get_task_runner().post_task(fml::closure::closure::new(move || signal.signal()));
        latch.wait();
    }
    let mut names: Vec<(String, ThreadPriority)> =
        seen.lock().unwrap().iter().map(|c| (c.name.clone(), c.priority)).collect();
    names.sort_by(|a, b| a.0.cmp(&b.0));
    assert_eq!(
        names,
        vec![
            ("custom io".to_string(), ThreadPriority::kBackground),
            ("dv.platform".to_string(), ThreadPriority::kNormal),
        ]
    );
}
