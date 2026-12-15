/// The Windows media backend's own types: the speakers, the player and the
/// library file, for an app that lets the operator choose a speaker or wants to
/// read what the player decoded and heard.
///
/// Native only: it imports `dart:ffi`. Import it behind a conditional import
/// (`if (dart.library.ffi)`) in an app that also builds for the web. Playback
/// itself needs none of this: `DVBox.video` and `DVMediaController` use the
/// player once the platform bindings have registered it.
library dartvel_flutter.windows_media;

export 'src/platform/windows/windows_capture_ffi.dart' show DVWindowsCamera, DVWindowsFrameEncoder;
export 'src/platform/windows/windows_media_ffi.dart'
    show DVAudioOutput, DVWindowsMedia, DVWindowsMediaLibrary, DVWindowsPlayer;
