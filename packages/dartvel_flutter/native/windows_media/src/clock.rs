//! The media clock for a player with no audio device to follow (a video on a
//! projector computer with no sound, or a muted device that could not open):
//! media time advances with the wall clock while playing and holds while
//! paused.

#[derive(Debug, Default)]
pub struct MediaClock {
    base_media_us: i64,
    started_at_us: Option<u64>,
}

impl MediaClock {
    pub fn new() -> Self {
        Self::default()
    }

    /// Runs from the current position. `now_us` is any monotonic microsecond
    /// reading; it is passed in so the clock can be tested without waiting.
    pub fn start(&mut self, now_us: u64) {
        if self.started_at_us.is_none() {
            self.started_at_us = Some(now_us);
        }
    }

    pub fn pause(&mut self, now_us: u64) {
        self.base_media_us = self.position_us(now_us);
        self.started_at_us = None;
    }

    /// Jumps to `media_us`, keeping the running or paused state.
    pub fn seek(&mut self, media_us: i64, now_us: u64) {
        self.base_media_us = media_us;
        if self.started_at_us.is_some() {
            self.started_at_us = Some(now_us);
        }
    }

    pub fn is_running(&self) -> bool {
        self.started_at_us.is_some()
    }

    pub fn position_us(&self, now_us: u64) -> i64 {
        match self.started_at_us {
            Some(started) => self.base_media_us + now_us.saturating_sub(started) as i64,
            None => self.base_media_us,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_new_clock_is_paused_at_zero() {
        let clock = MediaClock::new();
        assert!(!clock.is_running());
        assert_eq!(clock.position_us(5_000_000), 0);
    }

    #[test]
    fn it_runs_in_step_with_the_wall_clock() {
        let mut clock = MediaClock::new();
        clock.start(1_000);
        assert_eq!(clock.position_us(1_000), 0);
        assert_eq!(clock.position_us(251_000), 250_000);
    }

    #[test]
    fn pausing_holds_the_position_and_resuming_continues_from_it() {
        let mut clock = MediaClock::new();
        clock.start(0);
        clock.pause(400_000);
        assert_eq!(clock.position_us(9_000_000), 400_000, "held while paused");
        clock.start(10_000_000);
        assert_eq!(clock.position_us(10_100_000), 500_000);
    }

    #[test]
    fn seeking_while_running_keeps_running_from_the_new_place() {
        let mut clock = MediaClock::new();
        clock.start(0);
        clock.seek(60_000_000, 1_000_000);
        assert!(clock.is_running());
        assert_eq!(clock.position_us(1_500_000), 60_500_000);
    }

    #[test]
    fn seeking_while_paused_stays_paused() {
        let mut clock = MediaClock::new();
        clock.seek(7_000_000, 100);
        assert!(!clock.is_running());
        assert_eq!(clock.position_us(999_999), 7_000_000);
    }

    #[test]
    fn starting_twice_does_not_restart_the_run() {
        let mut clock = MediaClock::new();
        clock.start(0);
        clock.start(300_000);
        assert_eq!(clock.position_us(500_000), 500_000);
    }
}
