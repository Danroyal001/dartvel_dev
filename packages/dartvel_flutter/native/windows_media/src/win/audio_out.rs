//! A speaker, through WASAPI in shared mode.
//!
//! Shared mode, not exclusive: Media-Bits plays under a sound desk's other
//! programs and must not lock the device. The engine converts whatever format
//! it is given, so the player always writes 32-bit float stereo and Windows
//! does the rest.

use windows::core::Result;
use windows::Win32::Media::Audio::{
    IAudioClient, IAudioRenderClient, AUDCLNT_SHAREMODE_SHARED, AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM,
    AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY, WAVEFORMATEX,
};
use windows::Win32::System::Com::CLSCTX_ALL;

use super::devices;

/// `WAVE_FORMAT_IEEE_FLOAT`: 32-bit float samples.
const WAVE_FORMAT_IEEE_FLOAT: u16 = 3;

/// Buffer length asked of the device: long enough that a decoder that is a
/// little slow does not crackle, short enough that a seek or a pause is heard
/// at once.
const BUFFER_100NS: i64 = 2_000_000; // 200 ms

pub struct AudioOut {
    client: IAudioClient,
    render: IAudioRenderClient,
    buffer_frames: u32,
    channels: usize,
    started: bool,
}

impl AudioOut {
    pub fn open(device_id: Option<&str>, rate: u32, channels: u16) -> Result<Self> {
        unsafe {
            let device = devices::open(device_id, false)?;
            let client: IAudioClient = device.Activate(CLSCTX_ALL, None)?;
            let block = channels * 4;
            let format = WAVEFORMATEX {
                wFormatTag: WAVE_FORMAT_IEEE_FLOAT,
                nChannels: channels,
                nSamplesPerSec: rate,
                nAvgBytesPerSec: rate * block as u32,
                nBlockAlign: block,
                wBitsPerSample: 32,
                cbSize: 0,
            };
            client.Initialize(
                AUDCLNT_SHAREMODE_SHARED,
                AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM | AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY,
                BUFFER_100NS,
                0,
                &format,
                None,
            )?;
            let buffer_frames = client.GetBufferSize()?;
            let render: IAudioRenderClient = client.GetService()?;
            Ok(Self {
                client,
                render,
                buffer_frames,
                channels: channels as usize,
                started: false,
            })
        }
    }

    pub fn buffer_frames(&self) -> u32 {
        self.buffer_frames
    }

    /// Frames written and not yet played.
    pub fn padding_frames(&self) -> Result<u32> {
        unsafe { self.client.GetCurrentPadding() }
    }

    /// Frames that can be written now.
    pub fn writable_frames(&self) -> Result<u32> {
        Ok(self.buffer_frames.saturating_sub(self.padding_frames()?))
    }

    /// Writes interleaved samples; `samples.len()` must be a whole number of
    /// frames and no more than [`writable_frames`](Self::writable_frames).
    pub fn write(&mut self, samples: &[f32]) -> Result<()> {
        let frames = (samples.len() / self.channels) as u32;
        if frames == 0 {
            return Ok(());
        }
        unsafe {
            let target = self.render.GetBuffer(frames)?;
            std::ptr::copy_nonoverlapping(samples.as_ptr(), target as *mut f32, samples.len());
            self.render.ReleaseBuffer(frames, 0)
        }
    }

    pub fn start(&mut self) -> Result<()> {
        if !self.started {
            unsafe { self.client.Start()? };
            self.started = true;
        }
        Ok(())
    }

    pub fn stop(&mut self) -> Result<()> {
        if self.started {
            unsafe { self.client.Stop()? };
            self.started = false;
        }
        Ok(())
    }

    /// Empties the device's buffer. Only valid while stopped.
    pub fn reset(&mut self) -> Result<()> {
        unsafe { self.client.Reset() }
    }

    pub fn is_started(&self) -> bool {
        self.started
    }
}

impl Drop for AudioOut {
    fn drop(&mut self) {
        let _ = self.stop();
    }
}
