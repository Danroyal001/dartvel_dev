//! A file or URL, decoded by Media Foundation's source reader.
//!
//! The reader is asked for what the rest of the player wants and nothing else:
//! 32-bit float stereo at 48 kHz for sound, BGRA ("RGB32") for pictures. Windows
//! inserts the decoders, the resampler and the video processor to get there, so
//! anything Windows can play (H.264, AAC and MP3 on every edition that has
//! Media Foundation; more where the user has installed more) arrives the same.

use windows::core::{Interface, GUID, PCWSTR};
use windows::Win32::Media::MediaFoundation::{
    IMF2DBuffer, IMFAttributes, IMFSourceReader, MFAudioFormat_Float, MFCreateAttributes,
    MFCreateMediaType, MFCreateSourceReaderFromURL, MFMediaType_Audio, MFMediaType_Video,
    MFVideoFormat_RGB32, MFVideoInterlace_Progressive, MF_E_INVALIDSTREAMNUMBER,
    MF_MT_ALL_SAMPLES_INDEPENDENT, MF_MT_AUDIO_AVG_BYTES_PER_SECOND, MF_MT_AUDIO_BITS_PER_SAMPLE,
    MF_MT_AUDIO_BLOCK_ALIGNMENT, MF_MT_AUDIO_NUM_CHANNELS, MF_MT_AUDIO_SAMPLES_PER_SECOND,
    MF_MT_DEFAULT_STRIDE, MF_MT_FRAME_SIZE, MF_MT_GEOMETRIC_APERTURE, MF_MT_INTERLACE_MODE,
    MF_MT_MAJOR_TYPE, MF_MT_MINIMUM_DISPLAY_APERTURE, MF_MT_SUBTYPE, MF_PD_DURATION,
    MF_SOURCE_READERF_CURRENTMEDIATYPECHANGED, MF_SOURCE_READERF_ENDOFSTREAM,
    MF_SOURCE_READER_ALL_STREAMS, MF_SOURCE_READER_ANY_STREAM,
    MF_SOURCE_READER_ENABLE_VIDEO_PROCESSING, MF_SOURCE_READER_MEDIASOURCE,
};
use windows::Win32::System::Com::StructuredStorage::PROPVARIANT;
use windows::Win32::System::Variant::VT_I8;

use crate::core::Item;
use crate::frame::bgrx_rows_to_rgba;

pub const SAMPLE_RATE: u32 = 48_000;
pub const CHANNELS: u16 = 2;

pub struct Decoder {
    reader: IMFSourceReader,
    pub audio_stream: Option<u32>,
    pub video_stream: Option<u32>,
    pub duration_us: i64,
    /// The size of the picture as shown (the decoded size without the padding
    /// the codec adds to reach a whole number of blocks).
    pub width: u32,
    pub height: u32,
    /// Which part of the decoded picture that is: left, top, width, height.
    visible: crate::crop::Area,
    /// Why the sound track could not be played, when the file has one and it
    /// could not: the picture still plays.
    pub audio_warning: Option<String>,
    stride: Option<i32>,
    decoded: (u32, u32),
    audio_ended: bool,
    video_ended: bool,
}

fn wide(text: &str) -> Vec<u16> {
    text.encode_utf16().chain(std::iter::once(0)).collect()
}

