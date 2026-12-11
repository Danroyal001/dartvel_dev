//! An MP4 file written by Media Foundation: H.264 picture and AAC sound.
//!
//! Used to record the programme and to make the test clips the Windows tests
//! play back. Both encoders ship with Windows (Windows Server needs its Media
//! Foundation feature installed).

use windows::core::PCWSTR;
use windows::Win32::Media::MediaFoundation::{
    IMFAttributes, IMFMediaType, IMFSinkWriter, MFAudioFormat_AAC, MFAudioFormat_PCM,
    MFCreateAttributes, MFCreateMediaType, MFCreateMemoryBuffer, MFCreateSample,
    MFCreateSinkWriterFromURL, MFMediaType_Audio, MFMediaType_Video, MFVideoFormat_H264,
    MFVideoFormat_RGB32, MFVideoInterlace_Progressive, MF_MT_AUDIO_AVG_BYTES_PER_SECOND,
    MF_MT_AUDIO_BITS_PER_SAMPLE, MF_MT_AUDIO_BLOCK_ALIGNMENT, MF_MT_AUDIO_NUM_CHANNELS,
    MF_MT_AUDIO_SAMPLES_PER_SECOND, MF_MT_AVG_BITRATE, MF_MT_DEFAULT_STRIDE, MF_MT_FRAME_RATE,
    MF_MT_FRAME_SIZE, MF_MT_INTERLACE_MODE, MF_MT_MAJOR_TYPE, MF_MT_PIXEL_ASPECT_RATIO,
    MF_MT_SUBTYPE, MF_READWRITE_ENABLE_HARDWARE_TRANSFORMS,
};

fn pack(high: u32, low: u32) -> u64 {
    ((high as u64) << 32) | low as u64
}

fn wide(text: &str) -> Vec<u16> {
    text.encode_utf16().chain(std::iter::once(0)).collect()
}

pub struct Mp4Writer {
    writer: IMFSinkWriter,
    video_stream: u32,
    audio_stream: Option<u32>,
    width: u32,
    height: u32,
    fps: u32,
}

impl Mp4Writer {
    /// A new file at `path`. `with_audio` adds a 48 kHz stereo AAC track that
    /// takes 16-bit PCM through [`write_audio`](Self::write_audio).
    pub fn create(
        path: &str,
        width: u32,
        height: u32,
        fps: u32,
        bitrate: u32,
        with_audio: bool,
    ) -> windows::core::Result<Self> {
        unsafe {
            let mut attributes: Option<IMFAttributes> = None;
            MFCreateAttributes(&mut attributes, 2)?;
            let attributes = attributes.expect("MFCreateAttributes succeeded");
            // Software encoders: the same on every machine, and nothing here
            // needs the speed of a graphics card's.
            attributes.SetUINT32(&MF_READWRITE_ENABLE_HARDWARE_TRANSFORMS, 0)?;
            let url = wide(path);
            let writer = MFCreateSinkWriterFromURL(PCWSTR(url.as_ptr()), None, &attributes)?;

            let out: IMFMediaType = MFCreateMediaType()?;
            out.SetGUID(&MF_MT_MAJOR_TYPE, &MFMediaType_Video)?;
            out.SetGUID(&MF_MT_SUBTYPE, &MFVideoFormat_H264)?;
            out.SetUINT32(&MF_MT_AVG_BITRATE, bitrate)?;
            out.SetUINT32(&MF_MT_INTERLACE_MODE, MFVideoInterlace_Progressive.0 as u32)?;
            out.SetUINT64(&MF_MT_FRAME_SIZE, pack(width, height))?;
            out.SetUINT64(&MF_MT_FRAME_RATE, pack(fps, 1))?;
            out.SetUINT64(&MF_MT_PIXEL_ASPECT_RATIO, pack(1, 1))?;
            let video_stream = writer.AddStream(&out)?;

            let input: IMFMediaType = MFCreateMediaType()?;
            input.SetGUID(&MF_MT_MAJOR_TYPE, &MFMediaType_Video)?;
            input.SetGUID(&MF_MT_SUBTYPE, &MFVideoFormat_RGB32)?;
            input.SetUINT32(&MF_MT_INTERLACE_MODE, MFVideoInterlace_Progressive.0 as u32)?;
            input.SetUINT64(&MF_MT_FRAME_SIZE, pack(width, height))?;
            input.SetUINT64(&MF_MT_FRAME_RATE, pack(fps, 1))?;
            input.SetUINT64(&MF_MT_PIXEL_ASPECT_RATIO, pack(1, 1))?;
            // Positive: rows are top first, which is how the frames are made.
            input.SetUINT32(&MF_MT_DEFAULT_STRIDE, width * 4)?;
            writer.SetInputMediaType(video_stream, &input, None)?;

            let mut audio_stream = None;
            if with_audio {
                let out: IMFMediaType = MFCreateMediaType()?;
                out.SetGUID(&MF_MT_MAJOR_TYPE, &MFMediaType_Audio)?;
                out.SetGUID(&MF_MT_SUBTYPE, &MFAudioFormat_AAC)?;
                out.SetUINT32(&MF_MT_AUDIO_BITS_PER_SAMPLE, 16)?;
                out.SetUINT32(&MF_MT_AUDIO_SAMPLES_PER_SECOND, 48_000)?;
                out.SetUINT32(&MF_MT_AUDIO_NUM_CHANNELS, 2)?;
                // 16000 bytes a second is 128 kbit/s, one of the rates the AAC
                // encoder accepts.
                out.SetUINT32(&MF_MT_AUDIO_AVG_BYTES_PER_SECOND, 16_000)?;
                let index = writer.AddStream(&out)?;
                let input: IMFMediaType = MFCreateMediaType()?;
                input.SetGUID(&MF_MT_MAJOR_TYPE, &MFMediaType_Audio)?;
                input.SetGUID(&MF_MT_SUBTYPE, &MFAudioFormat_PCM)?;
                input.SetUINT32(&MF_MT_AUDIO_BITS_PER_SAMPLE, 16)?;
                input.SetUINT32(&MF_MT_AUDIO_SAMPLES_PER_SECOND, 48_000)?;
                input.SetUINT32(&MF_MT_AUDIO_NUM_CHANNELS, 2)?;
                input.SetUINT32(&MF_MT_AUDIO_BLOCK_ALIGNMENT, 4)?;
                input.SetUINT32(&MF_MT_AUDIO_AVG_BYTES_PER_SECOND, 192_000)?;
                writer.SetInputMediaType(index, &input, None)?;
                audio_stream = Some(index);
            }
            writer.BeginWriting()?;
            Ok(Self {
                writer,
                video_stream,
                audio_stream,
                width,
                height,
                fps,
            })
        }
    }

