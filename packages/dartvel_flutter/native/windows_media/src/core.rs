//! The player's state machine, with no Windows in it.
//!
//! Everything that decides anything lives here: when the sound device is
//! started, which picture is on screen, what position is reported, when the end
//! has been reached, what a seek does. The Windows pieces (the source reader,
//! the speaker) are reached through [`AudioSink`] and [`Item`], so every rule
//! can be tested on any machine by driving the core with a scripted source and a
//! fake speaker and a clock the test moves by hand. That is the only way this
//! was ever going to be tested before a real Windows laptop ran it.
//!
//! Nothing here blocks. The thread that owns the decoder reads outside the
//! lock the core lives behind, so a network stall never stops Dart's calls.

use crate::audio_timeline::AudioTimeline;
use crate::clock::MediaClock;
use crate::events::{Event, EventQueue};
use crate::frame::FrameSlot;
use crate::video_queue::{Picture, VideoQueue};

/// What one read of the source produced.
pub enum Item {
    Audio {
        pts_us: i64,
        samples: Vec<f32>,
    },
    Video {
        pts_us: i64,
        width: u32,
        height: u32,
        rgba: Vec<u8>,
    },
    /// A gap marker or a sample with nothing in it.
    Nothing,
    /// Every stream has ended.
    End,
}

/// A speaker.
pub trait AudioSink {
    /// Frames that fit in the device's buffer right now.
    fn writable_frames(&mut self) -> Result<usize, String>;
    /// Frames written and not yet played.
    fn padding_frames(&mut self) -> Result<usize, String>;
    fn write(&mut self, samples: &[f32]) -> Result<(), String>;
    fn start(&mut self) -> Result<(), String>;
    fn stop(&mut self) -> Result<(), String>;
    /// Empties the buffer. Only called while stopped.
    fn reset(&mut self) -> Result<(), String>;
}

/// What the source turned out to be, known once it is open.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct SourceInfo {
    pub duration_us: i64,
    pub has_audio: bool,
    pub has_video: bool,
}

pub struct Core {
    rate: u32,
    channels: usize,
    info: Option<SourceInfo>,
    sink: Option<Box<dyn AudioSink + Send>>,
    timeline: AudioTimeline,
    clock: MediaClock,
    video: VideoQueue,
    events: EventQueue,
    frame: FrameSlot,

    playing: bool,
    output_started: bool,
    waiting_announced: bool,
    decode_ended: bool,
    completed: bool,
    failed: bool,

    source_seek: Option<i64>,
    pending_seek: Option<(u64, i64)>,
    completed_seek: u64,
    skip_before_us: i64,
    fallback: Option<Picture>,
    shown_since_seek: bool,
    shown_size: (u32, u32),

    volume: f32,
    last_position_us: i64,
    last_position_event_us: u64,
    sink_lost: bool,

    peak: f32,
    decoded_peak: f32,
    pictures_shown: u64,
    pictures_decoded: u64,
    audio_frames_decoded: u64,
}

/// Decode ahead while less than this much sound is buffered...
const AUDIO_TARGET_MS: usize = 400;
/// ...and never more than this much.
const AUDIO_LIMIT_MS: usize = 3000;
const VIDEO_TARGET: usize = 4;
const VIDEO_LIMIT: usize = 16;
/// Sound needed before the speaker is started, so playback does not begin with
/// a stutter.
const START_AUDIO_MS: usize = 100;
/// A picture this much early is shown now rather than held a whole frame.
const SLACK_US: i64 = 12_000;
const POSITION_EVERY_US: u64 = 250_000;

impl Core {
    pub fn new(rate: u32, channels: usize) -> Self {
        Self {
            rate,
            channels,
            info: None,
            sink: None,
            timeline: AudioTimeline::new(rate, channels),
            clock: MediaClock::new(),
            video: VideoQueue::new(),
            events: EventQueue::new(),
            frame: FrameSlot::new(),
            playing: false,
            output_started: false,
            waiting_announced: false,
            decode_ended: false,
            completed: false,
            failed: false,
            source_seek: None,
            pending_seek: None,
            completed_seek: 0,
            skip_before_us: 0,
            fallback: None,
            shown_since_seek: false,
            shown_size: (0, 0),
            volume: 1.0,
            last_position_us: 0,
            last_position_event_us: 0,
            sink_lost: false,
            peak: 0.0,
            decoded_peak: 0.0,
            pictures_shown: 0,
            pictures_decoded: 0,
            audio_frames_decoded: 0,
        }
    }

