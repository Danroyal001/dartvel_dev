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
pub mod clock;
pub mod core;
pub mod events;
pub mod frame;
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