    fn write(
        &self,
        stream: u32,
        bytes: &[u8],
        pts_100ns: i64,
        duration_100ns: i64,
    ) -> windows::core::Result<()> {
        unsafe {
            let buffer = MFCreateMemoryBuffer(bytes.len() as u32)?;
            let mut data = std::ptr::null_mut();
            buffer.Lock(&mut data, None, None)?;
            std::ptr::copy_nonoverlapping(bytes.as_ptr(), data, bytes.len());
            buffer.Unlock()?;
            buffer.SetCurrentLength(bytes.len() as u32)?;
            let sample = MFCreateSample()?;
            sample.AddBuffer(&buffer)?;
            sample.SetSampleTime(pts_100ns)?;
            sample.SetSampleDuration(duration_100ns)?;
            self.writer.WriteSample(stream, &sample)
        }
    }

    /// One picture, `width * height * 4` bytes of BGRA, top row first, at
    /// `pts_us` microseconds.
    pub fn write_video(&self, bgra: &[u8], pts_us: i64) -> windows::core::Result<()> {
        debug_assert_eq!(bgra.len(), (self.width * self.height * 4) as usize);
        self.write(
            self.video_stream,
            bgra,
            pts_us * 10,
            10_000_000 / self.fps as i64,
        )
    }

    /// Interleaved 16-bit stereo PCM at 48 kHz starting at `pts_us`.
    pub fn write_audio(&self, pcm: &[i16], pts_us: i64) -> windows::core::Result<()> {
        let Some(stream) = self.audio_stream else {
            return Ok(());
        };
        let bytes: Vec<u8> = pcm.iter().flat_map(|sample| sample.to_le_bytes()).collect();
        let frames = (pcm.len() / 2) as i64;
        self.write(stream, &bytes, pts_us * 10, frames * 10_000_000 / 48_000)
    }

    /// Writes the index and closes the file. The file is not a playable MP4
    /// until this has returned.
    pub fn finish(self) -> windows::core::Result<()> {
        unsafe { self.writer.Finalize() }
    }
}

/// What the test clips look like: the top half of every picture is red, the
/// bottom half blue (so a picture that came out upside down or with red and
/// blue swapped is caught at once), with a white block that moves along the
/// middle (so a picture shown twice or late is caught too).
pub fn test_picture(width: u32, height: u32, index: u32, total: u32) -> Vec<u8> {
    let mut bgra = Vec::with_capacity((width * height * 4) as usize);
    let block = width / 8;
    let travel = width - block;
    let left = travel * index / total.max(1);
    for y in 0..height {
        for x in 0..width {
            let in_block = x >= left
                && x < left + block
                && y >= height / 2 - block / 2
                && y < height / 2 + block / 2;
            let (r, g, b) = if in_block {
                (255, 255, 255)
            } else if y < height / 2 {
                (220, 20, 20)
            } else {
                (20, 20, 220)
            };
            bgra.extend_from_slice(&[b, g, r, 255]);
        }
    }
    bgra
}

/// A 440 Hz tone at half scale, 48 kHz stereo, `frames` frames from `start`.
pub fn test_tone(start: u64, frames: usize) -> Vec<i16> {
    let mut pcm = Vec::with_capacity(frames * 2);
    for n in 0..frames {
        let t = (start + n as u64) as f64 / 48_000.0;
        let value = ((t * 440.0 * std::f64::consts::TAU).sin() * 0.5 * i16::MAX as f64) as i16;
        pcm.push(value);
        pcm.push(value);
    }
    pcm
}

/// Writes a `seconds`-long clip of [`test_picture`]s and [`test_tone`].
pub fn write_test_clip(
    path: &str,
    width: u32,
    height: u32,
    seconds: u32,
) -> windows::core::Result<()> {
    write_test_clip_with(path, width, height, seconds, true)
}

/// The same, with or without the sound track (a machine with no AAC encoder
/// can still make the picture).
pub fn write_test_clip_with(
    path: &str,
    width: u32,
    height: u32,
    seconds: u32,
    audio: bool,
) -> windows::core::Result<()> {
    let fps = 25;
    let writer = Mp4Writer::create(path, width, height, fps, 1_500_000, audio)?;
    let total = seconds * fps;
    let per_picture = 48_000 / fps as usize;
    for index in 0..total {
        let pts = index as i64 * 1_000_000 / fps as i64;
        writer.write_video(&test_picture(width, height, index, total), pts)?;
        writer.write_audio(
            &test_tone(index as u64 * per_picture as u64, per_picture),
            pts,
        )?;
    }
    writer.finish()
}
