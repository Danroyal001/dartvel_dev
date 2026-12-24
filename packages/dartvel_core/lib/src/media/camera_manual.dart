/// Manual camera control and region measurement: locking exposure,
/// sensitivity, focus, white balance and aperture, and reading the light in
/// a box of the frame.
///
/// A light meter, a document scanner and a colour picker all need the same
/// two things a preview camera hides: settings that stay where they were
/// put, and numbers rather than a picture. A backend that can do it
/// implements [DVCameraManualBackend] beside `DVCameraBackend` and hands
/// over the samples in the box; the statistics are computed here, once, for
/// every target, so a RAW frame from Camera2 and a canvas from a browser are
/// read by the same tested code.
library;

import 'dart:math' as math;

/// One of the three colours a photosite or a pixel channel records.
enum DVCameraChannel { red, green, blue }

/// The colour filter array: which colour each photosite of a 2x2 Bayer cell
/// records, named row by row from the top left.
enum DVCameraCfa {
  rggb(<DVCameraChannel>[.red, .green, .green, .blue]),
  grbg(<DVCameraChannel>[.green, .red, .blue, .green]),
  gbrg(<DVCameraChannel>[.green, .blue, .red, .green]),
  bggr(<DVCameraChannel>[.blue, .green, .green, .red]);

  const DVCameraCfa(this._cell);

  final List<DVCameraChannel> _cell;

  /// The colour of the photosite at column [x], row [y].
  DVCameraChannel channelAt(int x, int y) => _cell[(y & 1) * 2 + (x & 1)];

  /// The pattern Camera2's `SENSOR_INFO_COLOR_FILTER_ARRANGEMENT` and DNG
  /// number 0 to 3. Null for anything that is not a Bayer sensor (RGB,
  /// monochrome, near-infrared), which has no cell to split.
  static DVCameraCfa? fromIndex(int index) =>
      index >= 0 && index < values.length ? values[index] : null;
}

/// A value per colour.
final class DVCameraRgb {
  const DVCameraRgb(this.red, this.green, this.blue);

  static const DVCameraRgb zero = DVCameraRgb(0, 0, 0);

  final double red;
  final double green;
  final double blue;

  double operator [](DVCameraChannel channel) => switch (channel) {
    .red => red,
    .green => green,
    .blue => blue,
  };

  @override
  bool operator ==(Object other) =>
      other is DVCameraRgb &&
      other.red == red &&
      other.green == green &&
      other.blue == blue;

  @override
  int get hashCode => Object.hash(red, green, blue);

  @override
  String toString() => 'DVCameraRgb($red, $green, $blue)';
}

/// How far the lens focuses, in metres. `.closest` and `.infinity` are the
/// ends of the lens's range; a distance nearer than the lens can focus is
/// clamped to its closest.
final class DVCameraFocus {
  /// [metres] from the lens.
  const DVCameraFocus.distance(double metres) : this._(metres);
  const DVCameraFocus._(this.metres);

  /// As close as the lens goes. A light meter wants it: a screen a metre
  /// away blurs, so its pixel grid averages out.
  static const DVCameraFocus closest = DVCameraFocus._(0);
  static const DVCameraFocus infinity = DVCameraFocus._(double.infinity);

  final double metres;

  @override
  bool operator ==(Object other) =>
      other is DVCameraFocus && other.metres == metres;

  @override
  int get hashCode => metres.hashCode;

  @override
  String toString() => metres == 0
      ? 'DVCameraFocus.closest'
      : metres.isInfinite
      ? 'DVCameraFocus.infinity'
      : 'DVCameraFocus.distance($metres)';
}

/// Sensor sensitivity as an ISO number. `.lowest` is the least noise the
/// sensor has; a value outside its range is clamped to it.
final class DVCameraSensitivity {
  const DVCameraSensitivity.iso(int iso) : this._(iso);
  const DVCameraSensitivity._(this.iso);

  static const DVCameraSensitivity lowest = DVCameraSensitivity._(0);
  static const DVCameraSensitivity highest = DVCameraSensitivity._(1 << 30);

  final int iso;

  @override
  bool operator ==(Object other) =>
      other is DVCameraSensitivity && other.iso == iso;

  @override
  int get hashCode => iso.hashCode;

  @override
  String toString() => switch (iso) {
    0 => 'DVCameraSensitivity.lowest',
    1073741824 => 'DVCameraSensitivity.highest',
    _ => 'DVCameraSensitivity.iso($iso)',
  };
}

