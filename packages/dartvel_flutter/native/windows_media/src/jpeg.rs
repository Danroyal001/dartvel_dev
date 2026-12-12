//! A photo: the newest picture as a JPEG file.

use std::path::Path;

/// Writes `rgba` (`width` x `height`) to `path` as a JPEG of the given
/// `quality` (1 to 100).
pub fn save_jpeg(
    path: &Path,
    width: u32,
    height: u32,
    rgba: &[u8],
    quality: u8,
) -> Result<(), String> {
    let expected = width as usize * height as usize * 4;
    if width == 0 || height == 0 || rgba.len() != expected {
        return Err(format!(
            "a {width}x{height} picture is {expected} bytes of RGBA, not {}",
            rgba.len()
        ));
    }
    let (Ok(w), Ok(h)) = (u16::try_from(width), u16::try_from(height)) else {
        return Err(format!("a {width}x{height} picture is too big for a JPEG"));
    };
    let mut bytes = Vec::new();
    jpeg_encoder::Encoder::new(&mut bytes, quality.clamp(1, 100))
        .encode(rgba, w, h, jpeg_encoder::ColorType::Rgba)
        .map_err(|error| format!("JPEG: {error}"))?;
    std::fs::write(path, bytes).map_err(|error| format!("{}: {error}", path.display()))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn temp(name: &str) -> std::path::PathBuf {
        std::env::temp_dir().join(format!("dvwm-{}-{name}", std::process::id()))
    }

    #[test]
    fn a_picture_is_written_as_a_jpeg_file() {
        let path = temp("photo.jpg");
        let picture: Vec<u8> = (0..16 * 16)
            .flat_map(|n| [(n % 256) as u8, 40, 200, 255])
            .collect();
        save_jpeg(&path, 16, 16, &picture, 90).unwrap();
        let bytes = std::fs::read(&path).unwrap();
        std::fs::remove_file(&path).ok();
        assert_eq!(&bytes[..2], &[0xFF, 0xD8], "starts with the JPEG marker");
        assert_eq!(
            &bytes[bytes.len() - 2..],
            &[0xFF, 0xD9],
            "ends with the JPEG end marker"
        );
        assert!(bytes.len() > 100);
    }

    #[test]
    fn a_picture_the_wrong_size_for_its_pixels_is_refused_not_written() {
        let path = temp("bad.jpg");
        let error = save_jpeg(&path, 10, 10, &[0u8; 12], 90).unwrap_err();
        assert!(error.contains("10x10"), "{error}");
        assert!(!path.exists());
    }

    #[test]
    fn a_picture_with_no_size_is_refused() {
        assert!(save_jpeg(&temp("zero.jpg"), 0, 0, &[], 90).is_err());
    }
}