    /// A source is open. `sink` is the speaker, or `None` to play without sound
    /// (a file with no sound track, or a computer with no speaker that opened).
    pub fn open(&mut self, info: SourceInfo, sink: Option<Box<dyn AudioSink + Send>>) {
        self.info = Some(info);
        self.sink = if info.has_audio { sink } else { None };
        self.events.push(Event::Ready {
            duration_ms: info.duration_us / 1000,
        });
    }

    pub fn is_open(&self) -> bool {
        self.info.is_some()
    }

    fn has_sink(&self) -> bool {
        self.sink.is_some()
    }

    fn us_to_frames(&self, us: i64) -> i64 {
        self.timeline.micros_to_frames(us)
    }

    pub fn play(&mut self, now_us: u64) {
        if self.info.is_none() || self.failed {
            return;
        }
        if self.completed {
            // Play after the end starts over, as every player does.
            let generation = self.completed_seek;
            self.seek_inner(0, Some(generation), now_us);
        }
        self.playing = true;
    }

    pub fn pause(&mut self, now_us: u64) {
        if self.info.is_none() || !self.playing {
            return;
        }
        let position = self.position_us(now_us);
        self.playing = false;
        if self.output_started {
            self.output_started = false;
            if let Some(sink) = self.sink.as_mut() {
                let _ = sink.stop();
            }
            self.clock.seek(position, now_us);
            self.clock.pause(now_us);
            self.events.push(Event::Paused);
        }
        self.waiting_announced = false;
    }

    pub fn seek(&mut self, us: i64, generation: u64, now_us: u64) {
        self.seek_inner(us, Some(generation), now_us);
    }

    fn seek_inner(&mut self, us: i64, generation: Option<u64>, now_us: u64) {
        let Some(info) = self.info else { return };
        let target = if info.duration_us > 0 {
            us.clamp(0, info.duration_us)
        } else {
            us.max(0)
        };
        self.reset_output();
        let frames = self.us_to_frames(target);
        self.timeline.reset(frames);
        self.clock.seek(target, now_us);
        self.video.clear();
        self.fallback = None;
        self.skip_before_us = target;
        self.shown_since_seek = false;
        self.decode_ended = false;
        self.completed = false;
        self.output_started = false;
        self.waiting_announced = false;
        self.source_seek = Some(target);
        self.last_position_us = target;
        self.pending_seek = generation.map(|g| (g, target));
    }

    /// Stops the speaker and empties its buffer, so nothing from before a jump
    /// is heard after it.
    fn reset_output(&mut self) {
        if let Some(sink) = self.sink.as_mut() {
            let _ = sink.stop();
            let _ = sink.reset();
        }
        self.clock.pause(0);
    }

    pub fn set_volume(&mut self, volume: f32) {
        self.volume = volume.clamp(0.0, 1.0);
    }

    /// Swaps the speaker (another device chosen, or the old one gone) and picks
    /// up where it was.
    pub fn replace_sink(&mut self, sink: Option<Box<dyn AudioSink + Send>>, now_us: u64) {
        let Some(info) = self.info else { return };
        let position = self.position_us(now_us);
        if let Some(old) = self.sink.as_mut() {
            let _ = old.stop();
        }
        self.sink = if info.has_audio { sink } else { None };
        let was_playing = self.playing;
        self.seek_inner(position, None, now_us);
        self.playing = was_playing;
    }

    /// True once after the speaker failed mid-play and the core went on
    /// without it; the owner may try to open the default speaker again.
    pub fn take_sink_lost(&mut self) -> bool {
        std::mem::take(&mut self.sink_lost)
    }

    fn audio_buffered_ms(&self) -> usize {
        self.timeline.buffered_frames() * 1000 / self.rate as usize
    }

    /// Whether the thread that reads the source should read now.
    pub fn wants_read(&self) -> bool {
        let Some(info) = self.info else { return false };
        if self.decode_ended || self.failed {
            return false;
        }
        let audio = self.has_sink() && info.has_audio;
        let video = info.has_video;
        if video && self.video.len() >= VIDEO_LIMIT {
            return false;
        }
        if audio && self.audio_buffered_ms() >= AUDIO_LIMIT_MS {
            return false;
        }
        (video && self.video.len() < VIDEO_TARGET)
            || (audio && self.audio_buffered_ms() < AUDIO_TARGET_MS)
    }