/// What `DVCameraController.lock` fixes. A setting left null stays
/// automatic -- except that a sensor exposes with one time and one
/// sensitivity together, so fixing one holds the other where automatic
/// exposure had it when the lock was taken.
final class DVCameraManualSettings {
  const DVCameraManualSettings({
    this.exposureTime,
    this.sensitivity,
    this.focus,
    this.lockWhiteBalance = false,
    this.aperture,
  });

  /// How long each frame exposes. Clamped to the sensor's range.
  final Duration? exposureTime;
  final DVCameraSensitivity? sensitivity;
  final DVCameraFocus? focus;

  /// Holds white balance where it has settled. RAW samples are taken before
  /// white balance and do not change with it; processed frames and the
  /// preview do.
  final bool lockWhiteBalance;

  /// The f-number, on a lens whose aperture moves. The nearest the lens has
  /// is used; a fixed aperture refuses it.
  final double? aperture;

  bool get isEmpty =>
      exposureTime == null &&
      sensitivity == null &&
      focus == null &&
      !lockWhiteBalance &&
      aperture == null;
}

/// What the device actually applied: the values it used, not the values it
/// was asked for. A measurement taken with different settings from the ones
/// a calibration was made with is a different instrument, so an application
/// compares these, and refuses a reading that does not match.
final class DVCameraAppliedSettings {
  const DVCameraAppliedSettings({
    this.exposureTime,
    this.sensitivity,
    this.focusDistance,
    this.whiteBalanceLocked = false,
    this.aperture,
    this.lens,
    this.format,
    this.rawSize,
    this.processedSize,
  });

  final Duration? exposureTime;

  /// ISO.
  final int? sensitivity;

  /// Metres; [double.infinity] for infinity. Approximate on a lens that
  /// reports its focus distance uncalibrated.
  final double? focusDistance;
  final bool whiteBalanceLocked;

  /// The f-number the lens is at, fixed or not.
  final double? aperture;

  /// Which camera: the backend's id and its facing, such as `back 0`.
  final String? lens;

  /// The sample stream, such as `raw 4000x3000 rggb` or `yuv 1920x1080`.
  final String? format;

  /// The RAW frame's width and height, when the device has RAW.
  final (int, int)? rawSize;

  /// The processed frame's width and height the box is cut from when the
  /// measurement is not RAW.
  final (int, int)? processedSize;

  @override
  String toString() =>
      'DVCameraAppliedSettings(exposureTime: $exposureTime, sensitivity: '
      '$sensitivity, focusDistance: $focusDistance, whiteBalanceLocked: '
      '$whiteBalanceLocked, aperture: $aperture, lens: $lens, format: '
      '$format)';
}

/// Whether a measurement reads the sensor's RAW photosites.
enum DVCameraRawMode {
  /// RAW where the device has it, the processed frame elsewhere.
  preferred,

  /// RAW or nothing: refused where the device has no RAW.
  required,

  /// The processed frame, even where RAW exists.
  off,
}

/// One `DVCameraController.measure`.
final class DVCameraMeasureRequest {
  const DVCameraMeasureRequest({
    this.region = 0.1,
    this.exposureTime,
    this.raw = DVCameraRawMode.preferred,
  });

  /// The share of the frame's width and height, centred, that is read:
  /// 0.1 is the middle tenth each way, one percent of the picture.
  final double region;

  /// The exposure time for this one frame, overriding the lock's. Needs
  /// manual exposure.
  final Duration? exposureTime;
  final DVCameraRawMode raw;
}

/// A rectangle of the frame, in samples.
final class DVCameraBox {
  const DVCameraBox(this.x, this.y, this.width, this.height);

  /// The middle [fraction] of a [frameWidth] x [frameHeight] frame, on
  /// whole 2x2 cells -- even offsets and even sizes -- so a Bayer box keeps
  /// the sensor's pattern and a 4:2:0 box its chroma. Never empty.
  factory DVCameraBox.centred(int frameWidth, int frameHeight, double fraction) {
    if (!(fraction > 0 && fraction <= 1)) {
      throw ArgumentError.value(fraction, 'fraction', 'must be in (0, 1]');
    }
    if (frameWidth < 2 || frameHeight < 2) {
      throw ArgumentError('a ${frameWidth}x$frameHeight frame has no 2x2 cell');
    }
    int even(num value) => value.floor() & ~1;
    final int width = math.max(2, even(frameWidth * fraction));
    final int height = math.max(2, even(frameHeight * fraction));
    final int x = math.max(0, even(frameWidth / 2 - width / 2));
    final int y = math.max(0, even(frameHeight / 2 - height / 2));
    return DVCameraBox(x, y, math.min(width, even(frameWidth - x)),
        math.min(height, even(frameHeight - y)));
  }

