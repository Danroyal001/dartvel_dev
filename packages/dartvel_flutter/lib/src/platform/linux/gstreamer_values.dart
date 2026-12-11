/// What a GStreamer pipeline reports: level meter readings, element
/// messages and buffers pulled from an appsink. Plain values, so they exist on
/// every target.
library dartvel_flutter.platform.linux.gstreamer_values;

import 'dart:typed_data';

/// What an audio level meter (`level`) reported for one interval, in dB
/// full scale, one entry per channel. Silence is negative infinity.
final class DVAudioLevel {
  const DVAudioLevel({
    required this.rmsDb,
    required this.peakDb,
    required this.decayDb,
    required this.endTime,
    this.runningTime = Duration.zero,
  });

  final List<double> rmsDb;
  final List<double> peakDb;
  final List<double> decayDb;

  /// Where in the stream this interval ended.
  final Duration endTime;

  /// The pipeline's clock at the start of the interval; a pad offset shifts it
  /// ahead of [endTime].
  final Duration runningTime;

  /// Whether every channel's peak was silence (or below -120 dB).
  bool get isSilent => peakDb.every((double peak) => peak < -120);

  static final RegExp _list = RegExp(r'(rms|peak|decay)=\((?:double|GValueArray)\)[{<]([^}>]*)[}>]');
  static final RegExp _end = RegExp(r'endtime=\(guint64\)(\d+)');
  static final RegExp _running = RegExp(r'running-time=\(guint64\)(\d+)');

  static double _number(String text) {
    final String trimmed = text.trim().toLowerCase();
    if (trimmed == '-inf') return double.negativeInfinity;
    if (trimmed == 'inf') return double.infinity;
    if (trimmed == 'nan') return double.nan;
    return double.parse(trimmed);
  }

  /// Reads the structure a `level` element posts, as GStreamer prints it,
  /// or null when [structure] is not one.
  static DVAudioLevel? parse(String structure) {
    if (!structure.startsWith('level,')) return null;
    final Map<String, List<double>> lists = <String, List<double>>{};
    for (final RegExpMatch match in _list.allMatches(structure)) {
      lists[match.group(1)!] = <double>[
        for (final String part in match.group(2)!.split(','))
          if (part.trim().isNotEmpty) _number(part),
      ];
    }
    final List<double>? peak = lists['peak'];
    if (peak == null || peak.isEmpty) return null;
    final String? end = _end.firstMatch(structure)?.group(1);
    final String? running = _running.firstMatch(structure)?.group(1);
    return DVAudioLevel(
      rmsDb: lists['rms'] ?? peak,
      peakDb: peak,
      decayDb: lists['decay'] ?? peak,
      endTime: Duration(microseconds: (end == null ? 0 : int.parse(end)) ~/ 1000),
      runningTime: Duration(microseconds: (running == null ? 0 : int.parse(running)) ~/ 1000),
    );
  }
}

enum DVGStreamerMessageKind { error, warning, element, eos }

/// What a running pipeline said.
final class DVGStreamerMessage {
  const DVGStreamerMessage(this.kind, this.source, this.text);

  final DVGStreamerMessageKind kind;

  /// The name of the element that posted it.
  final String source;

  /// The error or warning text, or, for an element message, the structure
  /// as GStreamer prints it.
  final String text;

  /// The level meter's reading when this is one.
  DVAudioLevel? get level =>
      kind == DVGStreamerMessageKind.element ? DVAudioLevel.parse(text) : null;
}

/// A buffer pulled out of an `appsink`.
final class DVGStreamerSample {
  const DVGStreamerSample({
    required this.data,
    required this.caps,
    this.pts,
    this.dts,
    this.duration,
    this.isKeyframe = true,
  });

  final Uint8List data;

  /// The sample's caps, as GStreamer prints them.
  final String caps;
  final Duration? pts;
  final Duration? dts;
  final Duration? duration;

  /// False for a buffer that depends on an earlier one: a P or B frame.
  final bool isKeyframe;
}