    /// A position the source must be moved to before the next read.
    pub fn take_source_seek(&mut self) -> Option<i64> {
        self.source_seek.take()
    }

    fn confirm_seek(&mut self) {
        if let Some((generation, target)) = self.pending_seek.take() {
            self.completed_seek = generation;
            self.events.push(Event::SeekCompleted {
                generation,
                ms: target / 1000,
            });
        }
    }

    pub fn on_item(&mut self, item: Item) {
        match item {
            Item::Audio { pts_us, samples } => {
                self.confirm_seek();
                let frames = samples.len() / self.channels;
                self.audio_frames_decoded += frames as u64;
                for sample in &samples {
                    self.decoded_peak = self.decoded_peak.max(sample.abs());
                }
                if self.has_sink() {
                    let pts = self.us_to_frames(pts_us);
                    self.timeline.push(pts, &samples);
                }
            }
            Item::Video {
                pts_us,
                width,
                height,
                rgba,
            } => {
                self.confirm_seek();
                self.pictures_decoded += 1;
                let picture = Picture {
                    pts_us,
                    width,
                    height,
                    rgba,
                };
                if pts_us <= self.skip_before_us {
                    // At or before the place that was asked for: the latest such
                    // picture is what is on screen at that moment.
                    self.fallback = Some(picture);
                } else {
                    self.video.push(picture);
                }
            }
            Item::Nothing => {}
            Item::End => {
                self.confirm_seek();
                self.decode_ended = true;
            }
        }
    }

    /// The source failed. Playback stops; the message goes to Dart.
    pub fn on_source_error(&mut self, message: String) {
        self.confirm_seek();
        self.failed = true;
        self.playing = false;
        self.decode_ended = true;
        if self.output_started {
            self.output_started = false;
            if let Some(sink) = self.sink.as_mut() {
                let _ = sink.stop();
            }
        }
        self.events.push(Event::Failed { message });
    }

    fn lose_sink(&mut self, now_us: u64) {
        self.sink = None;
        self.sink_lost = true;
        let position = self.last_position_us;
        self.clock.seek(position, now_us);
        if self.output_started {
            self.clock.start(now_us);
        }
    }

    pub fn position_us(&mut self, now_us: u64) -> i64 {
        let position = if self.sink.is_some() {
            let padding = self.sink.as_mut().map(|sink| sink.padding_frames());
            match padding {
                Some(Ok(padding)) => {
                    let frames = (self.timeline.cursor() - padding as i64).max(0);
                    self.timeline.frames_to_micros(frames)
                }
                _ => {
                    self.lose_sink(now_us);
                    self.clock.position_us(now_us)
                }
            }
        } else {
            self.clock.position_us(now_us)
        };
        self.last_position_us = position;
        position
    }

    /// Feeds the speaker, shows the picture that is due, reports position and
    /// notices the end. Called often: every few milliseconds.
    pub fn service(&mut self, now_us: u64) {
        if self.info.is_none() || self.failed {
            return;
        }
        self.start_output(now_us);
        self.feed_audio(now_us);
        let position = self.position_us(now_us);
        self.present_video(position);
        self.report_position(position, now_us);
        self.check_completed(now_us);
    }

    fn ready_to_start(&self) -> bool {
        if self.decode_ended {
            return true;
        }
        if self.has_sink() {
            self.audio_buffered_ms() >= START_AUDIO_MS
        } else if self.info.is_some_and(|info| info.has_video) {
            !self.video.is_empty()
        } else {
            true
        }
    }

