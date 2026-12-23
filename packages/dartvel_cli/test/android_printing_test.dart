import 'dart:io';

import 'package:dartvel_cli/src/build/android_printing.dart';
import 'package:test/test.dart';

/// The Java the Android print binding calls, and what keeps it in a release.
void main() {
  test('the class is where its JNI name says, so the lookup finds it', () {
    expect(dvAndroidPrintingPath, 'android/app/src/main/java/dev/dartvel/jni/DartvelPrinting.java');
    final String source = dvAndroidPrintingSource();
    expect(source, contains('package dev.dartvel.jni;'));
    expect(source, contains('public final class DartvelPrinting'));
  });

  test('every method the binding calls exists with the signature it uses', () {
    final String source = dvAndroidPrintingSource();
    // (Landroid/app/Activity;)Ljava/lang/String;
    expect(source, contains('public static String scratch(Activity activity)'));
    // (Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)I
    expect(source, contains('public static synchronized int print(final Activity activity, final String title, final String pages)'));
    // (I)Ljava/lang/String;
    expect(source, contains('public static synchronized String poll(int id)'));
    // (Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;
    expect(source, contains('public static String writePdf(String path, String title, String pages)'));
  });

  test('the dialog is the system one, through PrintManager', () {
    final String source = dvAndroidPrintingSource();
    expect(source, contains('getSystemService(Context.PRINT_SERVICE)'));
    expect(source, contains('extends PrintDocumentAdapter'));
    expect(source, contains('new PrintedPdfDocument(context, attributes)'));
  });

  test('keep rules are added once and kept beside the project\'s own', () {
    const String own = '-keep class com.example.Thing { *; }\n';
    final String once = dvAndroidJniKeepRules(own);
    expect(once, startsWith(own));
    expect(once, contains('-keep class dev.dartvel.jni.** { *; }'));
    expect(dvAndroidJniKeepRules(once), once);
    expect(dvAndroidJniKeepRules(''), contains('-keep class dev.dartvel.jni.**'));
  });

  test('the writer puts both files in the project', () {
    final Directory root = Directory.systemTemp.createTempSync('dv-print-');
    addTearDown(() => root.deleteSync(recursive: true));
    Directory('${root.path}/android/app').createSync(recursive: true);
    dvWriteAndroidPrinting(root.path);
    expect(File('${root.path}/$dvAndroidPrintingPath').readAsStringSync(), dvAndroidPrintingSource());
    expect(File('${root.path}/android/app/proguard-rules.pro').readAsStringSync(), contains('dev.dartvel.jni'));
  });
}
