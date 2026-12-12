//! Runs on a Windows machine only (it needs Media Foundation): makes a real
//! MP4 with Windows' own H.264 and AAC encoders, decodes it with the player's
//! decoder, plays it through the whole player, and writes what it saw to
//! `$DV_LIVE_OUT/live-report.txt` and a picture to `$DV_LIVE_OUT/frame.bmp`.
//!
//! Every section runs and reports even when an earlier one failed, so one
//! Windows run answers everything it can. The test fails at the end if any
//! section did.
#![cfg(windows)]

use std::fmt::Write as _;
use std::path::PathBuf;
use std::time::{Duration, Instant};

use dartvel_media_windows::core::Item;
use dartvel_media_windows::win::decoder::Decoder;
use dartvel_media_windows::win::engine::Player;
use dartvel_media_windows::win::mp4::{write_test_clip, write_test_clip_with};
use dartvel_media_windows::win::{devices, start_media_foundation, ComGuard};

struct Report {
    text: String,
    failures: Vec<String>,
}

impl Report {
    fn line(&mut self, line: impl AsRef<str>) {
        println!("{}", line.as_ref());
        let _ = writeln!(self.text, "{}", line.as_ref());
    }
    fn check(&mut self, name: &str, ok: bool, detail: impl AsRef<str>) {
        let verdict = if ok { "PASS" } else { "FAIL" };
        self.line(format!("{verdict}  {name}: {}", detail.as_ref()));
        if !ok {
            self.failures.push(name.to_string());
        }
    }
}

fn out_dir() -> PathBuf {
    let dir = PathBuf::from(std::env::var("DV_LIVE_OUT").unwrap_or_else(|_| "target/live".into()));
    std::fs::create_dir_all(&dir).unwrap();
    std::fs::canonicalize(&dir).unwrap()
}

fn write_bmp(path: &std::path::Path, width: u32, height: u32, rgba: &[u8]) {
    let row = (width * 3).div_ceil(4) * 4;
    let size = 54 + row * height;
    let mut out = Vec::with_capacity(size as usize);
    out.extend_from_slice(b"BM");
    out.extend_from_slice(&size.to_le_bytes());
    out.extend_from_slice(&[0; 4]);
    out.extend_from_slice(&54u32.to_le_bytes());
    out.extend_from_slice(&40u32.to_le_bytes());
    out.extend_from_slice(&width.to_le_bytes());
    out.extend_from_slice(&height.to_le_bytes());
    out.extend_from_slice(&1u16.to_le_bytes());
    out.extend_from_slice(&24u16.to_le_bytes());
    out.extend_from_slice(&[0; 24]);
    for y in (0..height).rev() {
        let mut written = 0;
        for x in 0..width {
            let at = ((y * width + x) * 4) as usize;
            out.extend_from_slice(&[rgba[at + 2], rgba[at + 1], rgba[at]]);
            written += 3;
        }
        while written % 4 != 0 {
            out.push(0);
            written += 1;
        }
    }
    std::fs::write(path, out).unwrap();
}

fn pixel(rgba: &[u8], width: u32, x: u32, y: u32) -> (u8, u8, u8) {
    let at = ((y * width + x) * 4) as usize;
    (rgba[at], rgba[at + 1], rgba[at + 2])
}

