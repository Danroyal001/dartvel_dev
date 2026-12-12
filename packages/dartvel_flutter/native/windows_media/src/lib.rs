//! Windows media for Dartvel.
//!
//! Dart reaches this library through `dart:ffi`; the calls below are the whole
//! interface. They never block and never call into COM from the caller's
//! thread: a player's work happens on a thread of its own, and these only queue
//! a command or read what that thread left behind. Every export catches a panic
//! at the boundary, because one unwinding into Dart ends the process.
//!
//! Everything but the Windows glue builds and is tested on any host (see
//! `core`), so the rules for what is heard and shown are checked without a
//! Windows machine.

pub mod audio_timeline;
pub mod camera_modes;
pub mod clock;
pub mod core;
pub mod crop;
pub mod events;
pub mod frame;
pub mod jpeg;
pub mod location;
pub mod video_queue;

#[cfg(windows)]
pub mod win;

use std::ffi::{c_char, c_void, CStr};
use std::panic::{catch_unwind, AssertUnwindSafe};

/// Bumped when a function changes shape, so Dart can refuse a library older
/// than itself with a message instead of a crash.
pub const ABI_VERSION: u32 = 1;

/// Copies `text` into the caller's buffer. Returns its length in bytes, or the
/// negative of the length needed when the buffer is missing or too small.
pub fn write_out(text: &str, buffer: *mut u8, capacity: usize) -> i32 {
    let bytes = text.as_bytes();
    if buffer.is_null() || capacity < bytes.len() {
        return -(bytes.len() as i32);
    }
    // SAFETY: the caller owns `capacity` writable bytes at `buffer`.
    unsafe { std::ptr::copy_nonoverlapping(bytes.as_ptr(), buffer, bytes.len()) };
    bytes.len() as i32
}

fn guarded<T>(fallback: T, body: impl FnOnce() -> T) -> T {
    catch_unwind(AssertUnwindSafe(body)).unwrap_or(fallback)
}

unsafe fn utf8(text: *const c_char) -> Option<String> {
    if text.is_null() {
        None
    } else {
        CStr::from_ptr(text).to_str().ok().map(str::to_owned)
    }
}

#[no_mangle]
pub extern "C" fn dvwm_abi_version() -> u32 {
    ABI_VERSION
}

/// 1 on Windows, 0 elsewhere: whether the rest of the calls do anything.
#[no_mangle]
pub extern "C" fn dvwm_supported() -> i32 {
    cfg!(windows) as i32
}

#[cfg(windows)]
mod exports {
    use super::*;
    use crate::win::engine::Player;

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_audio_devices(
        capture: i32,
        buffer: *mut u8,
        capacity: usize,
    ) -> i32 {
        guarded(-1, || {
            // COM needs a thread of its own to be initialised on; Dart's is not
            // ours to change.
            let listing = std::thread::spawn(move || {
                let _com = crate::win::ComGuard::new();
                crate::win::devices::list(capture != 0)
            })
            .join();
            let devices = match listing {
                Ok(Ok(devices)) => devices,
                _ => return i32::MIN,
            };
            let json = format!(
                "[{}]",
                devices
                    .iter()
                    .map(|d| format!(
                        "{{\"id\":{},\"name\":{},\"default\":{}}}",
                        crate::events::json_string(&d.id),
                        crate::events::json_string(&d.name),
                        d.is_default
                    ))
                    .collect::<Vec<_>>()
                    .join(",")
            );
            write_out(&json, buffer, capacity)
        })
    }

    #[no_mangle]
    pub extern "C" fn dvwm_player_new() -> *mut c_void {
        guarded(std::ptr::null_mut(), || {
            Box::into_raw(Box::new(Player::new())) as *mut c_void
        })
    }

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_player_free(player: *mut c_void) {
        if !player.is_null() {
            guarded((), || drop(Box::from_raw(player as *mut Player)));
        }
    }

    unsafe fn with<T>(player: *mut c_void, fallback: T, body: impl FnOnce(&Player) -> T) -> T {
        if player.is_null() {
            return fallback;
        }
        guarded(fallback, || body(&*(player as *const Player)))
    }

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_player_open(
        player: *mut c_void,
        location: *const c_char,
        want_video: i32,
        device: *const c_char,
    ) -> i32 {
        let Some(location) = utf8(location) else {
            return -1;
        };
        let device = utf8(device).filter(|d| !d.is_empty());
        with(player, -1, |p| {
            p.open(location, want_video != 0, device);
            0
        })
    }

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_player_play(player: *mut c_void) {
        with(player, (), |p| p.play());
    }

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_player_pause(player: *mut c_void) {
        with(player, (), |p| p.pause());
    }

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_player_seek(
        player: *mut c_void,
        microseconds: i64,
        generation: u64,
    ) {
        with(player, (), |p| p.seek(microseconds, generation));
    }

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_player_set_volume(player: *mut c_void, volume: f32) {
        with(player, (), |p| p.set_volume(volume));
    }

