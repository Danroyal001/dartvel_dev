//! Webcams and capture cards, through Media Foundation's capture sources.

use windows::core::{Interface, PWSTR};
use windows::Win32::Media::MediaFoundation::{
    IMFActivate, IMFAttributes, IMFMediaSource, IMFSourceReader, MFCreateAttributes,
    MFCreateMediaType, MFCreateSourceReaderFromMediaSource, MFEnumDeviceSources, MFMediaType_Video,
    MFVideoFormat_RGB32, MFVideoInterlace_Progressive, MF_DEVSOURCE_ATTRIBUTE_FRIENDLY_NAME,
    MF_DEVSOURCE_ATTRIBUTE_SOURCE_TYPE, MF_DEVSOURCE_ATTRIBUTE_SOURCE_TYPE_VIDCAP_GUID,
    MF_DEVSOURCE_ATTRIBUTE_SOURCE_TYPE_VIDCAP_SYMBOLIC_LINK, MF_E_INVALIDMEDIATYPE,
    MF_E_NO_MORE_TYPES, MF_MT_DEFAULT_STRIDE, MF_MT_FRAME_SIZE, MF_MT_INTERLACE_MODE,
    MF_MT_MAJOR_TYPE, MF_MT_SUBTYPE, MF_SOURCE_READER_ENABLE_VIDEO_PROCESSING,
    MF_SOURCE_READER_FIRST_VIDEO_STREAM,
};
use windows::Win32::System::Com::CoTaskMemFree;

use crate::camera_modes::best_mode;
use crate::frame::bgrx_rows_to_rgba;

#[derive(Debug, Clone, PartialEq)]
pub struct CameraDevice {
    /// The device's symbolic link: stable while it stays plugged into the same
    /// port.
    pub id: String,
    pub name: String,
}

fn pwstr_text(text: PWSTR) -> String {
    unsafe {
        let value = text.to_string().unwrap_or_default();
        CoTaskMemFree(Some(text.as_ptr() as *const _));
        value
    }
}

fn enumerate() -> windows::core::Result<Vec<IMFActivate>> {
    unsafe {
        let mut attributes: Option<IMFAttributes> = None;
        MFCreateAttributes(&mut attributes, 1)?;
        let attributes = attributes.expect("MFCreateAttributes succeeded");
        attributes.SetGUID(
            &MF_DEVSOURCE_ATTRIBUTE_SOURCE_TYPE,
            &MF_DEVSOURCE_ATTRIBUTE_SOURCE_TYPE_VIDCAP_GUID,
        )?;
        let mut list: *mut Option<IMFActivate> = std::ptr::null_mut();
        let mut count = 0u32;
        MFEnumDeviceSources(&attributes, &mut list, &mut count)?;
        let mut found = Vec::with_capacity(count as usize);
        for index in 0..count as usize {
            if let Some(activate) = (*list.add(index)).take() {
                found.push(activate);
            }
        }
        CoTaskMemFree(Some(list as *const _));
        Ok(found)
    }
}

fn text_of(activate: &IMFActivate, key: &windows::core::GUID) -> String {
    unsafe {
        let mut value = PWSTR::null();
        let mut length = 0u32;
        match activate.GetAllocatedString(key, &mut value, &mut length) {
            Ok(()) => pwstr_text(value),
            Err(_) => String::new(),
        }
    }
}

/// The cameras plugged in.
pub fn list() -> windows::core::Result<Vec<CameraDevice>> {
    Ok(enumerate()?
        .iter()
        .map(|activate| CameraDevice {
            id: text_of(
                activate,
                &MF_DEVSOURCE_ATTRIBUTE_SOURCE_TYPE_VIDCAP_SYMBOLIC_LINK,
            ),
            name: text_of(activate, &MF_DEVSOURCE_ATTRIBUTE_FRIENDLY_NAME),
        })
        .collect())
}

/// An open camera, read one picture at a time.
pub struct CameraReader {
    activate: IMFActivate,
    reader: IMFSourceReader,
    width: u32,
    height: u32,
    stride: Option<i32>,
}

// SAFETY: made and used on the capture thread only.
unsafe impl Send for CameraReader {}