    fn start_output(&mut self, now_us: u64) {
        if !self.playing || self.output_started {
            return;
        }
        if !self.ready_to_start() {
            if !self.waiting_announced {
                self.waiting_announced = true;
                self.events.push(Event::Buffering);
            }
            return;
        }
        if let Some(sink) = self.sink.as_mut() {
            let mut started = true;
            // Real sound only: silence in the first buffer would be heard as a
            // gap, and the timeline would have moved past the sound.
            let want = self.timeline.buffered_frames();
            let room = sink.writable_frames().unwrap_or(0);
            let count = want.min(room);
            if count > 0 {
                let mut out = self.timeline.pull(count);
                scale(&mut out, self.volume, &mut self.peak);
                if sink.write(&out).is_err() {
                    started = false;
                }
            }
            if started && sink.start().is_err() {
                started = false;
            }
            if !started {
                self.lose_sink(now_us);
            }
        }
        self.clock.seek(self.last_position_us, now_us);
        self.clock.start(now_us);
        self.output_started = true;
        self.waiting_announced = false;
        self.events.push(Event::Playing);
    }

    fn feed_audio(&mut self, now_us: u64) {
        if !self.output_started || !self.playing {
            return;
        }
        // Once everything has been decoded, played and shown there is nothing
        // more to feed; the speaker plays out what it holds. While a picture is
        // still waiting its turn the timeline must keep moving, so silence goes.
        if self.decode_ended && self.timeline.buffered_frames() == 0 && self.video.is_empty() {
            return;
        }
        let Some(sink) = self.sink.as_mut() else {
            return;
        };
        match sink.writable_frames() {
            Ok(room) if room >= self.rate as usize / 100 => {
                let mut out = self.timeline.pull(room);
                scale(&mut out, self.volume, &mut self.peak);
                if sink.write(&out).is_err() {
                    self.lose_sink(now_us);
                }
            }
            Ok(_) => {}
            Err(_) => self.lose_sink(now_us),
        }
    }

    fn show(&mut self, picture: Picture) {
        if self.shown_size != (picture.width, picture.height) {
            self.shown_size = (picture.width, picture.height);
            self.events.push(Event::VideoSize {
                width: picture.width,
                height: picture.height,
            });
        }
        self.frame.set(picture.width, picture.height, picture.rgba);
        self.pictures_shown += 1;
        self.shown_since_seek = true;
    }

    fn present_video(&mut self, position_us: i64) {
        if !self.shown_since_seek {
            if let Some(picture) = self.fallback.take() {
                self.show(picture);
                return;
            }
            // Nothing from before the target and not playing yet: show the
            // first picture so a cued video is not a black box.
            if !self.playing && self.fallback.is_none() {
                if let Some(next) = self.video.next_pts_us() {
                    if let Some(picture) = self.video.take_due(next, 0) {
                        self.show(picture);
                    }
                    return;
                }
            }
        }
        if self.playing && self.output_started {
            if let Some(picture) = self.video.take_due(position_us, SLACK_US) {
                self.show(picture);
            }
        }
    }

    fn report_position(&mut self, position_us: i64, now_us: u64) {
        if self.playing
            && self.output_started
            && now_us.saturating_sub(self.last_position_event_us) >= POSITION_EVERY_US
        {
            self.last_position_event_us = now_us;
            self.events.push(Event::Position {
                ms: position_us / 1000,
                seek: self.completed_seek,
            });
        }
    }

    fn check_completed(&mut self, now_us: u64) {
        if self.completed || !self.playing || !self.output_started || !self.decode_ended {
            return;
        }
        if !self.video.is_empty() || self.timeline.buffered_frames() > 0 {
            return;
        }
        if let Some(sink) = self.sink.as_mut() {
            match sink.padding_frames() {
                Ok(0) => {}
                Ok(_) => return,
                Err(_) => {
                    self.lose_sink(now_us);
                }
            }
        }
        self.completed = true;
        self.playing = false;
        self.output_started = false;
        if let Some(sink) = self.sink.as_mut() {
            let _ = sink.stop();
        }
        self.clock.pause(now_us);
        self.events.push(Event::Completed);
    }

    pub fn pop_event(&mut self) -> Option<Event> {
        self.events.pop()
    }

    pub fn frame(&self) -> &FrameSlot {
        &self.frame
    }

    /// Counters for a test run or a diagnostics page, as JSON.
    pub fn stats_json(&mut self, now_us: u64) -> String {
        let position = self.position_us(now_us);
        let peak = self.peak;
        let decoded_peak = self.decoded_peak;
        format!(
            "{{\"positionMs\":{},\"audioPeak\":{},\"decodedPeak\":{},\"picturesDecoded\":{},\"picturesShown\":{},\
             \"picturesDropped\":{},\"audioFramesDecoded\":{},\"underruns\":{},\"speaker\":{},\
             \"playing\":{},\"completed\":{}}}",
            position / 1000,
            peak,
            decoded_peak,
            self.pictures_decoded,
            self.pictures_shown,
            self.video.dropped(),
            self.audio_frames_decoded,
            self.timeline.underruns(),
            self.sink.is_some(),
            self.output_started,
            self.completed,
        )
    }