impl Decoder {
    pub fn open(location: &str, want_video: bool) -> windows::core::Result<Self> {
        unsafe {
            let mut attributes: Option<IMFAttributes> = None;
            MFCreateAttributes(&mut attributes, 2)?;
            let attributes = attributes.expect("MFCreateAttributes succeeded");
            // Lets the reader put the video processor between the decoder and
            // us, which is what turns YUV into RGB32 and fixes the stride.
            attributes.SetUINT32(&MF_SOURCE_READER_ENABLE_VIDEO_PROCESSING, 1)?;
            let url = wide(&crate::location::media_location(location));
            let reader = MFCreateSourceReaderFromURL(PCWSTR(url.as_ptr()), &attributes)?;

            let mut audio_stream = None;
            let mut video_stream = None;
            for index in 0..64u32 {
                match reader.GetNativeMediaType(index, 0) {
                    Ok(native) => {
                        let major = native.GetGUID(&MF_MT_MAJOR_TYPE)?;
                        if major == MFMediaType_Audio && audio_stream.is_none() {
                            audio_stream = Some(index);
                        } else if major == MFMediaType_Video && want_video && video_stream.is_none()
                        {
                            video_stream = Some(index);
                        }
                    }
                    Err(error) if error.code() == MF_E_INVALIDSTREAMNUMBER => break,
                    Err(_) => continue,
                }
            }
            if audio_stream.is_none() && video_stream.is_none() {
                return Err(windows::core::Error::new(
                    windows::Win32::Foundation::E_FAIL,
                    "the file has no sound or picture this computer can play",
                ));
            }
            reader.SetStreamSelection(MF_SOURCE_READER_ALL_STREAMS.0 as u32, false)?;

            let mut audio_warning = None;
            if let Some(index) = audio_stream {
                let wanted = MFCreateMediaType()?;
                wanted.SetGUID(&MF_MT_MAJOR_TYPE, &MFMediaType_Audio)?;
                wanted.SetGUID(&MF_MT_SUBTYPE, &MFAudioFormat_Float)?;
                wanted.SetUINT32(&MF_MT_AUDIO_NUM_CHANNELS, CHANNELS as u32)?;
                wanted.SetUINT32(&MF_MT_AUDIO_SAMPLES_PER_SECOND, SAMPLE_RATE)?;
                wanted.SetUINT32(&MF_MT_AUDIO_BITS_PER_SAMPLE, 32)?;
                wanted.SetUINT32(&MF_MT_AUDIO_BLOCK_ALIGNMENT, CHANNELS as u32 * 4)?;
                wanted.SetUINT32(
                    &MF_MT_AUDIO_AVG_BYTES_PER_SECOND,
                    SAMPLE_RATE * CHANNELS as u32 * 4,
                )?;
                wanted.SetUINT32(&MF_MT_ALL_SAMPLES_INDEPENDENT, 1)?;
                match reader
                    .SetCurrentMediaType(index, None, &wanted)
                    .and_then(|_| reader.SetStreamSelection(index, true))
                {
                    Ok(()) => {}
                    Err(error) => {
                        audio_warning = Some(super::describe(&error));
                        audio_stream = None;
                    }
                }
            }

            let (mut visible, mut decoded, mut stride) = ((0, 0, 0, 0), (0, 0), None);
            if let Some(index) = video_stream {
                let wanted = MFCreateMediaType()?;
                wanted.SetGUID(&MF_MT_MAJOR_TYPE, &MFMediaType_Video)?;
                wanted.SetGUID(&MF_MT_SUBTYPE, &MFVideoFormat_RGB32)?;
                wanted.SetUINT32(&MF_MT_INTERLACE_MODE, MFVideoInterlace_Progressive.0 as u32)?;
                reader.SetCurrentMediaType(index, None, &wanted)?;
                reader.SetStreamSelection(index, true)?;
                (visible, decoded, stride) = Self::video_geometry(&reader, index)?;
            }
            if audio_stream.is_none() && video_stream.is_none() {
                return Err(windows::core::Error::new(
                    windows::Win32::Foundation::E_FAIL,
                    audio_warning.as_deref().unwrap_or("nothing to play"),
                ));
            }

            let duration_us = reader
                .GetPresentationAttribute(MF_SOURCE_READER_MEDIASOURCE.0 as u32, &MF_PD_DURATION)
                .map(|value| (value.Anonymous.Anonymous.Anonymous.uhVal / 10) as i64)
                .unwrap_or(0);

            Ok(Self {
                reader,
                audio_stream,
                video_stream,
                duration_us,
                width: visible.2,
                height: visible.3,
                visible,
                decoded,
                audio_warning,
                stride,
                audio_ended: audio_stream.is_none(),
                video_ended: video_stream.is_none(),
            })
        }
    }

    unsafe fn video_geometry(
        reader: &IMFSourceReader,
        index: u32,
    ) -> windows::core::Result<(crate::crop::Area, (u32, u32), Option<i32>)> {
        let current = reader.GetCurrentMediaType(index)?;
        let size = current.GetUINT64(&MF_MT_FRAME_SIZE)?;
        let decoded = ((size >> 32) as u32, size as u32);
        let blob = |key: &windows::core::GUID| -> Option<crate::crop::Area> {
            let mut bytes = [0u8; 16];
            current.GetBlob(key, &mut bytes, None).ok()?;
            crate::crop::parse_video_area(&bytes)
        };
        let aperture =
            blob(&MF_MT_MINIMUM_DISPLAY_APERTURE).or_else(|| blob(&MF_MT_GEOMETRIC_APERTURE));
        let native = reader
            .GetNativeMediaType(index, 0)
            .ok()
            .and_then(|kind| kind.GetUINT64(&MF_MT_FRAME_SIZE).ok())
            .map(|size| ((size >> 32) as u32, size as u32));
        let visible = crate::crop::visible_area(decoded, aperture, native);
        let stride = current
            .GetUINT32(&MF_MT_DEFAULT_STRIDE)
            .ok()
            .map(|value| value as i32);
        Ok((visible, decoded, stride))
    }

