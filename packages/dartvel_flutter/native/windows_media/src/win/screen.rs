//! The screen, as pictures.
//!
//! GDI's `BitBlt` from the desktop: slower than the DXGI duplication API
//! (about 15 to 30 pictures a second at 1080p on a laptop) but it works on every
//! Windows machine, with or without a graphics card, under a remote desktop and
//! in a virtual machine, which is where a church's screen-sharing laptop and a
//! build machine alike are. It needs a desktop to look at: in a service
//! session (no desktop) it fails, and says so.

use std::mem::size_of;

use windows::core::BOOL;
use windows::Win32::Foundation::{LPARAM, RECT};
use windows::Win32::Graphics::Gdi::{
    BitBlt, CreateCompatibleBitmap, CreateCompatibleDC, DeleteDC, DeleteObject,
    EnumDisplayMonitors, GetDC, GetDIBits, GetMonitorInfoW, ReleaseDC, SelectObject, BITMAPINFO,
    BITMAPINFOHEADER, CAPTUREBLT, DIB_RGB_COLORS, HDC, HMONITOR, MONITORINFO, MONITORINFOEXW,
    SRCCOPY,
};
use windows::Win32::UI::WindowsAndMessaging::{
    DrawIconEx, GetCursorInfo, CURSORINFO, CURSOR_SHOWING, DI_NORMAL,
};

#[derive(Debug, Clone, PartialEq)]
pub struct Monitor {
    /// Windows' own name for it: `\\.\DISPLAY2`.
    pub device: String,
    pub left: i32,
    pub top: i32,
    pub width: i32,
    pub height: i32,
    pub primary: bool,
}

unsafe extern "system" fn collect(
    monitor: HMONITOR,
    _hdc: HDC,
    _rect: *mut RECT,
    data: LPARAM,
) -> BOOL {
    let list = &mut *(data.0 as *mut Vec<Monitor>);
    let mut info = MONITORINFOEXW::default();
    info.monitorInfo.cbSize = size_of::<MONITORINFOEXW>() as u32;
    if GetMonitorInfoW(
        monitor,
        &mut info as *mut MONITORINFOEXW as *mut MONITORINFO,
    )
    .as_bool()
    {
        let rect = info.monitorInfo.rcMonitor;
        let name_len = info.szDevice.iter().position(|c| *c == 0).unwrap_or(32);
        list.push(Monitor {
            device: String::from_utf16_lossy(&info.szDevice[..name_len]),
            left: rect.left,
            top: rect.top,
            width: rect.right - rect.left,
            height: rect.bottom - rect.top,
            primary: info.monitorInfo.dwFlags & 1 != 0,
        });
    }
    BOOL(1)
}

/// The monitors on the desktop this thread is on.
pub fn monitors() -> Vec<Monitor> {
    let mut list: Vec<Monitor> = Vec::new();
    unsafe {
        let _ = EnumDisplayMonitors(
            None,
            None,
            Some(collect),
            LPARAM(&mut list as *mut _ as isize),
        );
    }
    list
}

/// A reusable grab of one rectangle of the desktop.
pub struct Grabber {
    left: i32,
    top: i32,
    width: i32,
    height: i32,
    screen: HDC,
    memory: HDC,
    bitmap: windows::Win32::Graphics::Gdi::HBITMAP,
    cursor: bool,
}

// SAFETY: a grabber is made and used on one thread (the capture thread).
unsafe impl Send for Grabber {}

impl Grabber {
    pub fn new(left: i32, top: i32, width: i32, height: i32, cursor: bool) -> Result<Self, String> {
        if width <= 0 || height <= 0 {
            return Err(format!("a {width}x{height} area has nothing to grab"));
        }
        unsafe {
            let screen = GetDC(None);
            if screen.is_invalid() {
                return Err("the desktop could not be opened (no desktop in this session)".into());
            }
            let memory = CreateCompatibleDC(Some(screen));
            let bitmap = CreateCompatibleBitmap(screen, width, height);
            if memory.is_invalid() || bitmap.is_invalid() {
                ReleaseDC(None, screen);
                return Err("a bitmap for the screen could not be made".into());
            }
            SelectObject(memory, bitmap.into());
            Ok(Self {
                left,
                top,
                width,
                height,
                screen,
                memory,
                bitmap,
                cursor,
            })
        }
    }

    /// The area as BGRA rows, top first, opaque.
    pub fn grab(&mut self) -> Result<Vec<u8>, String> {
        unsafe {
            BitBlt(
                self.memory,
                0,
                0,
                self.width,
                self.height,
                Some(self.screen),
                self.left,
                self.top,
                SRCCOPY | CAPTUREBLT,
            )
            .map_err(|error| format!("BitBlt: {}", super::describe(&error)))?;
            if self.cursor {
                let mut info = CURSORINFO {
                    cbSize: size_of::<CURSORINFO>() as u32,
                    ..Default::default()
                };
                if GetCursorInfo(&mut info).is_ok() && info.flags == CURSOR_SHOWING {
                    let _ = DrawIconEx(
                        self.memory,
                        info.ptScreenPos.x - self.left,
                        info.ptScreenPos.y - self.top,
                        info.hCursor.into(),
                        0,
                        0,
                        0,
                        None,
                        DI_NORMAL,
                    );
                }
            }
            let mut header = BITMAPINFO::default();
            header.bmiHeader = BITMAPINFOHEADER {
                biSize: size_of::<BITMAPINFOHEADER>() as u32,
                biWidth: self.width,
                // Negative: rows top first.
                biHeight: -self.height,
                biPlanes: 1,
                biBitCount: 32,
                biCompression: 0,
                ..Default::default()
            };
            let mut pixels = vec![0u8; (self.width * self.height * 4) as usize];
            let lines = GetDIBits(
                self.memory,
                self.bitmap,
                0,
                self.height as u32,
                Some(pixels.as_mut_ptr() as *mut _),
                &mut header,
                DIB_RGB_COLORS,
            );
            if lines == 0 {
                return Err("the screen's pixels could not be read".into());
            }
            Ok(pixels)
        }
    }
}

impl Drop for Grabber {
    fn drop(&mut self) {
        unsafe {
            let _ = DeleteObject(self.bitmap.into());
            let _ = DeleteDC(self.memory);
            ReleaseDC(None, self.screen);
        }
    }
}
