/// Names the Android calls bridge is reached by, shared by the build that
/// writes it and the Dart backend that calls it, so neither spells them a
/// second time.
library dartvel.calls.call_names;

/// The generated Java class, in JNI's slash form.
const String dvAndroidCallsBridgeClass = 'dev/dartvel/jni/DartvelCalls';

/// The WebRTC library the generated project depends on for `dartvel.calls`.
///
/// Google stopped publishing WebRTC for Android to Maven in 2022; Stream's
/// build of the same `org.webrtc` sources is the maintained one on Maven
/// Central (Apache 2.0). 1.3.10 is the newest there as of 2026-12-20.
const String dvAndroidWebrtcLibrary = 'io.getstream:stream-webrtc-android:1.3.10';