#[test]
fn windows_media_end_to_end() {
    let mut report = Report {
        text: String::new(),
        failures: Vec::new(),
    };
    let out = out_dir();
    let _com = ComGuard::new();

    report.line(format!("started {:?}", std::time::SystemTime::now()));
    report.check(
        "media foundation starts",
        start_media_foundation().is_ok(),
        format!("{:?}", start_media_foundation()),
    );

    // The speakers, whatever there are.
    match devices::list(false) {
        Ok(list) => report.line(format!(
            "speakers: {}",
            if list.is_empty() {
                "none".into()
            } else {
                format!("{list:?}")
            }
        )),
        Err(error) => report.line(format!("speakers: could not list ({error})")),
    }
    match devices::list(true) {
        Ok(list) => report.line(format!(
            "microphones: {}",
            if list.is_empty() {
                "none".into()
            } else {
                format!("{list:?}")
            }
        )),
        Err(error) => report.line(format!("microphones: could not list ({error})")),
    }

    // A clip made by Windows' own encoders.
    let clip = out.join("clip.mp4");
    let written = write_test_clip(clip.to_str().unwrap(), 320, 180, 2);
    report.check(
        "test clip is written (H.264 + AAC)",
        written.is_ok(),
        format!("{written:?}"),
    );
    if written.is_err() {
        // Go on with a picture-only clip, so one missing encoder does not hide everything after it.
        let silent = write_test_clip_with(clip.to_str().unwrap(), 320, 180, 2, false);
        report.line(format!("picture-only clip instead: {silent:?}"));
    }
    let size = std::fs::metadata(&clip).map(|m| m.len()).unwrap_or(0);
    report.check(
        "test clip has content",
        size > 5_000,
        format!("{size} bytes"),
    );

    // Decode it.
    match Decoder::open(clip.to_str().unwrap(), true) {
        Err(error) => report.check(
            "decoder opens the clip",
            false,
            dartvel_media_windows::win::describe(&error),
        ),
        Ok(mut decoder) => {
            // 180 lines is not a whole number of 16-line blocks: the picture must be 180 lines, not the 192 the codec pads it to.
            report.check(
                "the picture is its real size, without the codec's padding",
                (decoder.width, decoder.height) == (320, 180),
                format!("{}x{}", decoder.width, decoder.height),
            );
            report.check(
                "decoder finds sound and picture",
                decoder.audio_stream.is_some() && decoder.video_stream.is_some(),
                format!(
                    "audio {:?} video {:?} {}x{} {} us {:?}",
                    decoder.audio_stream,
                    decoder.video_stream,
                    decoder.width,
                    decoder.height,
                    decoder.duration_us,
                    decoder.audio_warning
                ),
            );
            let (mut pictures, mut audio_frames, mut peak, mut crossings) =
                (0u32, 0usize, 0f32, 0u32);
            let (mut last_sample, mut first_picture, mut last_pts) = (0f32, None, -1i64);
            let mut ordered = true;
            let deadline = Instant::now() + Duration::from_secs(20);
            loop {
                if Instant::now() > deadline {
                    report.line("decode timed out");
                    break;
                }
                match decoder.read() {
                    Ok(Item::Video {
                        pts_us,
                        width,
                        height,
                        rgba,
                    }) => {
                        pictures += 1;
                        if pts_us < last_pts - 1 {
                            ordered = false;
                        }
                        last_pts = pts_us;
                        if first_picture.is_none() {
                            write_bmp(&out.join("decoded-first.bmp"), width, height, &rgba);
                            first_picture = Some((width, height, rgba));
                        }
                    }
                    Ok(Item::Audio { samples, .. }) => {
                        audio_frames += samples.len() / 2;
                        for pair in samples.chunks_exact(2) {
                            peak = peak.max(pair[0].abs());
                            if (pair[0] >= 0.0) != (last_sample >= 0.0) {
                                crossings += 1;
                            }
                            last_sample = pair[0];
                        }
                    }
                    Ok(Item::Nothing) => {}
                    Ok(Item::End) => break,
                    Err(error) => {
                        report.check(
                            "decoding runs to the end",
                            false,
                            dartvel_media_windows::win::describe(&error),
                        );
                        break;
                    }
                }
            }
            report.check(
                "about 50 pictures decoded (2 s at 25 fps)",
                (45..=55).contains(&pictures),
                format!("{pictures}"),
            );
            report.check("pictures come in time order", ordered, "");
            report.check(
                "about 96000 sound frames decoded",
                (90_000..=102_000).contains(&audio_frames),
                format!("{audio_frames}"),
            );
            report.check(
                "tone level is about half scale",
                (0.35..=0.65).contains(&peak),
                format!("peak {peak}"),
            );
            let hz = crossings as f32 / 2.0 / (audio_frames as f32 / 48_000.0);
            report.check(
                "tone is about 440 Hz",
                (400.0..=480.0).contains(&hz),
                format!("{hz:.1} Hz from {crossings} zero crossings"),
            );
            if let Some((width, height, rgba)) = first_picture {
                let top = pixel(&rgba, width, 5, 5);
                let bottom = pixel(&rgba, width, 5, height - 6);
                report.check(
                    "top of the picture is red (right way up, red is red)",
                    top.0 > 150 && top.1 < 90 && top.2 < 90,
                    format!("{top:?}"),
                );
                report.check(
                    "bottom of the picture is blue",
                    bottom.2 > 150 && bottom.0 < 90 && bottom.1 < 90,
                    format!("{bottom:?}"),
                );
            }
            // A seek lands at or just before the place asked for.
            let seeked = decoder.seek(1_000_000);
            report.check("decoder seeks", seeked.is_ok(), format!("{seeked:?}"));
            let mut after = None;
            for _ in 0..40 {
                if let Ok(Item::Video { pts_us, .. }) = decoder.read() {
                    after = Some(pts_us);
                    break;
                }
            }
            report.check(
                "first picture after a seek to 1.0 s is near 1.0 s",
                after.is_some_and(|p| (0..=1_200_000).contains(&p) && p >= 400_000),
                format!("{after:?} us"),
            );
        }
    }

    // The whole player.
    let player = Player::new();
    player.set_volume(0.8);
    player.open(clip.to_str().unwrap().to_string(), true, None);
    let mut events: Vec<String> = Vec::new();
    let mut frame: Option<(u64, u32, u32, Vec<u8>)> = None;
    let mut seen = 0u64;
    let started = Instant::now();
    let mut played = false;
    let mut sought = false;
    while started.elapsed() < Duration::from_secs(12) {
        while let Some(event) = player.next_event() {
            events.push(event);
        }
        if let Some(found) = player.frame_if_newer(seen) {
            seen = found.0;
            frame = Some(found);
        }
        if !played && events.iter().any(|e| e.contains("\"ready\"")) {
            player.play();
            played = true;
        }
        if played && !sought && events.iter().any(|e| e.contains("\"position\"")) {
            sought = true;
            player.seek(500_000, 9);
        }
        if events
            .iter()
            .any(|e| e.contains("\"completed\"") || e.contains("\"failed\""))
        {
            break;
        }
        std::thread::sleep(Duration::from_millis(10));
    }
    let stats = player.stats();
    report.line(format!("events: {}", events.join(" ")));
    report.line(format!("stats: {stats}"));
    report.check(
        "player reports ready",
        events.iter().any(|e| e.contains("\"ready\"")),
        "",
    );
    report.check(
        "player reports playing",
        events.iter().any(|e| e.contains("\"playing\"")),
        "",
    );
    report.check(
        "player reports the seek once, with its generation",
        events
            .iter()
            .filter(|e| e.contains("\"seeked\"") && e.contains("\"generation\":9"))
            .count()
            == 1,
        "",
    );
    report.check(
        "player reaches the end",
        events.iter().any(|e| e.contains("\"completed\"")),
        "",
    );
    report.check(
        "player never failed",
        !events.iter().any(|e| e.contains("\"failed\"")),
        "",
    );
    report.check(
        "player drew pictures",
        frame.is_some(),
        format!("serial {seen}"),
    );
    if let Some((_, width, height, rgba)) = &frame {
        write_bmp(&out.join("frame.bmp"), *width, *height, rgba);
        let top = pixel(rgba, *width, 5, 5);
        report.check(
            "the picture the player shows is the right way up",
            top.0 > 150 && top.2 < 90,
            format!("{top:?}"),
        );
    }
    report.check(
        "decoded sound reached the output stage",
        stats.contains("\"audioFramesDecoded\":") && !stats.contains("\"audioFramesDecoded\":0,"),
        "",
    );
    report.check(
        "decoded tone has level",
        stats.contains("\"decodedPeak\":0.") && !stats.contains("\"decodedPeak\":0,"),
        "",
    );
    report.line(format!(
        "speaker level seen by the output stage: {}",
        stats
            .split("\"audioPeak\":")
            .nth(1)
            .and_then(|s| s.split(',').next())
            .unwrap_or("?")
    ));
    drop(player);

    capture_sections(&mut report, &out);

    std::fs::write(out.join("live-report.txt"), &report.text).unwrap();
    assert!(report.failures.is_empty(), "failed: {:?}", report.failures);
}

