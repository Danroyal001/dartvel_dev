//! A picture source (the screen, or a camera) on a thread of its own, keeping
//! the newest picture for Dart to collect.

use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::thread::JoinHandle;
use std::time::{Duration, Instant};

use super::camera::CameraReader;
use super::screen::Grabber;
use super::{describe, start_media_foundation, ComGuard};
use crate::events::json_string;
use crate::frame::{bgrx_rows_to_rgba, FrameSlot};

pub enum CaptureSource {
    /// A rectangle of the desktop, in physical pixels.
    Screen {
        left: i32,
        top: i32,
        width: i32,
        height: i32,
        fps: u32,
        cursor: bool,
    },
    /// A camera by its id (empty: the first), at most `width` x `height`.
    Camera { id: String, width: u32, height: u32 },
}

struct Shared {
    frame: Mutex<FrameSlot>,
    stop: AtomicBool,
    opened: AtomicBool,
    error: Mutex<Option<String>>,
    pictures: AtomicU64,
}

pub struct Capture {
    shared: Arc<Shared>,
    thread: Option<JoinHandle<()>>,
}

impl Capture {
    pub fn start(source: CaptureSource) -> Self {
        let shared = Arc::new(Shared {
            frame: Mutex::new(FrameSlot::new()),
            stop: AtomicBool::new(false),
            opened: AtomicBool::new(false),
            error: Mutex::new(None),
            pictures: AtomicU64::new(0),
        });
        let worker = shared.clone();
        let thread = std::thread::Builder::new()
            .name("dartvel-media-capture".into())
            .spawn(move || {
                let _com = ComGuard::new();
                let outcome = match source {
                    CaptureSource::Screen {
                        left,
                        top,
                        width,
                        height,
                        fps,
                        cursor,
                    } => run_screen(&worker, left, top, width, height, fps, cursor),
                    CaptureSource::Camera { id, width, height } => {
                        run_camera(&worker, &id, width, height)
                    }
                };
                if let Err(message) = outcome {
                    if let Ok(mut error) = worker.error.lock() {
                        *error = Some(message);
                    }
                }
            })
            .ok();
        Self { shared, thread }
    }

    pub fn frame_serial(&self) -> u64 {
        self.shared
            .frame
            .lock()
            .map(|slot| slot.serial())
            .unwrap_or(0)
    }

    pub fn frame_if_newer(&self, seen: u64) -> Option<(u64, u32, u32, Vec<u8>)> {
        let slot = self.shared.frame.lock().ok()?;
        slot.newer_than(seen)
            .map(|(serial, w, h, rgba)| (serial, w, h, rgba.to_vec()))
    }

    /// State as JSON: opening, running or failed, with the reason and a count.
    pub fn status(&self) -> String {
        let error = self.shared.error.lock().ok().and_then(|e| e.clone());
        let state = if error.is_some() {
            "failed"
        } else if self.shared.opened.load(Ordering::Relaxed) {
            "running"
        } else {
            "opening"
        };
        format!(
            "{{\"state\":\"{state}\",\"error\":{},\"pictures\":{}}}",
            error
                .map(|e| json_string(&e))
                .unwrap_or_else(|| "null".into()),
            self.shared.pictures.load(Ordering::Relaxed)
        )
    }
}

impl Drop for Capture {
    fn drop(&mut self) {
        self.shared.stop.store(true, Ordering::Relaxed);
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
    }
}

fn publish(shared: &Shared, width: u32, height: u32, rgba: Vec<u8>) {
    if let Ok(mut slot) = shared.frame.lock() {
        slot.set(width, height, rgba);
    }
    shared.pictures.fetch_add(1, Ordering::Relaxed);
}

fn run_screen(
    shared: &Shared,
    left: i32,
    top: i32,
    width: i32,
    height: i32,
    fps: u32,
    cursor: bool,
) -> Result<(), String> {
    let mut grabber = Grabber::new(left, top, width, height, cursor)?;
    shared.opened.store(true, Ordering::Relaxed);
    let interval = Duration::from_micros(1_000_000 / fps.clamp(1, 60) as u64);
    let mut next = Instant::now();
    while !shared.stop.load(Ordering::Relaxed) {
        let bgra = grabber.grab()?;
        // GDI leaves the fourth byte of each pixel empty; the conversion makes it opaque.
        let rgba = unsafe {
            bgrx_rows_to_rgba(
                bgra.as_ptr(),
                width as isize * 4,
                width as usize,
                height as usize,
            )
        };
        publish(shared, width as u32, height as u32, rgba);
        next += interval;
        let now = Instant::now();
        if next > now {
            std::thread::sleep(next - now);
        } else {
            next = now;
        }
    }
    Ok(())
}

fn run_camera(shared: &Shared, id: &str, width: u32, height: u32) -> Result<(), String> {
    start_media_foundation().map_err(|error| describe(&error))?;
    let mut camera = CameraReader::open(id, width, height)?;
    shared.opened.store(true, Ordering::Relaxed);
    while !shared.stop.load(Ordering::Relaxed) {
        if let Some((w, h, rgba)) = camera.read()? {
            publish(shared, w, h, rgba);
        }
    }
    Ok(())
}