    /// A null or empty device means the default speaker.
    #[no_mangle]
    pub unsafe extern "C" fn dvwm_player_set_device(player: *mut c_void, device: *const c_char) {
        let device = utf8(device).filter(|d| !d.is_empty());
        with(player, (), |p| p.set_device(device));
    }

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_player_next_event(
        player: *mut c_void,
        buffer: *mut u8,
        capacity: usize,
    ) -> i32 {
        with(player, 0, |p| match p.next_event() {
            Some(json) => write_out(&json, buffer, capacity),
            None => 0,
        })
    }

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_player_frame_serial(player: *mut c_void) -> u64 {
        with(player, 0, |p| p.frame_serial())
    }

    /// Copies the picture when it is newer than `seen`. Returns the byte count,
    /// 0 when there is nothing new, or minus the size needed.
    #[no_mangle]
    pub unsafe extern "C" fn dvwm_player_frame(
        player: *mut c_void,
        seen: u64,
        buffer: *mut u8,
        capacity: usize,
        serial: *mut u64,
        width: *mut u32,
        height: *mut u32,
    ) -> i32 {
        with(player, 0, |p| match p.frame_if_newer(seen) {
            None => 0,
            Some((new_serial, w, h, rgba)) => {
                if buffer.is_null() || capacity < rgba.len() {
                    return -(rgba.len() as i32);
                }
                std::ptr::copy_nonoverlapping(rgba.as_ptr(), buffer, rgba.len());
                *serial = new_serial;
                *width = w;
                *height = h;
                rgba.len() as i32
            }
        })
    }

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_player_stats(
        player: *mut c_void,
        buffer: *mut u8,
        capacity: usize,
    ) -> i32 {
        with(player, 0, |p| write_out(&p.stats(), buffer, capacity))
    }

