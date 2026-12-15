//! The part of a decoded picture that is the picture.
//!
//! H.264 codes pictures in blocks of 16, so a 1080-line video is decoded as 1088
//! lines and a 360-line one as 368. The extra lines are padding (green, when
//! decoded as colour) and the decoder says which part is real in the display
//! aperture, which Media Foundation's video processor does not apply by itself:
//! shown whole, every such video has a coloured stripe along its bottom edge.
//! This was found on the first Windows run, in a screenshot of the test clip.

/// A rectangle: left, top, width, height.
pub type Area = (u32, u32, u32, u32);

/// The 16 bytes of an `MFVideoArea` (`MF_MT_MINIMUM_DISPLAY_APERTURE`): the
/// offset of the area from the top left as whole pixels with a fraction, then
/// its size. `None` when it is not a usable area.
pub fn parse_video_area(bytes: &[u8]) -> Option<Area> {
    if bytes.len() < 16 {
        return None;
    }
    // bytes 0-1 and 4-5 are the fractions of the offsets; whole pixels are what a crop uses.
    let x = i16::from_le_bytes([bytes[2], bytes[3]]);
    let y = i16::from_le_bytes([bytes[6], bytes[7]]);
    let width = i32::from_le_bytes([bytes[8], bytes[9], bytes[10], bytes[11]]);
    let height = i32::from_le_bytes([bytes[12], bytes[13], bytes[14], bytes[15]]);
    if x < 0 || y < 0 || width <= 0 || height <= 0 {
        return None;
    }
    Some((x as u32, y as u32, width as u32, height as u32))
}

/// Which part of a `decoded_width` x `decoded_height` picture to show.
///
/// The display aperture when the decoder gave one; else the size the container
/// declared for the stream (`native`), which is the real picture size; else all
/// of it. Never larger than what was decoded, and never empty.
pub fn visible_area(
    decoded: (u32, u32),
    aperture: Option<Area>,
    native: Option<(u32, u32)>,
) -> Area {
    let (decoded_width, decoded_height) = decoded;
    let clip = |(x, y, w, h): Area| -> Option<Area> {
        if x >= decoded_width || y >= decoded_height {
            return None;
        }
        Some((x, y, w.min(decoded_width - x), h.min(decoded_height - y)))
    };
    if let Some(area) = aperture.and_then(clip) {
        return area;
    }
    if let Some((w, h)) = native {
        if w > 0 && h > 0 && w <= decoded_width && h <= decoded_height {
            return (0, 0, w, h);
        }
    }
    (0, 0, decoded_width, decoded_height)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn area(x_fract: u16, x: i16, y_fract: u16, y: i16, w: i32, h: i32) -> Vec<u8> {
        let mut bytes = Vec::new();
        bytes.extend_from_slice(&x_fract.to_le_bytes());
        bytes.extend_from_slice(&x.to_le_bytes());
        bytes.extend_from_slice(&y_fract.to_le_bytes());
        bytes.extend_from_slice(&y.to_le_bytes());
        bytes.extend_from_slice(&w.to_le_bytes());
        bytes.extend_from_slice(&h.to_le_bytes());
        bytes
    }

    #[test]
    fn a_video_area_is_read_from_its_sixteen_bytes() {
        assert_eq!(
            parse_video_area(&area(0, 0, 0, 0, 640, 360)),
            Some((0, 0, 640, 360))
        );
        assert_eq!(
            parse_video_area(&area(0, 4, 0, 2, 100, 50)),
            Some((4, 2, 100, 50))
        );
    }

    #[test]
    fn a_short_or_empty_area_is_no_area() {
        assert_eq!(parse_video_area(&[0u8; 8]), None);
        assert_eq!(parse_video_area(&area(0, 0, 0, 0, 0, 360)), None);
        assert_eq!(parse_video_area(&area(0, 0, 0, 0, 640, -1)), None);
    }

    #[test]
    fn a_negative_offset_is_no_area() {
        assert_eq!(parse_video_area(&area(0, -1, 0, 0, 640, 360)), None);
    }

    #[test]
    fn the_decoders_aperture_is_what_is_shown() {
        assert_eq!(
            visible_area((640, 368), Some((0, 0, 640, 360)), None),
            (0, 0, 640, 360)
        );
    }

    #[test]
    fn without_an_aperture_the_size_the_container_declared_is_what_is_shown() {
        assert_eq!(
            visible_area((1920, 1088), None, Some((1920, 1080))),
            (0, 0, 1920, 1080)
        );
    }

    #[test]
    fn with_neither_all_of_it_is_shown() {
        assert_eq!(visible_area((640, 368), None, None), (0, 0, 640, 368));
    }

    #[test]
    fn a_native_size_that_is_bigger_than_what_was_decoded_is_not_believed() {
        assert_eq!(
            visible_area((640, 360), None, Some((1920, 1080))),
            (0, 0, 640, 360)
        );
    }

    #[test]
    fn an_aperture_that_does_not_fit_in_the_picture_is_clipped_to_it() {
        assert_eq!(
            visible_area((640, 368), Some((0, 0, 700, 400)), None),
            (0, 0, 640, 368)
        );
        assert_eq!(
            visible_area((640, 368), Some((600, 360, 100, 100)), None),
            (600, 360, 40, 8)
        );
    }

    #[test]
    fn an_aperture_with_nothing_inside_the_picture_falls_back() {
        assert_eq!(
            visible_area((640, 368), Some((700, 0, 10, 10)), Some((640, 360))),
            (0, 0, 640, 360)
        );
    }
}
