//! The programme recorded to an MP4 file: pictures in, H.264 out.
//!
//! Pictures are written when they arrive, stamped with the time they arrived,
//! so a picture the app was too slow to send leaves the one before it on screen
//! a little longer rather than the recording running fast. There is no sound
//! track yet (see docs): the encoder is Windows' own, the file plays anywhere.

use std::sync::mpsc::{sync_channel, SyncSender, TrySendError};
use std::sync::{Arc, Mutex};
use std::thread::JoinHandle;
use std::time::{Duration, Instant};

use super::mp4::Mp4Writer;
use super::{describe, start_media_foundation, ComGuard};
use crate::frame::rgba_to_bgra;

enum Message {
    Picture(Vec<u8>, Duration),
    Finish,
}

pub struct Recorder {
    sender: SyncSender<Message>,
    thread: Option<JoinHandle<Result<Duration, String>>>,
    started: Instant,
    dropped: Arc<Mutex<u64>>,
    expected_len: usize,
}

impl Recorder {
    pub fn start(
        path: &str,
        width: u32,
        height: u32,
        fps: u32,
        bitrate: u32,
    ) -> Result<Self, String> {
        let (sender, receiver) = sync_channel::<Message>(8);
        let (ready_tx, ready_rx) = std::sync::mpsc::channel::<Result<(), String>>();
        let path = path.to_string();
        let thread = std::thread::Builder::new()
            .name("dartvel-media-recorder".into())
            .spawn(move || {
                let _com = ComGuard::new();
                let opened = start_media_foundation()
                    .map_err(|e| describe(&e))
                    .and_then(|_| {
                        Mp4Writer::create(&path, width, height, fps, bitrate, false)
                            .map_err(|e| describe(&e))
                    });
                let writer = match opened {
                    Ok(writer) => {
                        let _ = ready_tx.send(Ok(()));
                        writer
                    }
                    Err(message) => {
                        let _ = ready_tx.send(Err(message.clone()));
                        return Err(message);
                    }
                };
                let mut last = Duration::ZERO;
                while let Ok(message) = receiver.recv() {
                    match message {
                        Message::Picture(bgra, at) => {
                            last = at;
                            writer
                                .write_video(&bgra, at.as_micros() as i64)
                                .map_err(|e| describe(&e))?;
                        }
                        Message::Finish => break,
                    }
                }
                writer.finish().map_err(|e| describe(&e))?;
                Ok(last)
            })
            .map_err(|e| e.to_string())?;
        match ready_rx.recv() {
            Ok(Ok(())) => {}
            Ok(Err(message)) => return Err(message),
            Err(_) => return Err("the recorder thread ended before it started".into()),
        }
        Ok(Self {
            sender,
            thread: Some(thread),
            started: Instant::now(),
            dropped: Arc::new(Mutex::new(0)),
            expected_len: (width * height * 4) as usize,
        })
    }

    /// One picture of RGBA. False when it was dropped (the encoder is behind,
    /// or the picture is the wrong size).
    pub fn push(&self, rgba: &[u8]) -> bool {
        if rgba.len() != self.expected_len {
            return false;
        }
        match self
            .sender
            .try_send(Message::Picture(rgba_to_bgra(rgba), self.started.elapsed()))
        {
            Ok(()) => true,
            Err(TrySendError::Full(_)) | Err(TrySendError::Disconnected(_)) => {
                if let Ok(mut dropped) = self.dropped.lock() {
                    *dropped += 1;
                }
                false
            }
        }
    }

    pub fn dropped(&self) -> u64 {
        self.dropped.lock().map(|d| *d).unwrap_or(0)
    }

    /// Finishes the file; the length recorded.
    pub fn stop(mut self) -> Result<Duration, String> {
        let _ = self.sender.send(Message::Finish);
        match self.thread.take() {
            Some(thread) => thread
                .join()
                .unwrap_or_else(|_| Err("the recorder thread panicked".into())),
            None => Ok(Duration::ZERO),
        }
    }
}
