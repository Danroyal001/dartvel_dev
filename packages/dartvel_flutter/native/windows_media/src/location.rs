//! Where a file or URL is, in the spelling Media Foundation understands.

/// Windows' extended-length prefix (`\\?\C:\clips\a.mp4`, what
/// `std::fs::canonicalize` and some file pickers hand back) is not understood
/// by Media Foundation's source resolver: it reads the two backslashes as the
/// start of a network share and answers "the network path was not found". The
/// plain spelling names the same file.
pub fn media_location(location: &str) -> String {
    if let Some(rest) = location.strip_prefix(r"\\?\UNC\") {
        return format!(r"\\{rest}");
    }
    if let Some(rest) = location.strip_prefix(r"\\?\") {
        let bytes = rest.as_bytes();
        let drive = bytes.len() >= 2 && bytes[0].is_ascii_alphabetic() && bytes[1] == b':';
        if drive {
            return rest.to_string();
        }
    }
    location.to_string()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_plain_path_is_left_alone() {
        assert_eq!(media_location(r"C:\Church\loop.mp4"), r"C:\Church\loop.mp4");
    }

    #[test]
    fn the_extended_length_prefix_is_dropped_from_a_drive_path() {
        assert_eq!(
            media_location(r"\\?\C:\Church\loop.mp4"),
            r"C:\Church\loop.mp4"
        );
    }

    #[test]
    fn the_extended_length_form_of_a_network_share_becomes_the_plain_one() {
        assert_eq!(
            media_location(r"\\?\UNC\server\share\a.mp4"),
            r"\\server\share\a.mp4"
        );
    }

    #[test]
    fn a_plain_network_share_is_left_alone() {
        assert_eq!(
            media_location(r"\\server\share\a.mp4"),
            r"\\server\share\a.mp4"
        );
    }

    #[test]
    fn a_url_is_left_alone() {
        assert_eq!(
            media_location("https://example.org/a.mp4"),
            "https://example.org/a.mp4"
        );
        assert_eq!(media_location("file:///C:/a.mp4"), "file:///C:/a.mp4");
    }

    #[test]
    fn a_device_path_that_is_not_a_drive_is_left_alone() {
        assert_eq!(
            media_location(r"\\?\Volume{1234}\a.mp4"),
            r"\\?\Volume{1234}\a.mp4"
        );
    }
}
