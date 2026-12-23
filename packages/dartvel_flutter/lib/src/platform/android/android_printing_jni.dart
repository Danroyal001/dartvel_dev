/// `printing.print` and `printing.toFile` on Android, through the Java class
/// `dartvel build android` writes (see the CLI's android_printing.dart).
///
/// The pages are written to the application's cache directory and their
/// paths handed over, rather than marshalled as JNI byte arrays one by one:
/// a file is what BitmapFactory decodes, and a page is not copied twice.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File;
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart' show dvAndroidPrintingClass;
import 'package:jni/jni.dart';

import 'android_kiosk_jni.dart' show DVAndroidActivities;
import 'generated/android/app/Activity.dart';

/// The Android print bindings.
class DVAndroidPrinting {
  const DVAndroidPrinting._();

  static JClass? _class;

  /// Why the class could not be found, when it could not.
  static String? lastFailure;

  /// How long the dialog may stay open before the wait gives up. Long: a
  /// person choosing a printer and paper takes as long as they take.
  static const Duration _patience = Duration(minutes: 30);

  static void register(void Function(String, FutureOr<Object?> Function(Object?)) bind) {
    try {
      _class = JClass.forName(dvAndroidPrintingClass);
      lastFailure = null;
    } on Object catch (error) {
      _class = null;
      lastFailure = 'the class $dvAndroidPrintingClass is not in this application ($error). '
          '`dartvel build android` writes it; an APK built with plain `flutter build` has no '
          'print adapter for the system dialog to call.';
    }
    // Registered either way, so the call says what is missing rather than
    // reading as a platform with no printing.
    bind('printing.print', (Object? arguments) => _print(arguments));
    bind('printing.toFile', (Object? arguments) => _toFile(arguments));
  }

  static JClass _bridge() {
    final JClass? found = _class;
    if (found != null) return found;
    throw StateError(lastFailure ?? 'the Android printing class was never looked up.');
  }

  static Activity _activity() {
    final Activity? activity = DVAndroidActivities.current;
    if (activity == null) {
      throw StateError('No Activity is in front, and the print dialog needs one to open over.');
    }
    return activity;
  }

  /// Writes [pages] into the cache directory and answers their paths, one
  /// per line.
  static Future<String> _stage(JClass bridge, Activity activity, List<Uint8List> pages) async {
    final JString? scratch = bridge
        .staticMethodId('scratch', '(Landroid/app/Activity;)Ljava/lang/String;')
        .callNullable(bridge, JString.type, <dynamic>[activity]);
    if (scratch == null) throw StateError('Android gave no cache directory to put the pages in.');
    final Directory directory = Directory('${scratch.toDartString(releaseOriginal: true)}/dartvel-print')
      ..createSync(recursive: true);
    final String stamp = '${DateTime.now().microsecondsSinceEpoch}';
    final List<String> paths = <String>[];
    for (int index = 0; index < pages.length; index++) {
      final File file = File('${directory.path}/$stamp-$index.png');
      await file.writeAsBytes(pages[index], flush: true);
      paths.add(file.path);
    }
    return paths.join('\n');
  }

  static List<Uint8List> _pagesIn(Map<Object?, Object?> map) => <Uint8List>[
        if (map['pages'] is List)
          for (final Object? page in map['pages']! as List) if (page is Uint8List) page,
      ];

  static Future<Object?> _print(Object? arguments) async {
    final Map<Object?, Object?> map = arguments is Map ? arguments : const <Object?, Object?>{};
    final JClass bridge = _bridge();
    final Activity activity = _activity();
    final List<Uint8List> pages = _pagesIn(map);
    final String paths = await _stage(bridge, activity, pages);
    final String title = '${map['title'] ?? 'Document'}';
    final int id = bridge
        .staticMethodId('print', '(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)I')
        .call(bridge, jint.type, <dynamic>[activity, title.toJString(), paths.toJString()]);
    final JStaticMethodId poll = bridge.staticMethodId('poll', '(I)Ljava/lang/String;');
    final DateTime deadline = DateTime.now().add(_patience);
    Duration gap = const Duration(milliseconds: 50);
    try {
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(gap);
        final JString? answer = poll.callNullable(bridge, JString.type, <dynamic>[id]);
        if (answer != null) {
          final Object? decoded = jsonDecode(answer.toDartString(releaseOriginal: true));
          if (decoded is Map && decoded['error'] != null) {
            throw StateError('Android could not print: ${decoded['error']}');
          }
          return decoded;
        }
        if (gap < const Duration(milliseconds: 500)) gap = gap * 2;
      }
      throw StateError('The print dialog never closed.');
    } finally {
      for (final String path in paths.split('\n')) {
        final File file = File(path);
        if (path.isNotEmpty && file.existsSync()) file.deleteSync();
      }
    }
  }

  static Future<Object?> _toFile(Object? arguments) async {
    final Map<Object?, Object?> map = arguments is Map ? arguments : const <Object?, Object?>{};
    final String path = '${map['path'] ?? ''}';
    if (path.isEmpty) throw ArgumentError('printing.toFile needs a path.');
    final JClass bridge = _bridge();
    final List<Uint8List> pages = _pagesIn(map);
    final String paths = await _stage(bridge, _activity(), pages);
    try {
      final JString? failure = bridge
          .staticMethodId('writePdf', '(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;')
          .callNullable(bridge, JString.type,
              <dynamic>[path.toJString(), '${map['title'] ?? ''}'.toJString(), paths.toJString()]);
      if (failure != null) {
        throw StateError('Android could not write the PDF: ${failure.toDartString(releaseOriginal: true)}');
      }
      return <String, Object?>{'pages': pages.length};
    } finally {
      for (final String staged in paths.split('\n')) {
        final File file = File(staged);
        if (staged.isNotEmpty && file.existsSync()) file.deleteSync();
      }
    }
  }
}
