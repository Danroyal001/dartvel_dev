//! Pictures: Media Foundation hands over BGRA ("RGB32") rows, Flutter wants
//! RGBA rows with no padding, top row first.

/// Copies a `width` x `height` picture whose rows are `pitch` bytes apart into
/// tightly packed RGBA with opaque alpha.
///
/// `scanline0` points at the TOP row of the picture. A negative `pitch` means
/// the picture is stored bottom-up in memory (the usual state of an RGB32
/// buffer from Media Foundation), so each next row is found by going BACKWARD;
/// that is exactly the contract of `IMF2DBuffer::Lock2D`, and why the caller
/// never has to know which way the picture is stored.
///
/// # Safety
/// For every row `y` in `0..height`, `scanline0.offset(y * pitch)` must point
/// at `width * 4` readable bytes.
pub unsafe fn bgrx_rows_to_rgba(
    scanline0: *const u8,
    pitch: isize,
    width: usize,
    height: usize,
) -> Vec<u8> {
    let mut rgba = Vec::with_capacity(width * height * 4);
    for row in 0..height {
        let line = scanline0.offset(row as isize * pitch);
        let line = std::slice::from_raw_parts(line, width * 4);
        for pixel in line.chunks_exact(4) {
            rgba.extend_from_slice(&[pixel[2], pixel[1], pixel[0], 255]);
        }
    }
    rgba
}

/// The newest picture, for Dart to copy out when it has changed.
#[derive(Default)]
pub struct FrameSlot {
    serial: u64,
    width: u32,
    height: u32,
    rgba: Vec<u8>,
}

impl FrameSlot {
    pub fn new() -> Self {
        Self::default()
    }

    /// Replaces the picture. The serial changes on every call, so Dart can tell
    /// a new picture from the one it already drew without comparing pixels.
    pub fn set(&mut self, width: u32, height: u32, rgba: Vec<u8>) {
        self.serial += 1;
        self.width = width;
        self.height = height;
        self.rgba = rgba;
    }

    /// Forgets the picture (after a stop or a seek that has nothing to show).
    pub fn clear(&mut self) {
        self.serial += 1;
        self.width = 0;
        self.height = 0;
        self.rgba.clear();
    }

    pub fn serial(&self) -> u64 {
        self.serial
    }

    /// The picture, when its serial is not `seen`; `None` when Dart already has
    /// it or there is none.
    pub fn newer_than(&self, seen: u64) -> Option<(u64, u32, u32, &[u8])> {
        if self.rgba.is_empty() || self.serial == seen {
            return None;
        }
        Some((self.serial, self.width, self.height, &self.rgba))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn bgrx(pixels: &[[u8; 3]]) -> Vec<u8> {
        pixels.iter().flat_map(|p| [p[2], p[1], p[0], 0]).collect()
    }

    #[test]
    fn a_top_down_picture_is_swizzled_and_made_opaque() {
        // 2x2, red green / blue white, stored top row first.
        let memory = bgrx(&[[255, 0, 0], [0, 255, 0], [0, 0, 255], [255, 255, 255]]);
        let rgba = unsafe { bgrx_rows_to_rgba(memory.as_ptr(), 8, 2, 2) };
        assert_eq!(
            rgba,
            vec![255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 255, 255]
        );
    }

    #[test]
    fn a_bottom_up_picture_comes_out_the_right_way_up() {
        // Memory holds the BOTTOM row first. Lock2D gives the pointer to the
        // top row (the second memory row) and a negative pitch.
        let memory = bgrx(&[[0, 0, 255], [255, 255, 255], [255, 0, 0], [0, 255, 0]]);
        let top = unsafe { memory.as_ptr().add(8) };
        let rgba = unsafe { bgrx_rows_to_rgba(top, -8, 2, 2) };
        assert_eq!(
            rgba,
            vec![255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 255, 255]
        );
    }

    #[test]
    fn row_padding_beyond_the_width_is_not_copied() {
        // 1x2 picture, pitch 8 (4 bytes of padding per row).
        let mut memory = bgrx(&[[10, 20, 30]]);
        memory.extend_from_slice(&[9, 9, 9, 9]);
        memory.extend(bgrx(&[[40, 50, 60]]));
        memory.extend_from_slice(&[9, 9, 9, 9]);
        let rgba = unsafe { bgrx_rows_to_rgba(memory.as_ptr(), 8, 1, 2) };
        assert_eq!(rgba, vec![10, 20, 30, 255, 40, 50, 60, 255]);
    }

    #[test]
    fn the_serial_changes_with_every_picture_even_an_identical_one() {
        let mut slot = FrameSlot::new();
        assert!(
            slot.newer_than(0).is_none(),
            "nothing before the first picture"
        );
        slot.set(1, 1, vec![1, 2, 3, 255]);
        let first = slot.serial();
        slot.set(1, 1, vec![1, 2, 3, 255]);
        assert_ne!(slot.serial(), first);
    }

    #[test]
    fn dart_is_given_a_picture_once() {
        let mut slot = FrameSlot::new();
        slot.set(2, 1, vec![0; 8]);
        let (serial, w, h, bytes) = slot.newer_than(0).expect("a new picture");
        assert_eq!((w, h, bytes.len()), (2, 1, 8));
        assert!(slot.newer_than(serial).is_none(), "already seen");
    }

    #[test]
    fn a_cleared_slot_has_nothing_to_give_and_a_serial_that_moved() {
        let mut slot = FrameSlot::new();
        slot.set(1, 1, vec![0; 4]);
        let before = slot.serial();
        slot.clear();
        assert!(slot.newer_than(0).is_none());
        assert_ne!(slot.serial(), before, "Dart must notice the picture went");
    }
}

/// RGBA to BGRA (what Media Foundation's RGB32 wants), in a new buffer.
pub fn rgba_to_bgra(rgba: &[u8]) -> Vec<u8> {
    rgba.chunks_exact(4)
        .flat_map(|p| [p[2], p[1], p[0], p[3]])
        .collect()
}

#[cfg(test)]
mod conversion_tests {
    use super::*;

    #[test]
    fn red_and_blue_trade_places_and_green_and_alpha_stay() {
        assert_eq!(
            rgba_to_bgra(&[1, 2, 3, 4, 10, 20, 30, 40]),
            vec![3, 2, 1, 4, 30, 20, 10, 40]
        );
    }

    #[test]
    fn converting_twice_is_the_identity() {
        let picture: Vec<u8> = (0..64).collect();
        assert_eq!(rgba_to_bgra(&rgba_to_bgra(&picture)), picture);
    }
}