  final int x;
  final int y;
  final int width;
  final int height;

  List<int> toList() => <int>[x, y, width, height];

  @override
  bool operator ==(Object other) =>
      other is DVCameraBox &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(x, y, width, height);

  @override
  String toString() => 'DVCameraBox($x, $y, ${width}x$height)';
}

/// How a backend's samples are laid out.
enum DVCameraSampleFormat {
  /// One unsigned 16-bit photosite per sample, row by row, in the pattern
  /// [DVCameraRegionSamples.cfa] names.
  bayer16,

  /// The Y plane (width x height), then U, then V (each width/2 x
  /// height/2), 8 bits per sample: Android's YUV_420_888 with the strides
  /// taken out.
  yuv420,

  /// Red, green, blue, alpha, 8 bits each, row by row: a canvas's
  /// `getImageData`.
  rgba8,
}

/// The box of one frame, as a backend hands it over.
final class DVCameraRegionSamples {
  const DVCameraRegionSamples({
    required this.format,
    required this.width,
    required this.height,
    required this.samples,
    required this.settings,
    required this.exposureStart,
    required this.exposureEnd,
    this.cfa,
    this.whiteLevel = 255,
    this.blackLevels = const <double>[0, 0, 0, 0],
  });

  final DVCameraSampleFormat format;
  final int width;
  final int height;
  final List<int> samples;

  /// The pattern of the box's top-left cell. Required for [DVCameraSampleFormat.bayer16].
  final DVCameraCfa? cfa;

  /// The RAW level at which a photosite saturates.
  final int whiteLevel;

  /// The RAW level of no light, for each photosite of the 2x2 cell, row by
  /// row, as Camera2 and DNG give it.
  final List<double> blackLevels;
  final DVCameraAppliedSettings settings;
  final DateTime exposureStart;
  final DateTime exposureEnd;
}

/// The light in a box of the frame.
final class DVCameraMeasurement {
  const DVCameraMeasurement({
    required this.raw,
    required this.mean,
    required this.maximum,
    required this.clippedFraction,
    required this.plateau,
    required this.uneven,
    required this.blackLevel,
    required this.whiteLevel,
    required this.cfa,
    required this.width,
    required this.height,
    required this.settings,
    required this.exposureStart,
    required this.exposureEnd,
  });

  /// Reads [samples]: the RAW statistics for a Bayer box, linearised sRGB
  /// for a processed one.
  factory DVCameraMeasurement.fromSamples(DVCameraRegionSamples samples) {
    final int expected = switch (samples.format) {
      .bayer16 => samples.width * samples.height,
      .rgba8 => samples.width * samples.height * 4,
      .yuv420 =>
        samples.width * samples.height +
            2 * (samples.width ~/ 2) * (samples.height ~/ 2),
    };
    if (samples.width <= 0 || samples.height <= 0) {
      throw ArgumentError('an empty ${samples.width}x${samples.height} box');
    }
    if (samples.samples.length != expected) {
      throw ArgumentError(
          'a ${samples.width}x${samples.height} ${samples.format.name} box '
          'has $expected samples, not ${samples.samples.length}');
    }
    return switch (samples.format) {
      .bayer16 => _bayer(samples),
      .rgba8 => _processed(samples, _rgbaToRgb(samples)),
      .yuv420 => _processed(samples, _yuvToRgb(samples)),
    };
  }

  /// True: [mean] is RAW photosite counts, before black-level subtraction,
  /// white balance or any curve. False: linear light from the processed
  /// frame, 0 to 1, after the device's own processing.
  final bool raw;

  /// The average of each colour over the box.
  final DVCameraRgb mean;

  /// The brightest sample in the box, in [mean]'s units.
  final double maximum;

  /// The share of samples at or above 98% of [whiteLevel].
  final double clippedFraction;

  /// Over 1% of the box piles up within a hair of its brightest value: the
  /// sensor's real ceiling, which can sit below the [whiteLevel] the device
  /// reports.
  final bool plateau;

