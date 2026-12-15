//! Writes a short test clip (red above blue, a white block moving across, a
//! 440 Hz tone) with Windows' own H.264 and AAC encoders:
//!
//!     cargo run --release --example make_clip -- clip.mp4 [seconds]
//!
//! The Windows build job uses it to give the app something to play.
#[cfg(windows)]
fn main() {
    use dartvel_media_windows::win::mp4::{write_test_clip, write_test_clip_with};
    use dartvel_media_windows::win::{describe, start_media_foundation, ComGuard};

    let mut arguments = std::env::args().skip(1);
    let path = arguments.next().unwrap_or_else(|| "clip.mp4".into());
    let seconds: u32 = arguments.next().and_then(|s| s.parse().ok()).unwrap_or(8);
    let _com = ComGuard::new();
    if let Err(error) = start_media_foundation() {
        eprintln!("Media Foundation did not start: {}", describe(&error));
        std::process::exit(2);
    }
    match write_test_clip(&path, 640, 360, seconds) {
        Ok(()) => println!("wrote {path} ({seconds} s, picture and sound)"),
        Err(error) => {
            eprintln!("with sound: {}", describe(&error));
            match write_test_clip_with(&path, 640, 360, seconds, false) {
                Ok(()) => println!("wrote {path} ({seconds} s, picture only)"),
                Err(error) => {
                    eprintln!("picture only: {}", describe(&error));
                    std::process::exit(1);
                }
            }
        }
    }
}

#[cfg(not(windows))]
fn main() {
    eprintln!("make_clip needs Windows (Media Foundation)");
    std::process::exit(2);
}
