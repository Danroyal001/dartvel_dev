/// One ABI in the package when `dartvel build android --arch` asks for one.
///
/// `--arch` hands Flutter `--target-platform android-<arch>`, so Flutter
/// compiles `libflutter.so` and `libapp.so` for that ABI alone. Gradle does
/// not know that: every plugin's prebuilt native library (`libdartjni.so`,
/// a camera or database plugin's `.so`) is still packed for each ABI the
/// plugin ships. An APK built for `arm` then claims arm64-v8a and x86_64 as
/// well, a 64-bit phone installs it as arm64, finds no `libflutter.so` there
/// and crashes on start.
///
/// So the build writes a block into the app module's build script that keeps
/// every other ABI's native libraries out of the package. It covers every
/// `.so` from every plugin, because it filters at packaging, after all of
/// them are merged. Without `--arch` the block is removed, and the build
/// packs every ABI as before.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

/// The Android ABI directory each `--arch` value builds.
const Map<String, String> dvAndroidAbiForArch = <String, String>{
  'arm': 'armeabi-v7a',
  'arm64': 'arm64-v8a',
  'x64': 'x86_64',
};

/// Every ABI directory a native library can be packed under.
const List<String> dvAndroidAbis = <String>[
  'armeabi-v7a',
  'arm64-v8a',
  'x86_64',
  'x86',
];

const String _start = '// dartvel.abi: start';
const String _end = '// dartvel.abi: end';

/// [gradle] (the app module's build script) packing native libraries for the
/// ABI [arch] builds alone, or for every ABI when [arch] is null.
String dvAndroidGradleWithAbi(
  String gradle, {
  required String? arch,
  required bool kotlinScript,
}) {
  final String stripped = _strip(gradle);
  if (arch == null) return stripped;
  final String? keep = dvAndroidAbiForArch[arch];
  if (keep == null) {
    throw ArgumentError.value(arch, 'arch', 'not an Android architecture');
  }
  final List<String> patterns = <String>[
    for (final String abi in dvAndroidAbis)
      if (abi != keep) '**/$abi/*.so',
  ];
  final String body = kotlinScript
      ? 'android {\n'
            '    packaging {\n'
            '        jniLibs {\n'
            '            excludes += setOf(${patterns.map((String x) => '"$x"').join(', ')})\n'
            '        }\n'
            '    }\n'
            '}\n'
      : 'android {\n'
            '    packagingOptions {\n'
            '        jniLibs {\n'
            '            excludes += [${patterns.map((String x) => "'$x'").join(', ')}]\n'
            '        }\n'
            '    }\n'
            '}\n';
  final String separator = stripped.endsWith('\n') ? '' : '\n';
  return '$stripped$separator\n$_start\n'
      '// Native libraries for $keep only: dartvel build --arch $arch. Written\n'
      '// by dartvel build; removed by a build without --arch.\n'
      '$body$_end\n';
}

/// Writes [dvAndroidGradleWithAbi] into the app module's build script under
/// [root]. Returns whether the file changed; false with no build script.
bool dvWriteAndroidAbi(String root, {required String? arch}) {
  for (final (String name, bool kotlinScript) in const <(String, bool)>[
    ('android/app/build.gradle.kts', true),
    ('android/app/build.gradle', false),
  ]) {
    final File gradle = File(p.join(root, name));
    if (!gradle.existsSync()) continue;
    final String before = gradle.readAsStringSync();
    final String after = dvAndroidGradleWithAbi(
      before,
      arch: arch,
      kotlinScript: kotlinScript,
    );
    if (after == before) return false;
    gradle.writeAsStringSync(after);
    return true;
  }
  return false;
}

String _strip(String gradle) {
  final int start = gradle.indexOf(_start);
  if (start < 0) return gradle;
  final int end = gradle.indexOf(_end, start);
  if (end < 0) return gradle;
  int cut = start;
  if (cut >= 2 && gradle.substring(cut - 2, cut) == '\n\n') cut -= 1;
  int after = end + _end.length;
  if (after < gradle.length && gradle[after] == '\n') after += 1;
  return gradle.substring(0, cut) + gradle.substring(after);
}