  /// The spread of the box's four quarters over their mean: 0 is even.
  final double uneven;

  /// The level of no light per colour (0 for processed frames).
  final DVCameraRgb blackLevel;

  /// The level of saturation (1 for processed frames).
  final double whiteLevel;

  /// The Bayer pattern of the box. Null when not RAW.
  final DVCameraCfa? cfa;

  /// The box's size in samples.
  final int width;
  final int height;
  final DVCameraAppliedSettings settings;

  /// When the light was collected: start and end of the exposure, as the
  /// device's clock gives them.
  final DateTime exposureStart;
  final DateTime exposureEnd;

  /// Any clipping: a measurement to reject or retake shorter.
  bool get clipped => clippedFraction > 0 || plateau;
  int get sampleCount => width * height;

  static DVCameraMeasurement _bayer(DVCameraRegionSamples s) {
    final DVCameraCfa? cfa = s.cfa;
    if (cfa == null) {
      throw ArgumentError('RAW samples need the pattern (cfa) to split colours');
    }
    if (s.blackLevels.length != 4) {
      throw ArgumentError('black levels are four, one per photosite of a cell');
    }
    final List<double> sum = <double>[0, 0, 0];
    final List<int> count = <int>[0, 0, 0];
    final List<double> blackSum = <double>[0, 0, 0];
    final List<int> blackCount = <int>[0, 0, 0];
    for (int cell = 0; cell < 4; cell++) {
      final int channel = cfa.channelAt(cell & 1, cell >> 1).index;
      blackSum[channel] += s.blackLevels[cell];
      blackCount[channel]++;
    }
    final _Quarters quarters = _Quarters(s.width, s.height);
    final List<int> values = s.samples;
    int top = 0;
    final int clipLevel = (s.whiteLevel * 0.98).ceil();
    int clipped = 0;
    for (int y = 0; y < s.height; y++) {
      final int row = y * s.width;
      for (int x = 0; x < s.width; x++) {
        final int value = values[row + x];
        if (value > top) top = value;
        if (value >= clipLevel) clipped++;
        final int channel = cfa.channelAt(x, y).index;
        sum[channel] += value;
        count[channel]++;
        quarters.add(x, y, value.toDouble());
      }
    }
    final double blackMean = s.blackLevels.reduce((a, b) => a + b) / 4;
    final bool plateau = _plateau(
      values,
      top,
      threshold: math.max(0.12 * s.whiteLevel, 2 * blackMean),
    );
    DVCameraRgb rgb(List<double> total, List<int> n) => DVCameraRgb(
      n[0] == 0 ? 0 : total[0] / n[0],
      n[1] == 0 ? 0 : total[1] / n[1],
      n[2] == 0 ? 0 : total[2] / n[2],
    );
    return DVCameraMeasurement(
      raw: true,
      mean: rgb(sum, count),
      maximum: top.toDouble(),
      clippedFraction: clipped / values.length,
      plateau: plateau,
      uneven: quarters.spread,
      blackLevel: rgb(blackSum, blackCount),
      whiteLevel: s.whiteLevel.toDouble(),
      cfa: cfa,
      width: s.width,
      height: s.height,
      settings: s.settings,
      exposureStart: s.exposureStart,
      exposureEnd: s.exposureEnd,
    );
  }

  /// Over 1% of [values] within 0.3% (at least 2 levels) of [top], with
  /// [top] above [threshold] so a dark frame sitting at its black level is
  /// not taken for a ceiling.
  static bool _plateau(List<int> values, int top, {required double threshold}) {
    if (top <= threshold || values.isEmpty) return false;
    final int band = math.max(2, top * 3 ~/ 1000);
    int nearTop = 0;
    for (final int value in values) {
      if (value >= top - band) nearTop++;
    }
    return nearTop / values.length > 0.01;
  }

  static List<int> _rgbaToRgb(DVCameraRegionSamples s) {
    final List<int> out = List<int>.filled(s.width * s.height * 3, 0);
    for (int pixel = 0, i = 0; pixel < s.width * s.height; pixel++, i += 4) {
      out[pixel * 3] = s.samples[i];
      out[pixel * 3 + 1] = s.samples[i + 1];
      out[pixel * 3 + 2] = s.samples[i + 2];
    }
    return out;
  }

