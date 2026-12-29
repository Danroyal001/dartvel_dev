/// No texted-code reader: a platform with neither the web nor dart:ffi.
library;

import 'sms_code_reader.dart';

DVSmsCodeSource dvPlatformSmsCodeSource() => const DVNoSmsCodeSource();