/// Screen, cameras and recording: what this machine has, and what works.
fn capture_sections(report: &mut Report, out: &std::path::Path) {
    use dartvel_media_windows::win::camera;
    use dartvel_media_windows::win::recorder::Recorder;
    use dartvel_media_windows::win::screen::{monitors, Grabber};

    let screens = monitors();
    report.line(format!("monitors: {screens:?}"));
    report.check(
        "at least one monitor is reported",
        !screens.is_empty(),
        format!("{}", screens.len()),
    );
    match camera::list() {
        Ok(list) => report.line(format!(
            "cameras: {}",
            if list.is_empty() {
                "none".into()
            } else {
                format!("{list:?}")
            }
        )),
        Err(error) => report.line(format!(
            "cameras: could not list ({})",
            dartvel_media_windows::win::describe(&error)
        )),
    }

    // The screen. A machine with no desktop answers with an error or a black
    // picture; both are written down, neither fails the run.
    if let Some(main) = screens.iter().find(|m| m.primary).or(screens.first()) {
        match Grabber::new(main.left, main.top, main.width, main.height, true) {
            Err(error) => report.line(format!("screen grab: could not start ({error})")),
            Ok(mut grabber) => match grabber.grab() {
                Err(error) => report.line(format!("screen grab: failed ({error})")),
                Ok(bgra) => {
                    let mut colours = std::collections::HashSet::new();
                    for chunk in bgra.chunks_exact(4).step_by(997) {
                        colours.insert([chunk[0], chunk[1], chunk[2]]);
                    }
                    report.check(
                        "a screen grab has the monitor's size",
                        bgra.len() == (main.width * main.height * 4) as usize,
                        format!("{}x{}", main.width, main.height),
                    );
                    report.line(format!(
                        "screen grab: {} distinct colours in the sample",
                        colours.len()
                    ));
                    let rgba = unsafe {
                        dartvel_media_windows::frame::bgrx_rows_to_rgba(
                            bgra.as_ptr(),
                            main.width as isize * 4,
                            main.width as usize,
                            main.height as usize,
                        )
                    };
                    write_bmp(
                        &out.join("screen-grab.bmp"),
                        main.width as u32,
                        main.height as u32,
                        &rgba,
                    );
                }
            },
        }
    }

    // Recording: 25 pictures through the recorder, then read the file back.
    let file = out.join("recorded.mp4");
    match Recorder::start(file.to_str().unwrap(), 320, 240, 25, 1_000_000) {
        Err(error) => report.check("the recorder starts", false, error),
        Ok(recorder) => {
            for index in 0..25u32 {
                let bgra = dartvel_media_windows::win::mp4::test_picture(320, 240, index, 25);
                let rgba = dartvel_media_windows::frame::rgba_to_bgra(&bgra);
                while !recorder.push(&rgba) {
                    std::thread::sleep(Duration::from_millis(5));
                }
                std::thread::sleep(Duration::from_millis(40));
            }
            let length = recorder.stop();
            report.check(
                "the recording finishes",
                length.is_ok(),
                format!("{length:?}"),
            );
            match Decoder::open(file.to_str().unwrap(), true) {
                Err(error) => report.check(
                    "the recording plays back",
                    false,
                    dartvel_media_windows::win::describe(&error),
                ),
                Ok(mut decoder) => {
                    let mut pictures = 0;
                    for _ in 0..200 {
                        match decoder.read() {
                            Ok(Item::Video { .. }) => pictures += 1,
                            Ok(Item::End) | Err(_) => break,
                            _ => {}
                        }
                    }
                    report.check(
                        "the recording has its pictures",
                        (20..=30).contains(&pictures),
                        format!("{pictures} pictures, {} us", decoder.duration_us),
                    );
                }
            }
        }
    }
}