impl CameraReader {
    pub fn open(id: &str, limit_width: u32, limit_height: u32) -> Result<Self, String> {
        let describe = |error: windows::core::Error| super::describe(&error);
        unsafe {
            let activate = enumerate()
                .map_err(describe)?
                .into_iter()
                .find(|activate| {
                    id.is_empty()
                        || text_of(
                            activate,
                            &MF_DEVSOURCE_ATTRIBUTE_SOURCE_TYPE_VIDCAP_SYMBOLIC_LINK,
                        ) == id
                })
                .ok_or_else(|| format!("no camera {id:?} is plugged in"))?;
            let source: IMFMediaSource = activate.ActivateObject().map_err(describe)?;
            let mut attributes: Option<IMFAttributes> = None;
            MFCreateAttributes(&mut attributes, 1).map_err(describe)?;
            let attributes = attributes.expect("MFCreateAttributes succeeded");
            attributes
                .SetUINT32(&MF_SOURCE_READER_ENABLE_VIDEO_PROCESSING, 1)
                .map_err(describe)?;
            let reader =
                MFCreateSourceReaderFromMediaSource(&source, &attributes).map_err(describe)?;
            let stream = MF_SOURCE_READER_FIRST_VIDEO_STREAM.0 as u32;

            // The modes the camera offers, and the one to use.
            let mut modes: Vec<(u32, u32)> = Vec::new();
            let mut native = Vec::new();
            for index in 0..256u32 {
                match reader.GetNativeMediaType(stream, index) {
                    Ok(kind) => {
                        let size = kind.GetUINT64(&MF_MT_FRAME_SIZE).unwrap_or(0);
                        modes.push(((size >> 32) as u32, size as u32));
                        native.push(kind);
                    }
                    Err(error) if error.code() == MF_E_NO_MORE_TYPES => break,
                    Err(error) => return Err(describe(error)),
                }
            }
            if let Some(index) = best_mode(&modes, limit_width, limit_height) {
                // Choosing the camera's own mode first, then asking for RGB.
                let _ = reader.SetCurrentMediaType(stream, None, &native[index]);
            }
            let wanted = MFCreateMediaType().map_err(describe)?;
            wanted
                .SetGUID(&MF_MT_MAJOR_TYPE, &MFMediaType_Video)
                .map_err(describe)?;
            wanted
                .SetGUID(&MF_MT_SUBTYPE, &MFVideoFormat_RGB32)
                .map_err(describe)?;
            wanted
                .SetUINT32(&MF_MT_INTERLACE_MODE, MFVideoInterlace_Progressive.0 as u32)
                .map_err(describe)?;
            reader
                .SetCurrentMediaType(stream, None, &wanted)
                .map_err(|error| {
                    if error.code() == MF_E_INVALIDMEDIATYPE {
                        "this camera's picture could not be turned into RGB".to_string()
                    } else {
                        describe(error)
                    }
                })?;
            let current = reader.GetCurrentMediaType(stream).map_err(describe)?;
            let size = current.GetUINT64(&MF_MT_FRAME_SIZE).map_err(describe)?;
            let stride = current
                .GetUINT32(&MF_MT_DEFAULT_STRIDE)
                .ok()
                .map(|value| value as i32);
            Ok(Self {
                activate,
                reader,
                width: (size >> 32) as u32,
                height: size as u32,
                stride,
            })
        }
    }

    /// The next picture as RGBA, with its size. Blocks until the camera has one.
    pub fn read(&mut self) -> Result<Option<(u32, u32, Vec<u8>)>, String> {
        let describe = |error: windows::core::Error| super::describe(&error);
        unsafe {
            let mut flags = 0u32;
            let mut sample = None;
            self.reader
                .ReadSample(
                    MF_SOURCE_READER_FIRST_VIDEO_STREAM.0 as u32,
                    0,
                    None,
                    Some(&mut flags),
                    None,
                    Some(&mut sample),
                )
                .map_err(describe)?;
            let Some(sample) = sample else {
                return Ok(None);
            };
            let buffer = sample.ConvertToContiguousBuffer().map_err(describe)?;
            let (width, height) = (self.width as usize, self.height as usize);
            let rgba = if let Ok(two_d) =
                buffer.cast::<windows::Win32::Media::MediaFoundation::IMF2DBuffer>()
            {
                let mut scanline0 = std::ptr::null_mut();
                let mut pitch = 0i32;
                two_d.Lock2D(&mut scanline0, &mut pitch).map_err(describe)?;
                let rgba = bgrx_rows_to_rgba(scanline0, pitch as isize, width, height);
                two_d.Unlock2D().map_err(describe)?;
                rgba
            } else {
                let mut data = std::ptr::null_mut();
                buffer.Lock(&mut data, None, None).map_err(describe)?;
                let stride = self.stride.unwrap_or(-(width as i32 * 4));
                let top = if stride < 0 {
                    data.offset((height as isize - 1) * -(stride as isize))
                } else {
                    data
                };
                let rgba = bgrx_rows_to_rgba(top, stride as isize, width, height);
                buffer.Unlock().map_err(describe)?;
                rgba
            };
            Ok(Some((self.width, self.height, rgba)))
        }
    }
}

impl Drop for CameraReader {
    fn drop(&mut self) {
        unsafe {
            let _ = self.activate.ShutdownObject();
        }
    }
}