    pub fn close(&mut self) {
        if let Some(sink) = self.sink.as_mut() {
            let _ = sink.stop();
        }
        let volume = self.volume;
        *self = Core::new(self.rate, self.channels);
        self.volume = volume;
    }
}

/// Applies the volume and notes the loudest sample, which is what a level
/// meter (and the test that sound really reached the speaker) reads.
fn scale(samples: &mut [f32], volume: f32, peak: &mut f32) {
    for sample in samples.iter_mut() {
        *sample *= volume;
        let level = sample.abs();
        if level > *peak {
            *peak = level;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::VecDeque;
    use std::sync::{Arc, Mutex};

    const RATE: u32 = 48_000;
    const CHUNK: usize = 1024; // frames per decoded audio buffer
    const PICTURE_US: i64 = 40_000; // 25 fps

    /// A speaker that plays in the test's time.
    #[derive(Default)]
    struct SpeakerState {
        started: bool,
        queued: usize,
        buffer: usize,
        played: Vec<f32>,
        last_us: u64,
        resets: u32,
        fail: bool,
        starts: u32,
    }

    struct FakeSpeaker(Arc<Mutex<SpeakerState>>);

    impl AudioSink for FakeSpeaker {
        fn writable_frames(&mut self) -> Result<usize, String> {
            let s = self.0.lock().unwrap();
            if s.fail {
                return Err("device invalidated".into());
            }
            Ok(s.buffer - s.queued)
        }
        fn padding_frames(&mut self) -> Result<usize, String> {
            let s = self.0.lock().unwrap();
            if s.fail {
                return Err("device invalidated".into());
            }
            Ok(s.queued)
        }
        fn write(&mut self, samples: &[f32]) -> Result<(), String> {
            let mut s = self.0.lock().unwrap();
            s.queued += samples.len() / 2;
            s.played.extend_from_slice(samples);
            Ok(())
        }
        fn start(&mut self) -> Result<(), String> {
            let mut s = self.0.lock().unwrap();
            s.started = true;
            s.starts += 1;
            Ok(())
        }
        fn stop(&mut self) -> Result<(), String> {
            self.0.lock().unwrap().started = false;
            Ok(())
        }
        fn reset(&mut self) -> Result<(), String> {
            let mut s = self.0.lock().unwrap();
            s.queued = 0;
            s.resets += 1;
            Ok(())
        }
    }

    /// A source of `total_ms` of 25 fps pictures (the value of picture n is n)
    /// and constant 0.5 sound, from `from_us`.
    fn script(from_us: i64, total_ms: i64, video: bool, audio: bool) -> VecDeque<Item> {
        let mut items: Vec<(i64, Item)> = Vec::new();
        if video {
            let mut n = (from_us / PICTURE_US).max(0);
            // A real source lands on a key frame at or before the target.
            n = (n - 5).max(0);
            while n * PICTURE_US < total_ms * 1000 {
                items.push((
                    n * PICTURE_US,
                    Item::Video {
                        pts_us: n * PICTURE_US,
                        width: 1,
                        height: 1,
                        rgba: vec![(n % 256) as u8, 0, 0, 255],
                    },
                ));
                n += 1;
            }
        }
        if audio {
            let mut frame = (from_us * RATE as i64 / 1_000_000 / CHUNK as i64) * CHUNK as i64;
            while frame * 1_000_000 / (RATE as i64) < total_ms * 1000 {
                items.push((
                    frame * 1_000_000 / RATE as i64,
                    Item::Audio {
                        pts_us: frame * 1_000_000 / RATE as i64,
                        samples: vec![0.5; CHUNK * 2],
                    },
                ));
                frame += CHUNK as i64;
            }
        }
        items.sort_by_key(|(pts, _)| *pts);
        items.into_iter().map(|(_, item)| item).collect()
    }

    struct Rig {
        core: Core,
        source: VecDeque<Item>,
        speaker: Arc<Mutex<SpeakerState>>,
        now: u64,
        total_ms: i64,
        video: bool,
        audio: bool,
        /// While set, the source delivers nothing (a stalled network).
        stalled: bool,
    }

    impl Rig {
        fn new(total_ms: i64, video: bool, audio: bool) -> Self {
            let speaker = Arc::new(Mutex::new(SpeakerState {
                buffer: 9600,
                ..Default::default()
            }));
            let mut core = Core::new(RATE, 2);
            let sink: Option<Box<dyn AudioSink + Send>> = if audio {
                Some(Box::new(FakeSpeaker(speaker.clone())))
            } else {
                None
            };
            core.open(
                SourceInfo {
                    duration_us: total_ms * 1000,
                    has_audio: audio,
                    has_video: video,
                },
                sink,
            );
            Self {
                core,
                source: script(0, total_ms, video, audio),
                speaker,
                now: 1_000_000,
                total_ms,
                video,
                audio,
                stalled: false,
            }
        }

        /// Advances virtual time by `ms`, in 5 ms ticks.
        fn run(&mut self, ms: u64) {
            for _ in 0..(ms / 5) {
                self.now += 5_000;
                {
                    let mut s = self.speaker.lock().unwrap();
                    if s.started {
                        let due = ((self.now - s.last_us) * RATE as u64 / 1_000_000) as usize;
                        let used = due.min(s.queued);
                        s.queued -= used;
                    }
                    s.last_us = self.now;
                }
                if let Some(us) = self.core.take_source_seek() {
                    self.source = script(us, self.total_ms, self.video, self.audio);
                }
                let mut reads = 0;
                while !self.stalled && self.core.wants_read() && reads < 8 {
                    let item = self.source.pop_front().unwrap_or(Item::End);
                    self.core.on_item(item);
                    reads += 1;
                }
                self.core.service(self.now);
            }
        }

        fn events(&mut self) -> Vec<Event> {
            std::iter::from_fn(|| self.core.pop_event()).collect()
        }

        fn position_ms(&mut self) -> i64 {
            self.core.position_us(self.now) / 1000
        }

        fn shown_picture(&self) -> Option<u8> {
            self.core
                .frame()
                .newer_than(0)
                .map(|(_, _, _, rgba)| rgba[0])
        }
    }

    fn kinds(events: &[Event]) -> Vec<&'static str> {
        events
            .iter()
            .map(|event| match event {
                Event::Ready { .. } => "ready",
                Event::Playing => "playing",
                Event::Paused => "paused",
                Event::Buffering => "buffering",
                Event::Position { .. } => "position",
                Event::SeekCompleted { .. } => "seeked",
                Event::Completed => "completed",
                Event::Failed { .. } => "failed",
                Event::VideoSize { .. } => "size",
            })
            .collect()
    }

    #[test]
    fn opening_reports_ready_with_the_duration_and_starts_paused() {
        let mut rig = Rig::new(5_000, true, true);
        assert_eq!(rig.events(), vec![Event::Ready { duration_ms: 5_000 }]);
        rig.run(200);
        assert_eq!(rig.position_ms(), 0, "nothing plays until asked");
        assert!(!rig.speaker.lock().unwrap().started);
    }

    #[test]
    fn a_paused_player_decodes_ahead_and_shows_its_first_picture() {
        let mut rig = Rig::new(5_000, true, true);
        rig.run(100);
        assert_eq!(
            rig.shown_picture(),
            Some(0),
            "a cued video is not a black box"
        );
    }

    #[test]
    fn position_follows_the_speaker_not_the_wall_clock() {
        let mut rig = Rig::new(10_000, true, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(1_000);
        let position = rig.position_ms();
        assert!(
            (970..=1010).contains(&position),
            "position was {position} ms"
        );
    }

    #[test]
    fn the_speaker_gets_the_sound_once_and_in_order() {
        let mut rig = Rig::new(10_000, true, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(1_000);
        let s = rig.speaker.lock().unwrap();
        assert!(s.starts >= 1);
        assert!(
            s.played.len() > 48_000 * 2,
            "about a second and the buffer was written"
        );
        assert!(
            s.played.iter().all(|v| *v == 0.5),
            "no silence inserted into a steady stream"
        );
    }

    #[test]
    fn pictures_appear_when_their_time_comes() {
        let mut rig = Rig::new(10_000, true, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(1_000);
        let picture = rig.shown_picture().unwrap() as i64;
        // 1 s at 25 fps is picture 25; the speaker's own buffer adds a little.
        assert!((23..=26).contains(&picture), "picture {picture} on screen");
    }

    #[test]
    fn the_size_is_reported_once_when_the_first_picture_shows() {
        let mut rig = Rig::new(10_000, true, true);
        rig.run(300);
        let sizes = rig
            .events()
            .into_iter()
            .filter(|e| matches!(e, Event::VideoSize { .. }))
            .count();
        assert_eq!(sizes, 1);
    }

    #[test]
    fn playing_says_so_only_once_the_speaker_is_running() {
        let mut rig = Rig::new(10_000, true, true);
        rig.run(100);
        rig.events();
        rig.core.play(rig.now);
        rig.run(50);
        assert!(kinds(&rig.events()).contains(&"playing"));
        assert!(rig.speaker.lock().unwrap().started);
    }

    #[test]
    fn pausing_stops_the_speaker_and_holds_the_position() {
        let mut rig = Rig::new(10_000, true, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(500);
        rig.core.pause(rig.now);
        let held = rig.position_ms();
        rig.run(700);
        assert_eq!(rig.position_ms(), held);
        assert!(!rig.speaker.lock().unwrap().started);
        assert!(kinds(&rig.events()).contains(&"paused"));
    }

    #[test]
    fn resuming_continues_from_where_it_stopped() {
        let mut rig = Rig::new(10_000, true, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(500);
        rig.core.pause(rig.now);
        let held = rig.position_ms();
        rig.run(400);
        rig.core.play(rig.now);
        rig.run(500);
        let position = rig.position_ms();
        assert!(
            (held + 470..=held + 510).contains(&position),
            "held {held}, now {position}"
        );
    }

    #[test]
    fn a_seek_while_playing_lands_on_the_target_and_says_so_once() {
        let mut rig = Rig::new(20_000, true, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(300);
        rig.events();
        rig.core.seek(5_000_000, 7, rig.now);
        rig.run(400);
        let events = rig.events();
        let seeks: Vec<_> = events
            .iter()
            .filter(|e| matches!(e, Event::SeekCompleted { .. }))
            .collect();
        assert_eq!(
            seeks,
            vec![&Event::SeekCompleted {
                generation: 7,
                ms: 5_000
            }]
        );
        let position = rig.position_ms();
        assert!(
            (5_100..=5_400).contains(&position),
            "position was {position} ms"
        );
        let picture = rig.shown_picture().unwrap() as i64;
        // Picture 125 is the one at 5.000 s; 5.3 s is picture 132.
        assert!((125..=135).contains(&picture), "picture {picture}");
    }

    #[test]
    fn positions_after_a_seek_carry_its_generation() {
        let mut rig = Rig::new(20_000, true, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(100);
        rig.core.seek(2_000_000, 3, rig.now);
        rig.run(600);
        let last_position = rig
            .events()
            .into_iter()
            .filter_map(|e| match e {
                Event::Position { seek, .. } => Some(seek),
                _ => None,
            })
            .last();
        assert_eq!(last_position, Some(3));
    }

    #[test]
    fn a_seek_flushes_what_the_speaker_still_held() {
        let mut rig = Rig::new(20_000, true, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(300);
        rig.core.seek(8_000_000, 1, rig.now);
        assert!(
            rig.speaker.lock().unwrap().resets >= 1,
            "old sound must not play after the jump"
        );
    }

    #[test]
    fn a_seek_while_paused_shows_the_picture_at_the_target() {
        let mut rig = Rig::new(20_000, true, true);
        rig.run(100);
        rig.core.seek(2_000_000, 2, rig.now);
        rig.run(200);
        let picture = rig.shown_picture().unwrap() as i64;
        assert_eq!(picture, 50, "the picture that is on screen at 2.000 s");
        assert_eq!(rig.position_ms(), 2_000);
        assert!(!rig.speaker.lock().unwrap().started);
    }

    #[test]
    fn the_end_is_reported_once_after_the_last_sound_has_played() {
        let mut rig = Rig::new(1_000, true, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.events();
        rig.run(2_500);
        let events = rig.events();
        let completed = events.iter().filter(|e| **e == Event::Completed).count();
        assert_eq!(completed, 1);
        let after: Vec<_> = events
            .iter()
            .skip_while(|e| **e != Event::Completed)
            .skip(1)
            .collect();
        assert!(
            after.is_empty(),
            "nothing is reported after the end: {after:?}"
        );
    }

    #[test]
    fn the_end_is_not_reported_while_sound_is_still_in_the_speaker() {
        let mut rig = Rig::new(1_000, false, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(900);
        let early = rig.events().iter().any(|e| *e == Event::Completed);
        assert!(!early, "still 100 ms to play");
    }

    #[test]
    fn a_video_with_no_sound_runs_on_the_wall_clock() {
        let mut rig = Rig::new(10_000, true, false);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(1_000);
        let position = rig.position_ms();
        assert!(
            (990..=1010).contains(&position),
            "position was {position} ms"
        );
        let picture = rig.shown_picture().unwrap() as i64;
        assert!((24..=26).contains(&picture), "picture {picture}");
    }

    #[test]
    fn a_stalled_source_plays_silence_and_stays_in_time() {
        let mut rig = Rig::new(10_000, true, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(200);
        rig.stalled = true;
        rig.run(1_500); // more than the buffer holds
        let position = rig.position_ms();
        assert!(
            (1_650..=1_750).contains(&position),
            "time kept passing: {position} ms"
        );
        rig.stalled = false;
        rig.run(500);
        let mut stats = rig.core.stats_json(rig.now);
        stats.push(' ');
        assert!(!stats.contains("\"underruns\":0"), "{stats}");
        let position = rig.position_ms();
        assert!((2_150..=2_250).contains(&position), "{position}");
    }

    #[test]
    fn a_speaker_that_fails_mid_play_is_replaced_by_the_clock() {
        let mut rig = Rig::new(10_000, true, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(500);
        rig.speaker.lock().unwrap().fail = true;
        rig.run(500);
        assert!(rig.core.take_sink_lost());
        assert!(!rig.core.take_sink_lost(), "reported once");
        let position = rig.position_ms();
        assert!(
            (960..=1_060).contains(&position),
            "playback went on: {position} ms"
        );
    }

    #[test]
    fn volume_scales_what_the_speaker_gets() {
        let mut rig = Rig::new(10_000, false, true);
        rig.run(100);
        rig.core.set_volume(0.5);
        rig.core.play(rig.now);
        rig.run(300);
        let s = rig.speaker.lock().unwrap();
        assert!(s.played.iter().all(|v| (*v - 0.25).abs() < 1e-6));
    }

    #[test]
    fn a_source_error_is_reported_and_stops_playback() {
        let mut rig = Rig::new(10_000, true, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(100);
        rig.events();
        rig.core.on_source_error("the network went away".into());
        rig.run(100);
        let events = rig.events();
        assert!(events.contains(&Event::Failed {
            message: "the network went away".into()
        }));
        assert!(!rig.speaker.lock().unwrap().started);
        assert!(!rig.core.wants_read());
    }

    #[test]
    fn replacing_the_speaker_goes_back_to_where_playback_was() {
        let mut rig = Rig::new(20_000, true, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(1_000);
        let before = rig.position_ms();
        let fresh = Arc::new(Mutex::new(SpeakerState {
            buffer: 9600,
            ..Default::default()
        }));
        rig.core
            .replace_sink(Some(Box::new(FakeSpeaker(fresh.clone()))), rig.now);
        rig.speaker = fresh;
        rig.run(300);
        let after = rig.position_ms();
        assert!(
            (before + 250..=before + 330).contains(&after),
            "{before} then {after}"
        );
        assert!(rig.speaker.lock().unwrap().started);
    }

    #[test]
    fn counters_say_what_was_decoded_shown_and_heard() {
        let mut rig = Rig::new(10_000, true, true);
        rig.run(100);
        rig.core.play(rig.now);
        rig.run(1_000);
        let stats = rig.core.stats_json(rig.now);
        assert!(stats.contains("\"audioPeak\":0.5"), "{stats}");
        assert!(stats.contains("\"picturesShown\":"), "{stats}");
        assert!(stats.contains("\"speaker\":true"), "{stats}");
    }
}
