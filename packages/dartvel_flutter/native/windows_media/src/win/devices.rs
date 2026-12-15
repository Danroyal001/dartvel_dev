//! Audio endpoints: what the speakers and microphones are called and which one
//! Windows would use by default.

use windows::core::{Result, PCWSTR};
use windows::Win32::Devices::FunctionDiscovery::PKEY_Device_FriendlyName;
use windows::Win32::Media::Audio::{
    eCapture, eConsole, eRender, IMMDevice, IMMDeviceEnumerator, MMDeviceEnumerator,
    DEVICE_STATE_ACTIVE,
};
use windows::Win32::System::Com::StructuredStorage::PropVariantClear;
use windows::Win32::System::Com::{CoCreateInstance, CoTaskMemFree, CLSCTX_ALL, STGM_READ};

#[derive(Debug, Clone, PartialEq)]
pub struct AudioDevice {
    pub id: String,
    pub name: String,
    pub is_default: bool,
}

fn enumerator() -> Result<IMMDeviceEnumerator> {
    unsafe { CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL) }
}

fn id_of(device: &IMMDevice) -> Result<String> {
    unsafe {
        let raw = device.GetId()?;
        let id = raw.to_string().unwrap_or_default();
        CoTaskMemFree(Some(raw.as_ptr() as *const _));
        Ok(id)
    }
}

fn name_of(device: &IMMDevice) -> String {
    unsafe {
        let Ok(store) = device.OpenPropertyStore(STGM_READ) else {
            return String::new();
        };
        let Ok(mut value) = store.GetValue(&PKEY_Device_FriendlyName) else {
            return String::new();
        };
        let name = value
            .Anonymous
            .Anonymous
            .Anonymous
            .pwszVal
            .to_string()
            .unwrap_or_default();
        let _ = PropVariantClear(&mut value);
        name
    }
}

/// Every active speaker (or microphone, with `capture`), the default marked.
pub fn list(capture: bool) -> Result<Vec<AudioDevice>> {
    unsafe {
        let enumerator = enumerator()?;
        let flow = if capture { eCapture } else { eRender };
        let default_id = enumerator
            .GetDefaultAudioEndpoint(flow, eConsole)
            .ok()
            .and_then(|device| id_of(&device).ok());
        let collection = enumerator.EnumAudioEndpoints(flow, DEVICE_STATE_ACTIVE)?;
        let count = collection.GetCount()?;
        let mut devices = Vec::with_capacity(count as usize);
        for index in 0..count {
            let device = collection.Item(index)?;
            let id = id_of(&device)?;
            devices.push(AudioDevice {
                name: name_of(&device),
                is_default: default_id.as_deref() == Some(id.as_str()),
                id,
            });
        }
        Ok(devices)
    }
}

/// The device with `id`, or the default speaker (or microphone) when `id` is
/// `None`. An id that is no longer there is an error: playing on the wrong
/// speaker is worse than saying so.
pub fn open(id: Option<&str>, capture: bool) -> Result<IMMDevice> {
    unsafe {
        let enumerator = enumerator()?;
        match id {
            Some(id) => {
                let wide: Vec<u16> = id.encode_utf16().chain(std::iter::once(0)).collect();
                enumerator.GetDevice(PCWSTR(wide.as_ptr()))
            }
            None => enumerator
                .GetDefaultAudioEndpoint(if capture { eCapture } else { eRender }, eConsole),
        }
    }
}
