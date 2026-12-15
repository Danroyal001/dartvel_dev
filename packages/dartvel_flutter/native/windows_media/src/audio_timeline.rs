//! Decoded audio laid on the media timeline, so what the device plays is, frame
//! for frame, what the clock says.
//!
//! The device is fed from here in fixed-size gulps. Whatever the decoder has
//! not delivered by then is played as silence and still counts as time passed,
//! so the picture, which follows the same timeline, never waits on a stalled
//! network and never drifts from the sound after one. Audio that arrives late
//! is skipped rather than played behind its picture.

use std::collections::VecDeque;

#[derive(Debug)]
pub struct AudioTimeline {
    channels: usize,
    rate: u32,
    /// The media frame the next output frame is.
    cursor: i64,
    /// The media frame of the first queued frame.
    queue_start: i64,
    queue: VecDeque<f32>,
    underruns: u64,
}

impl AudioTimeline {
    pub fn new(rate: u32, channels: usize) -> Self {
        Self {
            channels,
            rate,
            cursor: 0,
            queue_start: 0,
            queue: VecDeque::new(),
            underruns: 0,
        }
    }

    /// Starts again at `frame` (a seek): everything queued is from the wrong
    /// place.
    pub fn reset(&mut self, frame: i64) {
        self.queue.clear();
        self.cursor = frame;
        self.queue_start = frame;
    }

    /// Where the next output frame is, in frames.
    pub fn cursor(&self) -> i64 {
        self.cursor
    }

    /// Queued frames the cursor has not reached.
    pub fn buffered_frames(&self) -> usize {
        self.queue.len() / self.channels
    }

    /// How many times the device was fed silence because nothing was queued.
    pub fn underruns(&self) -> u64 {
        self.underruns
    }

    /// Adds decoded interleaved samples that start at media frame `pts`.
    pub fn push(&mut self, pts: i64, samples: &[f32]) {
        let channels = self.channels;
        let mut samples = samples;
        let mut pts = pts;
        if self.queue.is_empty() {
            self.queue_start = pts;
        } else {
            let end = self.queue_start + (self.queue.len() / channels) as i64;
            // Timestamps are in 100 ns units, so consecutive buffers differ by a
            // few frames of rounding; a couple of milliseconds is jitter, more is
            // a real gap or overlap.
            let tolerance = (self.rate / 500) as i64;
            if pts > end + tolerance {
                self.queue
                    .extend(std::iter::repeat(0.0).take((pts - end) as usize * channels));
            } else if pts < end - tolerance {
                let overlap = ((end - pts) as usize * channels).min(samples.len());
                samples = &samples[overlap..];
                pts = end;
            }
        }
        let _ = pts;
        self.queue.extend(samples.iter().copied());
    }

    /// The next `frames` output frames, interleaved, silence where there is
    /// nothing to play. The cursor moves by `frames` however many were real.
    pub fn pull(&mut self, frames: usize) -> Vec<f32> {
        let channels = self.channels;
        // Audio from before the cursor is over: skip it.
        if !self.queue.is_empty() && self.queue_start < self.cursor {
            let late = ((self.cursor - self.queue_start) as usize * channels).min(self.queue.len());
            self.queue.drain(..late);
            self.queue_start += (late / channels) as i64;
        }
        let mut out = Vec::with_capacity(frames * channels);
        let mut remaining = frames;
        if !self.queue.is_empty() && self.queue_start > self.cursor {
            let silent = ((self.queue_start - self.cursor) as usize).min(remaining);
            out.extend(std::iter::repeat(0.0).take(silent * channels));
            remaining -= silent;
        }
        if remaining > 0 && !self.queue.is_empty() {
            let real = (self.queue.len() / channels).min(remaining);
            out.extend(self.queue.drain(..real * channels));
            self.queue_start += real as i64;
            remaining -= real;
        }
        if remaining > 0 {
            out.extend(std::iter::repeat(0.0).take(remaining * channels));
            self.underruns += 1;
        }
        self.cursor += frames as i64;
        if self.queue.is_empty() {
            self.queue_start = self.cursor;
        }
        out
    }

    pub fn frames_to_micros(&self, frames: i64) -> i64 {
        frames * 1_000_000 / self.rate as i64
    }

