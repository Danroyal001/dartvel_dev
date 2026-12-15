# dartvel_media_windows

Windows media for Dartvel: playback (Media Foundation decoding, WASAPI sound,
picture and sound kept together), the screen (GDI), cameras (Media Foundation
capture sources), JPEG photos and H.264 MP4 recording, behind a small C ABI
(`src/lib.rs`, `dvwm_*`) that `lib/src/platform/windows/windows_media_ffi.dart`
and `windows_capture_ffi.dart` reach through `dart:ffi`. It is built into a
Windows app by this package's build hook (`hook/build.dart`, `cargo build
--release`); a build machine without `cargo` builds the app without it.

What is where:

- `src/core.rs`: the player's state machine (which picture is on screen, what
  position is reported, when the speaker starts, what a seek does, when the end
  has been reached) with no Windows in it. `audio_timeline.rs`, `clock.rs`,
  `video_queue.rs`, `events.rs`, `frame.rs`, `jpeg.rs`, `camera_modes.rs` are the
  other pure parts. All of it is unit-tested on any host: `cargo test`.
- `src/win/`: the Windows glue (compiled on Windows only): `decoder.rs` (source
  reader), `audio_out.rs` (WASAPI), `engine.rs` (the thread a player lives on),
  `devices.rs`, `screen.rs`, `camera.rs`, `capture.rs`, `mp4.rs` (sink writer),
  `recorder.rs`. Type-checked from any host with `cargo check --target
  x86_64-pc-windows-msvc`.
- `tests/live_windows.rs`: runs on Windows only (it needs Media Foundation):
  makes a real MP4 with Windows' own H.264 and AAC encoders, decodes it, plays
  it through the whole player, records and reads the recording back.
- `examples/make_clip.rs`: writes the test clip the Windows build job plays.

## Which backend, and why

Media Foundation is part of Windows (a desktop edition has it; Windows Server
needs the Server-Media-Foundation feature; the "N" editions need Microsoft's
Media Feature Pack). Nothing is installed with the app and nothing is
redistributed, so there is no codec licence to carry: H.264, AAC and MP3 are the
operating system's own, licensed with Windows. The alternatives were a bundled
libmpv or FFmpeg DLL (LGPL or GPL terms, patent-encumbered codecs shipped by us)
and GStreamer (a large redistributable that is not on Windows by default); the
cost of choosing Media Foundation is that HLS/DASH, DRM and the exotic codecs
(VP9, AV1, HEVC need Microsoft's store extensions) are not played.

## Licences of what is compiled in

- `windows` (windows-rs, Microsoft): MIT OR Apache-2.0. The MIT text:

        MIT License
    
        Copyright (c) Microsoft Corporation.
    
        Permission is hereby granted, free of charge, to any person obtaining a copy
        of this software and associated documentation files (the "Software"), to deal
        in the Software without restriction, including without limitation the rights
        to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
        copies of the Software, and to permit persons to whom the Software is
        furnished to do so, subject to the following conditions:
    
        The above copyright notice and this permission notice shall be included in all
        copies or substantial portions of the Software.
    
        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
        IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
        FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
        AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
        LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
        OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
        SOFTWARE

- `jpeg-encoder` (Volker Ströbel): MIT OR Apache-2.0. The MIT text:

    Copyright (c) 2021 Volker Ströbel <volkerstroebel@mysurdity.de>
    
    Permission is hereby granted, free of charge, to any
    person obtaining a copy of this software and associated
    documentation files (the "Software"), to deal in the
    Software without restriction, including without
    limitation the rights to use, copy, modify, merge,
    publish, distribute, sublicense, and/or sell copies of
    the Software, and to permit persons to whom the Software
    is furnished to do so, subject to the following
    conditions:
    
    The above copyright notice and this permission notice
    shall be included in all copies or substantial portions
    of the Software.
    
    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF
    ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED
    TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A
    PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT
    SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY
    CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
    OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR
    IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
    DEALINGS IN THE SOFTWARE.
This crate itself is MIT.