  /// Full-range BT.601, the conversion Android's camera JPEGs use.
  static List<int> _yuvToRgb(DVCameraRegionSamples s) {
    final int w = s.width;
    final int h = s.height;
    final int cw = w ~/ 2;
    final int lumaSize = w * h;
    final int chromaSize = cw * (h ~/ 2);
    final List<int> out = List<int>.filled(w * h * 3, 0);
    int clamp(double value) => value.round().clamp(0, 255);
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final double luma = s.samples[y * w + x].toDouble();
        final int chroma = math.min(y ~/ 2, h ~/ 2 - 1) * cw +
            math.min(x ~/ 2, cw - 1);
        final double u = s.samples[lumaSize + chroma] - 128.0;
        final double v = s.samples[lumaSize + chromaSize + chroma] - 128.0;
        final int at = (y * w + x) * 3;
        out[at] = clamp(luma + 1.402 * v);
        out[at + 1] = clamp(luma - 0.344136 * u - 0.714136 * v);
        out[at + 2] = clamp(luma + 1.772 * u);
      }
    }
    return out;
  }

  static DVCameraMeasurement _processed(
    DVCameraRegionSamples s,
    List<int> rgb,
  ) {
    final List<double> sum = <double>[0, 0, 0];
    final _Quarters quarters = _Quarters(s.width, s.height);
    int top = 0;
    int clipped = 0;
    const int clipLevel = 250; // 98% of 255, rounded up
    final List<int> brightest = List<int>.filled(s.width * s.height, 0);
    for (int y = 0; y < s.height; y++) {
      for (int x = 0; x < s.width; x++) {
        final int pixel = y * s.width + x;
        int pixelTop = 0;
        double light = 0;
        for (int channel = 0; channel < 3; channel++) {
          final int code = rgb[pixel * 3 + channel];
          final double linear = dvCameraSrgbToLinear(code);
          sum[channel] += linear;
          light += linear;
          if (code > pixelTop) pixelTop = code;
        }
        brightest[pixel] = pixelTop;
        if (pixelTop > top) top = pixelTop;
        if (pixelTop >= clipLevel) clipped++;
        quarters.add(x, y, light / 3);
      }
    }
    final int pixels = s.width * s.height;
    return DVCameraMeasurement(
      raw: false,
      mean: DVCameraRgb(sum[0] / pixels, sum[1] / pixels, sum[2] / pixels),
      maximum: dvCameraSrgbToLinear(top),
      clippedFraction: clipped / pixels,
      plateau: _plateau(brightest, top, threshold: 0.12 * 255),
      uneven: quarters.spread,
      blackLevel: DVCameraRgb.zero,
      whiteLevel: 1,
      cfa: null,
      width: s.width,
      height: s.height,
      settings: s.settings,
      exposureStart: s.exposureStart,
      exposureEnd: s.exposureEnd,
    );
  }
}

/// The means of a box's four quarters.
final class _Quarters {
  _Quarters(this.width, this.height);

  final int width;
  final int height;
  final List<double> _sum = <double>[0, 0, 0, 0];
  final List<int> _count = <int>[0, 0, 0, 0];

  void add(int x, int y, double value) {
    final int quarter = (y < height ~/ 2 ? 0 : 2) + (x < width ~/ 2 ? 0 : 1);
    _sum[quarter] += value;
    _count[quarter]++;
  }

  double get spread {
    final List<double> means = <double>[
      for (int q = 0; q < 4; q++)
        if (_count[q] > 0) _sum[q] / _count[q],
    ];
    if (means.isEmpty) return 0;
    final double average = means.reduce((a, b) => a + b) / means.length;
    if (average <= 0) return 0;
    return (means.reduce(math.max) - means.reduce(math.min)) / average;
  }
}

/// An 8-bit sRGB code value as linear light, 0 to 1.
double dvCameraSrgbToLinear(int code) {
  final double value = code / 255;
  return value <= 0.04045
      ? value / 12.92
      : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
}

/// A camera that can be locked and measured. Implemented beside
/// `DVCameraBackend` by a backend that can; the controller refuses manual
/// calls on one that does not.
abstract interface class DVCameraManualBackend {
  /// Applies [settings] to the open camera. Answers with what the device
  /// applied, once it has.
  Future<DVCameraAppliedSettings> lock(DVCameraManualSettings settings);

  /// Back to automatic everything. Photos and video work again.
  Future<void> unlock();

  /// Exposes one frame for [request] and hands over the box it names.
  Future<DVCameraRegionSamples> measure(DVCameraMeasureRequest request);
}