    pub fn micros_to_frames(&self, micros: i64) -> i64 {
        micros * self.rate as i64 / 1_000_000
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Stereo frames whose left and right are both `value`.
    fn tone(frames: usize, value: f32) -> Vec<f32> {
        vec![value; frames * 2]
    }

    #[test]
    fn contiguous_audio_plays_in_order() {
        let mut line = AudioTimeline::new(48_000, 2);
        line.push(0, &tone(100, 0.5));
        line.push(100, &tone(100, 0.25));
        let out = line.pull(150);
        assert_eq!(out.len(), 300);
        assert!(out[..200].iter().all(|s| *s == 0.5));
        assert!(out[200..].iter().all(|s| *s == 0.25));
        assert_eq!(line.cursor(), 150);
        assert_eq!(line.buffered_frames(), 50);
        assert_eq!(line.underruns(), 0);
    }

    #[test]
    fn nothing_queued_plays_silence_and_time_still_passes() {
        let mut line = AudioTimeline::new(48_000, 2);
        let out = line.pull(64);
        assert!(out.iter().all(|s| *s == 0.0));
        assert_eq!(out.len(), 128);
        assert_eq!(line.cursor(), 64);
        assert_eq!(line.underruns(), 1);
    }

    #[test]
    fn audio_that_comes_after_a_stall_lands_where_its_time_says_not_where_it_arrived() {
        let mut line = AudioTimeline::new(48_000, 2);
        let _silence = line.pull(100); // stalled for 100 frames
        line.push(100, &tone(50, 0.5)); // the decoder catches up, on time
        let out = line.pull(50);
        assert!(out.iter().all(|s| *s == 0.5), "plays at once, in place");
    }

    #[test]
    fn late_audio_is_skipped_so_it_does_not_play_behind_its_picture() {
        let mut line = AudioTimeline::new(48_000, 2);
        let _ = line.pull(100);
        // Frames 50..150 arrive when the clock is already at 100: the first 50
        // are over and are dropped, the last 50 play.
        let mut samples = tone(50, 0.1);
        samples.extend(tone(50, 0.9));
        line.push(50, &samples);
        let out = line.pull(50);
        assert!(out.iter().all(|s| *s == 0.9), "got {:?}", &out[..4]);
        assert_eq!(line.cursor(), 150);
    }

    #[test]
    fn a_gap_in_the_stream_is_silence_not_a_shift() {
        let mut line = AudioTimeline::new(48_000, 2);
        line.push(0, &tone(1000, 0.5));
        line.push(3000, &tone(1000, 0.5)); // frames 1000..3000 never came
        let out = line.pull(4000);
        assert!(out[..2000].iter().all(|s| *s == 0.5));
        assert!(
            out[2000..6000].iter().all(|s| *s == 0.0),
            "the gap is silent"
        );
        assert!(out[6000..].iter().all(|s| *s == 0.5));
    }

    #[test]
    fn overlapping_audio_is_not_played_twice() {
        let mut line = AudioTimeline::new(48_000, 2);
        line.push(0, &tone(1000, 0.5));
        let mut next = tone(500, 0.1); // frames 500..1000 again
        next.extend(tone(1000, 0.7)); // then 1000..2000
        line.push(500, &next);
        let out = line.pull(2000);
        assert_eq!(out.len(), 4000);
        assert!(out[..2000].iter().all(|s| *s == 0.5));
        assert!(out[2000..].iter().all(|s| *s == 0.7));
    }

    #[test]
    fn a_seek_throws_away_what_was_queued_and_moves_the_cursor() {
        let mut line = AudioTimeline::new(48_000, 2);
        line.push(0, &tone(100, 0.5));
        line.reset(48_000);
        assert_eq!(line.cursor(), 48_000);
        assert_eq!(line.buffered_frames(), 0);
        line.push(48_000, &tone(10, 0.3));
        let out = line.pull(10);
        assert!(out.iter().all(|s| *s == 0.3));
    }

    #[test]
    fn microsecond_conversion_round_trips_at_whole_frames() {
        let line = AudioTimeline::new(48_000, 2);
        assert_eq!(line.micros_to_frames(1_000_000), 48_000);
        assert_eq!(line.frames_to_micros(48_000), 1_000_000);
        assert_eq!(
            line.frames_to_micros(line.micros_to_frames(2_500_000)),
            2_500_000
        );
    }
}
