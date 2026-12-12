//! Decoded pictures waiting for their time.

use std::collections::VecDeque;

#[derive(Debug, PartialEq)]
pub struct Picture {
    pub pts_us: i64,
    pub width: u32,
    pub height: u32,
    pub rgba: Vec<u8>,
}

#[derive(Debug, Default)]
pub struct VideoQueue {
    pictures: VecDeque<Picture>,
    dropped: u64,
}

impl VideoQueue {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn push(&mut self, picture: Picture) {
        self.pictures.push_back(picture);
    }

    pub fn len(&self) -> usize {
        self.pictures.len()
    }

    pub fn is_empty(&self) -> bool {
        self.pictures.is_empty()
    }

    /// Pictures skipped because the clock had already passed the next one.
    pub fn dropped(&self) -> u64 {
        self.dropped
    }

    pub fn clear(&mut self) {
        self.pictures.clear();
    }

    /// The picture that should be on screen at `clock_us`: the latest one whose
    /// time has come (within `slack_us`, so a picture a hair early is not held
    /// back a whole frame). Every older one is dropped, never shown late.
    /// `None` when the next picture is still in the future.
    pub fn take_due(&mut self, clock_us: i64, slack_us: i64) -> Option<Picture> {
        let mut due = None;
        while let Some(next) = self.pictures.front() {
            if next.pts_us > clock_us + slack_us {
                break;
            }
            if due.is_some() {
                self.dropped += 1;
            }
            due = self.pictures.pop_front();
        }
        due
    }

    /// The time of the next picture, if any.
    pub fn next_pts_us(&self) -> Option<i64> {
        self.pictures.front().map(|p| p.pts_us)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn picture(pts_us: i64) -> Picture {
        Picture {
            pts_us,
            width: 1,
            height: 1,
            rgba: vec![pts_us as u8, 0, 0, 255],
        }
    }

    #[test]
    fn nothing_is_shown_before_its_time() {
        let mut queue = VideoQueue::new();
        queue.push(picture(100_000));
        assert!(queue.take_due(50_000, 0).is_none());
        assert_eq!(queue.len(), 1, "kept for later");
    }

    #[test]
    fn the_picture_whose_time_has_come_is_taken() {
        let mut queue = VideoQueue::new();
        queue.push(picture(100_000));
        assert_eq!(queue.take_due(100_000, 0).unwrap().pts_us, 100_000);
        assert!(queue.is_empty());
    }

    #[test]
    fn slack_lets_a_slightly_early_picture_through() {
        let mut queue = VideoQueue::new();
        queue.push(picture(100_000));
        assert!(queue.take_due(95_000, 10_000).is_some());
    }

    #[test]
    fn when_the_machine_is_behind_only_the_newest_due_picture_is_shown() {
        let mut queue = VideoQueue::new();
        for n in 1..=5 {
            queue.push(picture(n * 40_000));
        }
        let shown = queue.take_due(170_000, 0).unwrap();
        assert_eq!(shown.pts_us, 160_000, "the latest that is due");
        assert_eq!(queue.dropped(), 3, "40, 80 and 120 were never shown");
        assert_eq!(queue.next_pts_us(), Some(200_000));
    }

    #[test]
    fn taking_from_an_empty_queue_is_none() {
        assert!(VideoQueue::new().take_due(1_000_000, 0).is_none());
    }
}