    /// Run `work` on a thread that has COM, for the calls that need it and that
    /// Dart's thread must not make.
    fn on_com_thread<T: Send + 'static>(work: impl FnOnce() -> T + Send + 'static) -> Option<T> {
        std::thread::spawn(move || {
            let _com = crate::win::ComGuard::new();
            work()
        })
        .join()
        .ok()
    }

    /// The monitors, and the cameras, as one JSON object.
    #[no_mangle]
    pub unsafe extern "C" fn dvwm_capture_devices(buffer: *mut u8, capacity: usize) -> i32 {
        guarded(-1, || {
            let found = on_com_thread(|| {
                let _ = crate::win::start_media_foundation();
                let monitors = crate::win::screen::monitors();
                let cameras = crate::win::camera::list().unwrap_or_default();
                (monitors, cameras)
            });
            let Some((monitors, cameras)) = found else {
                return i32::MIN;
            };
            let monitors = monitors
                .iter()
                .map(|m| {
                    format!(
                        "{{\"device\":{},\"left\":{},\"top\":{},\"width\":{},\"height\":{},\"primary\":{}}}",
                        crate::events::json_string(&m.device),
                        m.left,
                        m.top,
                        m.width,
                        m.height,
                        m.primary
                    )
                })
                .collect::<Vec<_>>()
                .join(",");
            let cameras = cameras
                .iter()
                .map(|c| {
                    format!(
                        "{{\"id\":{},\"name\":{}}}",
                        crate::events::json_string(&c.id),
                        crate::events::json_string(&c.name)
                    )
                })
                .collect::<Vec<_>>()
                .join(",");
            write_out(
                &format!("{{\"monitors\":[{monitors}],\"cameras\":[{cameras}]}}"),
                buffer,
                capacity,
            )
        })
    }

    use crate::win::capture::{Capture, CaptureSource};

    #[no_mangle]
    pub extern "C" fn dvwm_capture_screen(
        left: i32,
        top: i32,
        width: i32,
        height: i32,
        fps: u32,
        cursor: i32,
    ) -> *mut c_void {
        guarded(std::ptr::null_mut(), || {
            Box::into_raw(Box::new(Capture::start(CaptureSource::Screen {
                left,
                top,
                width,
                height,
                fps,
                cursor: cursor != 0,
            }))) as *mut c_void
        })
    }

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_capture_camera(
        id: *const c_char,
        width: u32,
        height: u32,
    ) -> *mut c_void {
        let id = utf8(id).unwrap_or_default();
        guarded(std::ptr::null_mut(), || {
            Box::into_raw(Box::new(Capture::start(CaptureSource::Camera {
                id,
                width,
                height,
            }))) as *mut c_void
        })
    }

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_capture_free(capture: *mut c_void) {
        if !capture.is_null() {
            guarded((), || drop(Box::from_raw(capture as *mut Capture)));
        }
    }

    unsafe fn with_capture<T>(
        capture: *mut c_void,
        fallback: T,
        body: impl FnOnce(&Capture) -> T,
    ) -> T {
        if capture.is_null() {
            return fallback;
        }
        guarded(fallback, || body(&*(capture as *const Capture)))
    }

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_capture_frame_serial(capture: *mut c_void) -> u64 {
        with_capture(capture, 0, |c| c.frame_serial())
    }

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_capture_frame(
        capture: *mut c_void,
        seen: u64,
        buffer: *mut u8,
        capacity: usize,
        serial: *mut u64,
        width: *mut u32,
        height: *mut u32,
    ) -> i32 {
        with_capture(capture, 0, |c| match c.frame_if_newer(seen) {
            None => 0,
            Some((new_serial, w, h, rgba)) => {
                if buffer.is_null() || capacity < rgba.len() {
                    return -(rgba.len() as i32);
                }
                std::ptr::copy_nonoverlapping(rgba.as_ptr(), buffer, rgba.len());
                *serial = new_serial;
                *width = w;
                *height = h;
                rgba.len() as i32
            }
        })
    }

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_capture_status(
        capture: *mut c_void,
        buffer: *mut u8,
        capacity: usize,
    ) -> i32 {
        with_capture(capture, 0, |c| write_out(&c.status(), buffer, capacity))
    }

    /// Writes the newest picture to `path` as a JPEG. 0 on success; otherwise
    /// minus one, and `message` (when it has room) says why.
    #[no_mangle]
    pub unsafe extern "C" fn dvwm_capture_photo(
        capture: *mut c_void,
        path: *const c_char,
        quality: i32,
        message: *mut u8,
        message_capacity: usize,
    ) -> i32 {
        let Some(path) = utf8(path) else { return -1 };
        with_capture(capture, -1, |c| match c.frame_if_newer(0) {
            None => {
                write_out("no picture has arrived yet", message, message_capacity);
                -1
            }
            Some((_, w, h, rgba)) => match crate::jpeg::save_jpeg(
                std::path::Path::new(&path),
                w,
                h,
                &rgba,
                quality.clamp(1, 100) as u8,
            ) {
                Ok(()) => 0,
                Err(error) => {
                    write_out(&error, message, message_capacity);
                    -1
                }
            },
        })
    }

    use crate::win::recorder::Recorder;

    /// Starts an MP4 recording. Null on failure, with `message` saying why.
    #[no_mangle]
    pub unsafe extern "C" fn dvwm_recorder_start(
        path: *const c_char,
        width: u32,
        height: u32,
        fps: u32,
        bitrate: u32,
        message: *mut u8,
        message_capacity: usize,
    ) -> *mut c_void {
        let Some(path) = utf8(path) else {
            return std::ptr::null_mut();
        };
        guarded(std::ptr::null_mut(), || {
            match Recorder::start(&path, width, height, fps, bitrate) {
                Ok(recorder) => Box::into_raw(Box::new(recorder)) as *mut c_void,
                Err(error) => {
                    write_out(&error, message, message_capacity);
                    std::ptr::null_mut()
                }
            }
        })
    }

    /// One RGBA picture; 1 when taken, 0 when dropped.
    #[no_mangle]
    pub unsafe extern "C" fn dvwm_recorder_push(
        recorder: *mut c_void,
        rgba: *const u8,
        length: usize,
    ) -> i32 {
        if recorder.is_null() || rgba.is_null() {
            return 0;
        }
        guarded(0, || {
            (&*(recorder as *const Recorder)).push(std::slice::from_raw_parts(rgba, length)) as i32
        })
    }

    /// Finishes the file and frees the recorder. The length recorded in
    /// milliseconds, or minus one with `message` saying why.
    #[no_mangle]
    pub unsafe extern "C" fn dvwm_recorder_stop(
        recorder: *mut c_void,
        message: *mut u8,
        message_capacity: usize,
    ) -> i64 {
        if recorder.is_null() {
            return -1;
        }
        guarded(-1, || {
            match Box::from_raw(recorder as *mut Recorder).stop() {
                Ok(length) => length.as_millis() as i64,
                Err(error) => {
                    write_out(&error, message, message_capacity);
                    -1
                }
            }
        })
    }
}

#[cfg(not(windows))]
mod exports {
    use super::*;

    #[no_mangle]
    pub unsafe extern "C" fn dvwm_audio_devices(
        _capture: i32,
        _buffer: *mut u8,
        _capacity: usize,
    ) -> i32 {
        i32::MIN
    }
    #[no_mangle]
    pub extern "C" fn dvwm_player_new() -> *mut c_void {
        std::ptr::null_mut()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn text_is_copied_when_it_fits() {
        let mut buffer = [0u8; 8];
        assert_eq!(write_out("abc", buffer.as_mut_ptr(), buffer.len()), 3);
        assert_eq!(&buffer[..3], b"abc");
    }

    #[test]
    fn a_buffer_too_small_is_told_how_much_is_needed_and_left_alone() {
        let mut buffer = [7u8; 2];
        assert_eq!(write_out("abcdef", buffer.as_mut_ptr(), buffer.len()), -6);
        assert_eq!(buffer, [7, 7]);
    }

    #[test]
    fn no_buffer_at_all_asks_for_the_size() {
        assert_eq!(write_out("abcd", std::ptr::null_mut(), 0), -4);
    }

    #[test]
    fn a_panic_does_not_cross_the_boundary() {
        assert_eq!(guarded(-1, || -> i32 { panic!("boom") }), -1);
    }

    #[test]
    fn off_windows_nothing_claims_to_work() {
        assert_eq!(dvwm_supported(), cfg!(windows) as i32);
        assert_eq!(dvwm_abi_version(), ABI_VERSION);
    }
}
