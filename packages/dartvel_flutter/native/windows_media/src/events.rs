//! What the player tells Dart, one JSON object per event, read by polling.
//!
//! A callback from a Media Foundation or audio thread cannot enter Dart, so
//! events wait here and Dart collects them on its own timer.

use std::collections::VecDeque;

/// JSON string escaping: quotes, backslashes and control characters.
pub fn json_string(text: &str) -> String {
    let mut out = String::with_capacity(text.len() + 2);
    out.push('"');
    for c in text.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{:04x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

#[derive(Debug, Clone, PartialEq)]
pub enum Event {
    Ready { duration_ms: i64 },
    Playing,
    Paused,
    Buffering,
    Position { ms: i64, seek: u64 },
    SeekCompleted { generation: u64, ms: i64 },
    Completed,
    Failed { message: String },
    VideoSize { width: u32, height: u32 },
}

impl Event {
    pub fn to_json(&self) -> String {
        match self {
            Event::Ready { duration_ms } => format!(r#"{{"e":"ready","duration":{duration_ms}}}"#),
            Event::Playing => r#"{"e":"playing"}"#.to_string(),
            Event::Paused => r#"{"e":"paused"}"#.to_string(),
            Event::Buffering => r#"{"e":"buffering"}"#.to_string(),
            Event::Position { ms, seek } => {
                format!(r#"{{"e":"position","ms":{ms},"seek":{seek}}}"#)
            }
            Event::SeekCompleted { generation, ms } => {
                format!(r#"{{"e":"seeked","generation":{generation},"ms":{ms}}}"#)
            }
            Event::Completed => r#"{"e":"completed"}"#.to_string(),
            Event::Failed { message } => {
                format!(r#"{{"e":"failed","message":{}}}"#, json_string(message))
            }
            Event::VideoSize { width, height } => {
                format!(r#"{{"e":"size","width":{width},"height":{height}}}"#)
            }
        }
    }
}

/// Events waiting for Dart. A position report that Dart has not collected is
/// replaced by the next one rather than queued behind it: only the latest
/// matters, and a Dart isolate that stops polling must not make this grow
/// without end.
#[derive(Debug, Default)]
pub struct EventQueue {
    events: VecDeque<Event>,
}

const LIMIT: usize = 512;

impl EventQueue {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn push(&mut self, event: Event) {
        if matches!(event, Event::Position { .. })
            && matches!(self.events.back(), Some(Event::Position { .. }))
        {
            self.events.pop_back();
        }
        self.events.push_back(event);
        while self.events.len() > LIMIT {
            self.events.pop_front();
        }
    }

    pub fn pop(&mut self) -> Option<Event> {
        self.events.pop_front()
    }

    pub fn len(&self) -> usize {
        self.events.len()
    }

    pub fn is_empty(&self) -> bool {
        self.events.is_empty()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn strings_are_escaped_for_json() {
        assert_eq!(json_string("a\"b\\c"), "\"a\\\"b\\\\c\"");
        assert_eq!(json_string("line\nbreak\ttab"), "\"line\\nbreak\\ttab\"");
        assert_eq!(json_string("\u{1}"), "\"\\u0001\"");
        assert_eq!(json_string("héllo"), "\"héllo\"");
    }

    #[test]
    fn each_event_names_itself_and_carries_its_numbers() {
        assert_eq!(
            Event::Ready { duration_ms: 1500 }.to_json(),
            r#"{"e":"ready","duration":1500}"#
        );
        assert_eq!(Event::Playing.to_json(), r#"{"e":"playing"}"#);
        assert_eq!(Event::Paused.to_json(), r#"{"e":"paused"}"#);
        assert_eq!(Event::Buffering.to_json(), r#"{"e":"buffering"}"#);
        assert_eq!(
            Event::Position { ms: 40, seek: 2 }.to_json(),
            r#"{"e":"position","ms":40,"seek":2}"#
        );
        assert_eq!(
            Event::SeekCompleted {
                generation: 3,
                ms: 900
            }
            .to_json(),
            r#"{"e":"seeked","generation":3,"ms":900}"#
        );
        assert_eq!(Event::Completed.to_json(), r#"{"e":"completed"}"#);
        assert_eq!(
            Event::Failed {
                message: "no \"codec\"".into()
            }
            .to_json(),
            r#"{"e":"failed","message":"no \"codec\""}"#
        );
        assert_eq!(
            Event::VideoSize {
                width: 1920,
                height: 1080
            }
            .to_json(),
            r#"{"e":"size","width":1920,"height":1080}"#
        );
    }

    #[test]
    fn events_come_out_in_the_order_they_went_in() {
        let mut queue = EventQueue::new();
        queue.push(Event::Playing);
        queue.push(Event::Paused);
        assert_eq!(queue.pop(), Some(Event::Playing));
        assert_eq!(queue.pop(), Some(Event::Paused));
        assert_eq!(queue.pop(), None);
    }

    #[test]
    fn an_uncollected_position_is_replaced_by_the_next_one() {
        let mut queue = EventQueue::new();
        queue.push(Event::Position { ms: 100, seek: 0 });
        queue.push(Event::Position { ms: 350, seek: 0 });
        assert_eq!(queue.len(), 1);
        assert_eq!(queue.pop(), Some(Event::Position { ms: 350, seek: 0 }));
    }

    #[test]
    fn a_position_never_jumps_ahead_of_an_event_that_happened_before_it() {
        let mut queue = EventQueue::new();
        queue.push(Event::Position { ms: 100, seek: 0 });
        queue.push(Event::Paused);
        queue.push(Event::Position { ms: 120, seek: 0 });
        // The paused sits between the two reports, so both are kept in order.
        assert_eq!(queue.len(), 3);
        assert_eq!(queue.pop(), Some(Event::Position { ms: 100, seek: 0 }));
        assert_eq!(queue.pop(), Some(Event::Paused));
    }

    #[test]
    fn a_queue_nobody_collects_stays_bounded_and_keeps_the_newest() {
        let mut queue = EventQueue::new();
        for n in 0..2000 {
            queue.push(Event::Buffering);
            queue.push(Event::SeekCompleted {
                generation: n,
                ms: 0,
            });
        }
        assert!(queue.len() <= 512);
        // The newest survived.
        let mut last = None;
        while let Some(event) = queue.pop() {
            last = Some(event);
        }
        assert_eq!(
            last,
            Some(Event::SeekCompleted {
                generation: 1999,
                ms: 0
            })
        );
    }
}
