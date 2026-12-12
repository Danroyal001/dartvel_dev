// A running GStreamer pipeline an application can change, read and feed:
// element properties set while it plays, the messages its elements post (the
// level meter), samples pulled out of an appsink and buffers pushed into an
// appsrc. Every test here runs a real pipeline; nothing is faked.
@TestOn('linux')
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/platform/linux/linux_media_gst.dart' show DVLinuxMedia;
import 'package:flutter_test/flutter_test.dart';

Future<T> until<T>(T? Function() read,
    {Duration timeout = const Duration(seconds: 10)}) async {
  final DateTime end = DateTime.now().add(timeout);
  while (true) {
    final T? value = read();
    if (value != null) return value;
    if (DateTime.now().isAfter(end)) {
      throw TimeoutException('condition not met', timeout);
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

double db(double amplitude) => 20 * math.log(amplitude) / math.ln10;

const String tone =
    'audiotestsrc name=tone is-live=true wave=sine freq=440 volume=0.5 ! '
    'audio/x-raw,rate=48000,channels=2 ! volume name=fader ! '
    'level name=meter interval=50000000 ! fakesink sync=true';

void main() {
  final bool available = DVGStreamer.load() &&
      <String>['audiotestsrc', 'level', 'volume', 'appsrc', 'appsink', 'fakesink']
          .every(DVGStreamer.hasElement);
  final String? skip = available ? null : 'GStreamer is not installed here';

  group('DVAudioLevel', () {
    test('reads what the level element posts', () {
      final DVAudioLevel? level = DVAudioLevel.parse(
          'level, endtime=(guint64)50000000, timestamp=(guint64)0, '
          'stream-time=(guint64)0, running-time=(guint64)0, '
          'duration=(guint64)50000000, rms=(double){ -9.5, -10.25 }, '
          'peak=(double){ -6.0206, -7 }, decay=(double){ -6.5, -inf };');
      expect(level, isNotNull);
      expect(level!.rmsDb, <double>[-9.5, -10.25]);
      expect(level.peakDb, <double>[-6.0206, -7]);
      expect(level.decayDb[0], -6.5);
      expect(level.decayDb[1], double.negativeInfinity);
      expect(level.endTime, const Duration(milliseconds: 50));
    });

    test('reads the printing GStreamer uses of the meter, arrays in angle brackets', () {
      final DVAudioLevel level = DVAudioLevel.parse(
          'level, endtime=(guint64)10000000, timestamp=(guint64)0, '
          'stream-time=(guint64)0, running-time=(guint64)5000000, '
          'duration=(guint64)10000000, rms=(GValueArray)< -4.87, -5.5 >, '
          'peak=(GValueArray)< -1.93, -2 >, decay=(GValueArray)< -1.93, -2 >;')!;
      expect(level.peakDb, <double>[-1.93, -2]);
      expect(level.rmsDb, <double>[-4.87, -5.5]);
      expect(level.runningTime, const Duration(milliseconds: 5));
    });

    test('is null for a structure that is not a level', () {
      expect(DVAudioLevel.parse('spectrum, magnitude=(float){ 1 };'), isNull);
      expect(DVAudioLevel.parse('not a structure'), isNull);
    });

    test('a mono level has one channel, a silent one is -inf', () {
      final DVAudioLevel level = DVAudioLevel.parse(
          'level, endtime=(guint64)1000000000, rms=(double){ -inf }, '
          'peak=(double){ -inf }, decay=(double){ -inf };')!;
      expect(level.peakDb, hasLength(1));
      expect(level.isSilent, isTrue);
    });
  });

  group('DVGStreamerPipeline', () {
    test('a pipeline with a missing element is refused, naming it', () {
      expect(
        () => DVGStreamerPipeline.launch('nosuchelementatall ! fakesink'),
        throwsA(isA<DVGStreamerPipelineError>().having(
            (DVGStreamerPipelineError e) => e.missingElements,
            'missing',
            contains('nosuchelementatall'))),
      );
    }, skip: skip);

    test('the level meter reads the tone, and a property set while it plays '
        'changes what it reads', () async {
      final DVGStreamerPipeline pipeline = DVGStreamerPipeline.launch(tone);
      addTearDown(pipeline.dispose);
      final List<DVAudioLevel> levels = <DVAudioLevel>[];
      final StreamSubscription<DVGStreamerMessage> listening = pipeline.messages
          .listen((DVGStreamerMessage m) {
        final DVAudioLevel? level = m.level;
        if (level != null) levels.add(level);
      });
      addTearDown(listening.cancel);

      // A 0.5-volume sine peaks at -6.02 dB.
      final DVAudioLevel first = await until(() => levels.isEmpty ? null : levels.last);
      expect(first.peakDb, hasLength(2));
      await until(() => levels.length > 4 ? true : null);
      expect(levels.last.peakDb[0], closeTo(db(0.5), 0.3));

      pipeline.setProperty('tone', 'volume', 0.25);
      final int after = levels.length;
      await until(() => levels.length > after + 6 ? true : null);
      expect(levels.last.peakDb[0], closeTo(db(0.25), 0.3));

      pipeline.setProperty('fader', 'mute', true); // a boolean property
      final int muted = levels.length;
      await until(() => levels.length > muted + 6 ? true : null);
      expect(levels.last.isSilent || levels.last.peakDb[0] < -80, isTrue);
    }, skip: skip);

    test('a pad offset set while it plays moves one stream later against the clock',
        () async {
      final DVGStreamerPipeline pipeline = DVGStreamerPipeline.launch(
          'audiotestsrc is-live=true wave=sine ! audio/x-raw,rate=48000,channels=2 ! '
          'identity name=late ! level name=meter interval=20000000 ! '
          'fakesink sync=false');
      addTearDown(pipeline.dispose);
      final List<DVAudioLevel> levels = <DVAudioLevel>[];
      pipeline.messages.listen((DVGStreamerMessage m) {
        final DVAudioLevel? level = m.level;
        if (level != null) levels.add(level);
      });
      await until(() => levels.length > 5 ? true : null);
      final Duration before = levels.last.runningTime - levels.last.endTime;
      pipeline.setPadOffset('late', const Duration(milliseconds: 300));
      final int count = levels.length;
      await until(() => levels.length > count + 6 ? true : null);
      final Duration after = levels.last.runningTime - levels.last.endTime;
      expect((after - before).inMilliseconds, closeTo(300, 25));
      expect(() => pipeline.setPadOffset('late', Duration.zero, pad: 'nope'),
          throwsArgumentError);
    }, skip: skip);

    test('setting a property on an element that is not there throws', () {
      final DVGStreamerPipeline pipeline = DVGStreamerPipeline.launch(tone);
      addTearDown(pipeline.dispose);
      expect(() => pipeline.setProperty('nothere', 'volume', 1),
          throwsArgumentError);
    }, skip: skip);

    test('stop ends the pipeline and closes its messages', () async {
      final DVGStreamerPipeline pipeline = DVGStreamerPipeline.launch(tone);
      final Completer<void> closed = Completer<void>();
      pipeline.messages.listen((_) {}, onDone: closed.complete);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await pipeline.stop();
      await closed.future.timeout(const Duration(seconds: 5));
      expect(pipeline.isRunning, isFalse);
    }, skip: skip);

    test('an element that fails mid-run is reported as an error message',
        () async {
      final DVGStreamerPipeline pipeline = DVGStreamerPipeline.launch(
          'filesrc name=in location=/nonexistent/file.wav ! fakesink');
      addTearDown(pipeline.dispose);
      final DVGStreamerMessage message = await pipeline.messages
          .firstWhere((DVGStreamerMessage m) => m.kind == DVGStreamerMessageKind.error)
          .timeout(const Duration(seconds: 5));
      expect(message.text, isNotEmpty);
    }, skip: skip);

    test('a buffer pushed into an appsrc comes out of an appsink with its '
        'timestamp and caps', () async {
      final DVGStreamerPipeline pipeline = DVGStreamerPipeline.launch(
          'appsrc name=in format=time caps=application/x-dv-test ! queue ! '
          'appsink name=out sync=false max-buffers=8');
      addTearDown(pipeline.dispose);
      final Uint8List payload = Uint8List.fromList(<int>[1, 2, 3, 4, 5, 250]);
      pipeline.pushBuffer('in', payload,
          pts: const Duration(milliseconds: 40),
          dts: const Duration(milliseconds: 40),
          duration: const Duration(milliseconds: 20));
      pipeline.pushBuffer('in', Uint8List.fromList(<int>[9]), keyframe: false);
      final DVGStreamerSample first =
          await until(() => pipeline.pullSample('out'));
      expect(first.data, payload);
      expect(first.pts, const Duration(milliseconds: 40));
      expect(first.dts, const Duration(milliseconds: 40));
      expect(first.duration, const Duration(milliseconds: 20));
      expect(first.caps, contains('application/x-dv-test'));
      expect(first.isKeyframe, isTrue);
      final DVGStreamerSample second =
          await until(() => pipeline.pullSample('out'));
      expect(second.isKeyframe, isFalse);
      expect(second.pts, isNull);
    }, skip: skip);

    test('end of stream through an appsrc finishes the pipeline', () async {
      final DVGStreamerPipeline pipeline = DVGStreamerPipeline.launch(
          'appsrc name=in format=time caps=application/x-dv-test ! '
          'appsink name=out sync=false');
      addTearDown(pipeline.dispose);
      pipeline.pushBuffer('in', Uint8List.fromList(<int>[1]));
      pipeline.endOfStream('in');
      // An appsink posts end of stream once its last sample has been taken.
      await until(() => pipeline.pullSample('out'));
      await pipeline.messages
          .firstWhere((DVGStreamerMessage m) => m.kind == DVGStreamerMessageKind.eos)
          .timeout(const Duration(seconds: 5));
    }, skip: skip);
  });

  group('where the sound of a target goes', () {
    tearDown(DVMediaBackends.reset);

    test('a route set on the backends is the audio sink of every player made', () {
      DVLinuxMedia.register();
      DVMediaBackends.audioRoute = (DVMediaSource source, DVMediaKind kind) =>
          'interaudiosink channel=route-${kind.name}';
      final DVMediaPlayerBackend? player = DVMediaBackends.createPlayer(
          DVMediaSource.file('/a.mp3'), DVMediaKind.audio);
      expect(player, isA<DVGStreamerPlayer>());
      expect((player! as DVGStreamerPlayer).audioSink, 'interaudiosink channel=route-audio');
      DVMediaBackends.audioRoute = null;
      expect((DVMediaBackends.createPlayer(DVMediaSource.file('/a.mp3'), DVMediaKind.audio)!
              as DVGStreamerPlayer)
          .audioSink, isNull);
    }, skip: skip);

    test('a recording audio source gives the encoder sound without a microphone', () {
      DVLinuxMedia.register();
      DVMediaBackends.registerFrameEncoder(
          () => DVGStreamerFrameEncoder(audioSource: DVMediaBackends.recordingAudioSource),
          capabilities: const DVFrameEncoderCapabilities(file: true, stream: true));
      expect(DVMediaBackends.frameEncoderCapabilities.audio, isFalse);
      DVMediaBackends.recordingAudioSource = 'interaudiosrc channel=mix';
      expect(DVMediaBackends.frameEncoderCapabilities.audio, isTrue);
      expect((DVMediaBackends.createFrameEncoder()! as DVGStreamerFrameEncoder).audioSource,
          'interaudiosrc channel=mix');
    }, skip: skip);
  });

  group('DVGStreamerPlayer audio routing', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('dv-route-'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('a player whose audio sink is a pipeline sends its sound there, '
        'where another pipeline reads it', () async {
      if (!<String>['interaudiosink', 'interaudiosrc', 'wavenc', 'playbin']
          .every(DVGStreamer.hasElement)) {
        markTestSkipped('the inter elements are not installed');
        return;
      }
      final String wav = '${dir.path}/tone.wav';
      await DVGStreamer.runToEos(
          'audiotestsrc num-buffers=300 wave=sine freq=440 volume=0.5 ! '
          'audio/x-raw,rate=48000,channels=2 ! wavenc ! filesink name=out',
          locations: <String, String>{'out': wav});

      final DVGStreamerPipeline meter = DVGStreamerPipeline.launch(
          'interaudiosrc channel=dv-route-test ! '
          'audio/x-raw,rate=48000,channels=2 ! level interval=50000000 ! '
          'fakesink sync=false');
      addTearDown(meter.dispose);
      double loudest = double.negativeInfinity;
      meter.messages.listen((DVGStreamerMessage m) {
        final DVAudioLevel? level = m.level;
        if (level != null) loudest = math.max(loudest, level.peakDb[0]);
      });

      final DVGStreamerPlayer player = DVGStreamerPlayer(
          audioSink: 'interaudiosink channel=dv-route-test sync=false');
      addTearDown(player.dispose);
      await player.open(DVMediaSource.file(wav));
      await player.play();
      await until(() => loudest > -20 ? true : null);
      expect(loudest, closeTo(db(0.5), 1.0));
    }, skip: skip);
  });
}
