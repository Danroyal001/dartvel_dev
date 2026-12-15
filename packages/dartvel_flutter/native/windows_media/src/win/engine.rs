//! The thread a player lives on.
//!
//! One thread per player does everything that touches Windows: it opens the
//! source reader, reads samples (the call that can block on a network), feeds
//! the speaker and applies what Dart asked. Dart's calls only put a command in a
//! queue and read what the thread left behind, so a stalled stream never stops
//! Dart and no COM call is ever made from a thread of Dart's.

use std::sync::mpsc::{channel, Receiver, RecvTimeoutError, Sender};
use std::sync::{Arc, Mutex};
use std::thread::JoinHandle;
use std::time::{Duration, Instant};

use super::audio_out::AudioOut;
use super::decoder::{Decoder, CHANNELS, SAMPLE_RATE};
use super::{describe, start_media_foundation, ComGuard};
use crate::core::{AudioSink, Core, SourceInfo};
use crate::events::json_string;

/// The speaker as the core sees it.
struct WasapiSink(AudioOut);

// SAFETY: the sink is made on the engine thread, handed to the core under its
// mutex and only ever called from the engine thread (Dart's calls are commands,
// not COM calls). WASAPI clients are free-threaded in any case.
unsafe impl Send for WasapiSink {}

fn text(error: windows::core::Error) -> String {
    describe(&error)
}

impl AudioSink for WasapiSink {
    fn writable_frames(&mut self) -> Result<usize, String> {
        self.0.writable_frames().map(|n| n as usize).map_err(text)
    }
    fn padding_frames(&mut self) -> Result<usize, String> {
        self.0.padding_frames().map(|n| n as usize).map_err(text)
    }
    fn write(&mut self, samples: &[f32]) -> Result<(), String> {
        self.0.write(samples).map_err(text)
    }
    fn start(&mut self) -> Result<(), String> {
        self.0.start().map_err(text)
    }
    fn stop(&mut self) -> Result<(), String> {
        self.0.stop().map_err(text)
    }
    fn reset(&mut self) -> Result<(), String> {
        self.0.reset().map_err(text)
    }
}

enum Command {
    Open {
        location: String,
        want_video: bool,
        device: Option<String>,
    },
    Play,
    Pause,
    Seek {
        us: i64,
        generation: u64,
    },
    Volume(f32),
    Device(Option<String>),
    Quit,
}

/// What Dart reads: nothing here needs the engine thread.
struct Shared {
    core: Mutex<Core>,
    stats: Mutex<String>,
    notes: Mutex<Vec<String>>,
}

pub struct Player {
    shared: Arc<Shared>,
    commands: Sender<Command>,
    thread: Option<JoinHandle<()>>,
}

impl Player {
    pub fn new() -> Self {
        let shared = Arc::new(Shared {
            core: Mutex::new(Core::new(SAMPLE_RATE, CHANNELS as usize)),
            stats: Mutex::new("{}".to_string()),
            notes: Mutex::new(Vec::new()),
        });
        let (commands, inbox) = channel();
        let engine_shared = shared.clone();
        let thread = std::thread::Builder::new()
            .name("dartvel-media-player".into())
            .spawn(move || run(engine_shared, inbox))
            .ok();
        Self {
            shared,
            commands,
            thread,
        }
    }

    fn send(&self, command: Command) {
        let _ = self.commands.send(command);
    }

    pub fn open(&self, location: String, want_video: bool, device: Option<String>) {
        self.send(Command::Open {
            location,
            want_video,
            device,
        });
    }
    pub fn play(&self) {
        self.send(Command::Play);
    }
    pub fn pause(&self) {
        self.send(Command::Pause);
    }
    pub fn seek(&self, us: i64, generation: u64) {
        self.send(Command::Seek { us, generation });
    }
    pub fn set_volume(&self, volume: f32) {
        self.send(Command::Volume(volume));
    }
    pub fn set_device(&self, device: Option<String>) {
        self.send(Command::Device(device));
    }

    /// The next event as JSON, if any.
    pub fn next_event(&self) -> Option<String> {
        self.shared
            .core
            .lock()
            .ok()?
            .pop_event()
            .map(|event| event.to_json())
    }

    pub fn frame_serial(&self) -> u64 {
        self.shared
            .core
            .lock()
            .map(|core| core.frame().serial())
            .unwrap_or(0)
    }

    /// The picture, when it is newer than `seen`.
    pub fn frame_if_newer(&self, seen: u64) -> Option<(u64, u32, u32, Vec<u8>)> {
        let core = self.shared.core.lock().ok()?;
        core.frame()
            .newer_than(seen)
            .map(|(serial, w, h, rgba)| (serial, w, h, rgba.to_vec()))
    }

    /// Counters as of the engine's last look, as JSON.
    pub fn stats(&self) -> String {
        self.shared
            .stats
            .lock()
            .map(|s| s.clone())
            .unwrap_or_else(|_| "{}".into())
    }
}

impl Drop for Player {
    fn drop(&mut self) {
        self.send(Command::Quit);
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
    }
}

fn note(shared: &Shared, message: String) {
    if let Ok(mut notes) = shared.notes.lock() {
        if notes.len() < 20 {
            notes.push(message);
        }
    }
}

