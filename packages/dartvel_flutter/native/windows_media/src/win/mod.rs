//! Everything that touches Windows. Compiled only on Windows.

use std::sync::OnceLock;

use windows::core::Result;
use windows::Win32::Media::MediaFoundation::{MFStartup, MFSTARTUP_FULL, MF_VERSION};
use windows::Win32::System::Com::{CoInitializeEx, CoUninitialize, COINIT_MULTITHREADED};

pub mod audio_out;
pub mod camera;
pub mod capture;
pub mod decoder;
pub mod devices;
pub mod engine;
pub mod mp4;
pub mod recorder;
pub mod screen;

/// COM for the current thread, undone when it ends. Every thread this library
/// starts holds one; a thread of Dart's must never be asked to.
pub struct ComGuard;

impl ComGuard {
    pub fn new() -> Self {
        // S_FALSE (already initialised on this thread) is fine and still must
        // be balanced, which Drop does. A different apartment model is not
        // something to recover from: the calls that follow report it.
        let _ = unsafe { CoInitializeEx(None, COINIT_MULTITHREADED) };
        ComGuard
    }
}

impl Drop for ComGuard {
    fn drop(&mut self) {
        unsafe { CoUninitialize() };
    }
}

/// Starts Media Foundation once for the process. The result is remembered, so a
/// failure is reported the same way every time it is asked.
pub fn start_media_foundation() -> Result<()> {
    static STARTED: OnceLock<std::result::Result<(), windows::core::Error>> = OnceLock::new();
    STARTED
        .get_or_init(|| unsafe { MFStartup(MF_VERSION, MFSTARTUP_FULL) })
        .clone()
}

/// An HRESULT as people search for it: `0x80070005`.
pub fn describe(error: &windows::core::Error) -> String {
    format!(
        "{} (0x{:08X})",
        error.message().trim(),
        error.code().0 as u32
    )
}