    /// Moves to `us`. Media sources land on the key frame at or before it, so
    /// the first pictures after a seek can be earlier than asked; the engine
    /// skips those.
    pub fn seek(&mut self, us: i64) -> windows::core::Result<()> {
        unsafe {
            let mut position = PROPVARIANT::default();
            let inner = &mut *position.Anonymous.Anonymous;
            inner.vt = VT_I8;
            inner.Anonymous.hVal = us.max(0) * 10;
            self.reader.SetCurrentPosition(&GUID::zeroed(), &position)?;
        }
        self.audio_ended = self.audio_stream.is_none();
        self.video_ended = self.video_stream.is_none();
        Ok(())
    }

    /// Reads the next sample of whichever stream has one. Blocks until there is
    /// one, which for a network source can take a while.
    pub fn read(&mut self) -> windows::core::Result<Item> {
        if self.audio_ended && self.video_ended {
            return Ok(Item::End);
        }
        unsafe {
            let mut actual = 0u32;
            let mut flags = 0u32;
            let mut stamp = 0i64;
            let mut sample = None;
            self.reader.ReadSample(
                MF_SOURCE_READER_ANY_STREAM.0 as u32,
                0,
                Some(&mut actual),
                Some(&mut flags),
                Some(&mut stamp),
                Some(&mut sample),
            )?;
            if flags & MF_SOURCE_READERF_ENDOFSTREAM.0 as u32 != 0 {
                if Some(actual) == self.audio_stream {
                    self.audio_ended = true;
                }
                if Some(actual) == self.video_stream {
                    self.video_ended = true;
                }
                if self.audio_ended && self.video_ended {
                    return Ok(Item::End);
                }
            }
            if flags & MF_SOURCE_READERF_CURRENTMEDIATYPECHANGED.0 as u32 != 0
                && Some(actual) == self.video_stream
            {
                let (visible, decoded, stride) = Self::video_geometry(&self.reader, actual)?;
                self.visible = visible;
                self.decoded = decoded;
                self.width = visible.2;
                self.height = visible.3;
                self.stride = stride;
            }
            let Some(sample) = sample else {
                return Ok(Item::Nothing);
            };
            let pts_us = stamp / 10;
            let buffer = sample.ConvertToContiguousBuffer()?;
            if Some(actual) == self.audio_stream {
                let mut data = std::ptr::null_mut();
                let mut length = 0u32;
                buffer.Lock(&mut data, None, Some(&mut length))?;
                let floats = std::slice::from_raw_parts(data as *const f32, length as usize / 4);
                let samples = floats.to_vec();
                buffer.Unlock()?;
                return Ok(Item::Audio { pts_us, samples });
            }
            if Some(actual) == self.video_stream {
                let (left, top, width, height) = (
                    self.visible.0 as isize,
                    self.visible.1 as isize,
                    self.visible.2 as usize,
                    self.visible.3 as usize,
                );
                let decoded_height = self.decoded.1 as isize;
                let rgba = if let Ok(two_d) = buffer.cast::<IMF2DBuffer>() {
                    let mut scanline0 = std::ptr::null_mut();
                    let mut pitch = 0i32;
                    two_d.Lock2D(&mut scanline0, &mut pitch)?;
                    let origin = scanline0.offset(top * pitch as isize + left * 4);
                    let rgba = bgrx_rows_to_rgba(origin, pitch as isize, width, height);
                    two_d.Unlock2D()?;
                    rgba
                } else {
                    // A flat buffer: the stride the type reported says which
                    // way up it is. Negative is bottom-up (the first byte is
                    // the last row), which is also what Windows assumes of an
                    // RGB32 type that does not say.
                    let mut data = std::ptr::null_mut();
                    buffer.Lock(&mut data, None, None)?;
                    let stride = self.stride.unwrap_or(-(self.decoded.0 as i32 * 4));
                    let top_row = top;
                    let top = if stride < 0 {
                        data.offset((decoded_height - 1) * -(stride as isize))
                    } else {
                        data
                    };
                    let origin = top.offset(top_row * stride as isize + left * 4);
                    let rgba = bgrx_rows_to_rgba(origin, stride as isize, width, height);
                    buffer.Unlock()?;
                    rgba
                };
                return Ok(Item::Video {
                    pts_us,
                    width: self.width,
                    height: self.height,
                    rgba,
                });
            }
            Ok(Item::Nothing)
        }
    }
}