fn open_speaker(device: Option<&str>) -> Result<Box<dyn AudioSink + Send>, String> {
    AudioOut::open(device, SAMPLE_RATE, CHANNELS)
        .map(|out| Box::new(WasapiSink(out)) as Box<dyn AudioSink + Send>)
        .map_err(text)
}

struct Engine {
    shared: Arc<Shared>,
    epoch: Instant,
    decoder: Option<Decoder>,
    device: Option<String>,
    quit: bool,
}

impl Engine {
    fn now(&self) -> u64 {
        self.epoch.elapsed().as_micros() as u64
    }

    fn core(&self) -> std::sync::MutexGuard<'_, Core> {
        // A panic while the core was held leaves it poisoned; the state is
        // still the best there is.
        self.shared
            .core
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner())
    }

    fn apply(&mut self, command: Command) {
        let now = self.now();
        match command {
            Command::Quit => self.quit = true,
            Command::Open {
                location,
                want_video,
                device,
            } => {
                self.device = device;
                self.decoder = self.open_source(&location, want_video);
            }
            Command::Play => self.core().play(now),
            Command::Pause => self.core().pause(now),
            Command::Seek { us, generation } => self.core().seek(us, generation, now),
            Command::Volume(volume) => self.core().set_volume(volume),
            Command::Device(device) => {
                self.device = device;
                let sink = match open_speaker(self.device.as_deref()) {
                    Ok(sink) => Some(sink),
                    Err(error) => {
                        note(&self.shared, format!("speaker: {error}"));
                        None
                    }
                };
                self.core().replace_sink(sink, now);
            }
        }
    }

    fn open_source(&mut self, location: &str, want_video: bool) -> Option<Decoder> {
        if let Err(error) = start_media_foundation() {
            self.core().on_source_error(format!(
                "Media Foundation could not start: {}",
                describe(&error)
            ));
            return None;
        }
        self.core().close();
        match Decoder::open(location, want_video) {
            Ok(source) => {
                if let Some(warning) = &source.audio_warning {
                    note(&self.shared, format!("sound track skipped: {warning}"));
                }
                let sink = if source.audio_stream.is_some() {
                    match open_speaker(self.device.as_deref()) {
                        Ok(sink) => Some(sink),
                        Err(error) => {
                            note(&self.shared, format!("no speaker: {error}"));
                            None
                        }
                    }
                } else {
                    None
                };
                let info = SourceInfo {
                    duration_us: source.duration_us,
                    has_audio: source.audio_stream.is_some(),
                    has_video: source.video_stream.is_some(),
                };
                self.core().open(info, sink);
                Some(source)
            }
            Err(error) => {
                self.core()
                    .on_source_error(format!("{} ({location})", describe(&error)));
                None
            }
        }
    }

    fn publish_stats(&self) {
        let mut json = self.core().stats_json(self.now());
        let notes = self
            .shared
            .notes
            .lock()
            .map(|n| n.clone())
            .unwrap_or_default();
        if !notes.is_empty() {
            json.pop();
            json.push_str(",\"notes\":[");
            json.push_str(
                &notes
                    .iter()
                    .map(|n| json_string(n))
                    .collect::<Vec<_>>()
                    .join(","),
            );
            json.push_str("]}");
        }
        if let Ok(mut stats) = self.shared.stats.lock() {
            *stats = json;
        }
    }
}

fn run(shared: Arc<Shared>, inbox: Receiver<Command>) {
    let _com = ComGuard::new();
    let mut engine = Engine {
        shared,
        epoch: Instant::now(),
        decoder: None,
        device: None,
        quit: false,
    };
    let mut last_stats = Instant::now() - Duration::from_secs(1);

    while !engine.quit {
        while let Ok(command) = inbox.try_recv() {
            engine.apply(command);
        }
        if engine.quit {
            break;
        }

        let (wants, seek) = {
            let mut core = engine.core();
            (core.wants_read(), core.take_source_seek())
        };
        if let (Some(us), Some(source)) = (seek, engine.decoder.as_mut()) {
            if let Err(error) = source.seek(us) {
                engine.core().on_source_error(describe(&error));
            }
        }
        if wants {
            if let Some(source) = engine.decoder.as_mut() {
                // Outside the lock: this is the call that can block.
                let read = source.read();
                match read {
                    Ok(item) => engine.core().on_item(item),
                    Err(error) => engine.core().on_source_error(describe(&error)),
                }
            }
        }

        let now = engine.now();
        let lost = {
            let mut core = engine.core();
            core.service(now);
            core.take_sink_lost()
        };
        if lost {
            // The default speaker may have changed (headphones, a display's
            // sound): try the one that was asked for again, once.
            match open_speaker(engine.device.as_deref()) {
                Ok(sink) => engine.core().replace_sink(Some(sink), now),
                Err(_) => note(
                    &engine.shared,
                    "the speaker went away and could not be reopened".into(),
                ),
            }
        }
        if last_stats.elapsed() >= Duration::from_millis(100) {
            last_stats = Instant::now();
            engine.publish_stats();
        }
        if !wants {
            // Nothing to read: wait for a command, or a few milliseconds.
            match inbox.recv_timeout(Duration::from_millis(4)) {
                Ok(command) => engine.apply(command),
                Err(RecvTimeoutError::Timeout) => {}
                Err(RecvTimeoutError::Disconnected) => break,
            }
        }
    }
    engine.core().close();
}
