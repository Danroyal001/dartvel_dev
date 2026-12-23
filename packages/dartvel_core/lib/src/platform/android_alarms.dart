/// The Java classes `dartvel build android` writes for `DV.Platform.alarms`,
/// by their JNI names.
///
/// One constant read by both halves -- the CLI that writes the class and the
/// Flutter runtime that looks it up -- because a name spelled twice is a
/// lookup that answers ClassNotFound for ever, which is also what an APK
/// built without alarms answers.
library;

const String dvAndroidAlarmsClass = 'dev/dartvel/jni/DartvelAlarms';
const String dvAndroidAlarmReceiverClass = 'dev/dartvel/jni/DartvelAlarmReceiver';
