/// The SMS User Consent API on Android, over JNI; nothing elsewhere.
library;

import 'dart:io' show Platform;

import 'sms_code_android_jni.dart';
import 'sms_code_reader.dart';

DVSmsCodeSource dvPlatformSmsCodeSource() =>
    Platform.isAndroid ? DVAndroidSmsConsentSource() : const DVNoSmsCodeSource();
