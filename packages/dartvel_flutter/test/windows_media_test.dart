// The Windows player, against a stand-in for dartvel_media_windows.dll.
//
// The library's own rules (what is heard, what is shown, when playback ends)
// are tested in Rust and, on a Windows machine, against real Media Foundation.
// What is tested here is Dart's half: that events become the player events the
// controller understands, that pictures reach the box, that every command goes
// across as asked and that nothing is left running after dispose. The stand-in
// scripts what the library would answer.
import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:dartvel_flutter/src/platform/windows/windows_media_ffi.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeNative implements DVWindowsMediaNative {
  FakeNative({this.supported = true, this.handle = 41});

  @override
  final bool supported;
  final int handle;
  final List<String> calls = <String>[];
  final List<String> pendingEvents = <String>[];
  ({int serial, int width, int height, Uint8List rgba})? picture;
  String statsJson = '{}';
  String devices = '[]';
  int freed = 0;

  @override
  String audioDevicesJson({bool capture = false}) => devices;

  @override
  int newPlayer() => handle;

  @override
  void freePlayer(int player) {
    freed++;
    calls.add('free:$player');
  }

  @override
  void open(int player, String location, {required bool video, String? device}) =>
      calls.add('open:$location:${video ? 'video' : 'audio'}:${device ?? '-'}');

  @override
  void play(int player) => calls.add('play');

  @override
  void pause(int player) => calls.add('pause');

  @override
  void seek(int player, int microseconds, int generation) => calls.add('seek:$microseconds:$generation');

  @override
  void setVolume(int player, double volume) => calls.add('volume:$volume');

  @override
  void setDevice(int player, String? device) => calls.add('device:${device ?? '-'}');

  @override
  String? nextEvent(int player) => pendingEvents.isEmpty ? null : pendingEvents.removeAt(0);

  @override
  ({int serial, int width, int height, Uint8List rgba})? frameIfNewer(int player, int seen) {
    final found = picture;
    return found == null || found.serial == seen ? null : found;
  }

  @override
  String stats(int player) => statsJson;
}

Future<List<DVMediaBackendEvent>> drain(DVWindowsPlayer player, FakeNative native, List<String> json) async {
  final List<DVMediaBackendEvent> seen = <DVMediaBackendEvent>[];
  final sub = player.events.listen(seen.add);
  native.pendingEvents.addAll(json);
  player.poll();
  await Future<void>.delayed(Duration.zero);
  await sub.cancel();
  return seen;
}

void main() {
  group('events from the library', () {
    test('each kind becomes the player event the controller expects', () {
      expect(dvWindowsMediaEvent(jsonDecode('{"e":"ready","duration":1500}') as Map<String, Object?>),
          isA<DVMediaReady>().having((e) => e.duration, 'duration', const Duration(milliseconds: 1500)));
      expect(dvWindowsMediaEvent(jsonDecode('{"e":"playing"}') as Map<String, Object?>), isA<DVMediaPlaying>());
      expect(dvWindowsMediaEvent(jsonDecode('{"e":"paused"}') as Map<String, Object?>), isA<DVMediaPaused>());
      expect(dvWindowsMediaEvent(jsonDecode('{"e":"buffering"}') as Map<String, Object?>), isA<DVMediaBuffering>());
      expect(
          dvWindowsMediaEvent(jsonDecode('{"e":"position","ms":2500,"seek":3}') as Map<String, Object?>),
          isA<DVMediaPosition>()
              .having((e) => e.position, 'position', const Duration(milliseconds: 2500))
              .having((e) => e.seek, 'seek', 3));
      expect(
          dvWindowsMediaEvent(jsonDecode('{"e":"seeked","generation":4,"ms":900}') as Map<String, Object?>),
          isA<DVMediaSeekCompleted>()
              .having((e) => e.generation, 'generation', 4)
              .having((e) => e.position, 'position', const Duration(milliseconds: 900)));
      expect(dvWindowsMediaEvent(jsonDecode('{"e":"completed"}') as Map<String, Object?>), isA<DVMediaCompleted>());
      expect(dvWindowsMediaEvent(jsonDecode('{"e":"failed","message":"no codec"}') as Map<String, Object?>),
          isA<DVMediaFailed>().having((e) => e.message, 'message', 'no codec'));
      expect(dvWindowsMediaEvent(jsonDecode('{"e":"size","width":1920,"height":1080}') as Map<String, Object?>),
          isA<DVMediaVideoSize>().having((e) => e.width, 'width', 1920));
    });

    test('an event it does not know is dropped, not turned into something else', () {
      expect(dvWindowsMediaEvent(<String, Object?>{'e': 'from-the-future'}), isNull);
      expect(dvWindowsMediaEvent(<String, Object?>{}), isNull);
    });
  });

  group('the player', () {
    test('opens a file by its path, a URL as it is and an asset beside the program', () async {
      final native = FakeNative();
      final player = DVWindowsPlayer(native, autoPoll: false, assetRoot: r'C:\App\data\flutter_assets');
      await player.open(const DVMediaSource.file(r'D:\Church\loop.mp4'));
      await player.open(const DVMediaSource.url('https://example.org/a.mp4'));
      await player.open(const DVMediaSource.asset('media/intro.mp4'));
      expect(native.calls, <String>[
        r'open:D:\Church\loop.mp4:video:-',
        'open:https://example.org/a.mp4:video:-',
        r'open:C:\App\data\flutter_assets\media\intro.mp4:video:-',
      ]);
      await player.dispose();
    });

    test('commands cross as asked: seconds become microseconds, the generation goes with the seek', () async {
      final native = FakeNative();
      final player = DVWindowsPlayer(native, autoPoll: false);
      await player.play();
      await player.pause();
      await player.seek(const Duration(seconds: 90), 6);
      await player.setVolume(0.25);
      expect(native.calls, <String>['play', 'pause', 'seek:90000000:6', 'volume:0.25']);
      await player.dispose();
    });

    test('polling hands over events in order', () async {
      final native = FakeNative();
      final player = DVWindowsPlayer(native, autoPoll: false);
      final events = await drain(player, native, <String>[
        '{"e":"ready","duration":3000}',
        '{"e":"playing"}',
        '{"e":"position","ms":100,"seek":0}',
      ]);
      expect(events.map((e) => e.runtimeType.toString()), <String>['DVMediaReady', 'DVMediaPlaying', 'DVMediaPosition']);
      await player.dispose();
    });

    test('a new picture reaches the box once, and an unchanged one is not copied again', () async {
      final native = FakeNative();
      final player = DVWindowsPlayer(native, autoPoll: false);
      native.picture = (serial: 7, width: 2, height: 1, rgba: Uint8List.fromList(<int>[1, 2, 3, 255, 4, 5, 6, 255]));
      player.poll();
      expect(player.frame.value?.width, 2);
      expect(player.frame.value?.rgba, <int>[1, 2, 3, 255, 4, 5, 6, 255]);
      final first = player.frame.value;
      player.poll();
      expect(identical(player.frame.value, first), isTrue, reason: 'same serial: nothing new to draw');
      native.picture = (serial: 8, width: 2, height: 1, rgba: Uint8List(8));
      player.poll();
      expect(identical(player.frame.value, first), isFalse);
      await player.dispose();
    });

    test('the speaker chosen for the player goes with the file', () async {
      final native = FakeNative();
      final player = DVWindowsPlayer(native, autoPoll: false, audioDevice: '{0.0.0.00000000}.{abc}');
      await player.open(const DVMediaSource.file(r'C:\a.mp3'), );
      expect(native.calls.single, r'open:C:\a.mp3:video:{0.0.0.00000000}.{abc}');
      await player.dispose();
    });

    test('an audio player asks for no picture', () async {
      final native = FakeNative();
      final player = DVWindowsPlayer(native, autoPoll: false, video: false);
      await player.open(const DVMediaSource.file(r'C:\a.mp3'));
      expect(native.calls.single, r'open:C:\a.mp3:audio:-');
      await player.dispose();
    });

    test('the speaker can be changed while it plays', () async {
      final native = FakeNative();
      final player = DVWindowsPlayer(native, autoPoll: false);
      player.setAudioDevice('speaker-2');
      player.setAudioDevice(null);
      expect(native.calls, <String>['device:speaker-2', 'device:-']);
      await player.dispose();
    });

    test('disposing frees the library player once and nothing works afterwards', () async {
      final native = FakeNative();
      final player = DVWindowsPlayer(native, autoPoll: false);
      await player.dispose();
      await player.dispose();
      expect(native.freed, 1);
      expect(() => player.play(), throwsStateError);
    });

    test('a library that could not make a player says so as a failure, not a crash', () async {
      final native = FakeNative(handle: 0);
      final player = DVWindowsPlayer(native, autoPoll: false);
      final seen = <DVMediaBackendEvent>[];
      player.events.listen(seen.add);
      await player.open(const DVMediaSource.file(r'C:\a.mp4'));
      await Future<void>.delayed(Duration.zero);
      expect(seen.single, isA<DVMediaFailed>());
    });

    test('capabilities say video is drawn and background audio is fine', () {
      final player = DVWindowsPlayer(FakeNative(), autoPoll: false);
      expect(player.capabilities.video, isTrue);
      expect(player.capabilities.backgroundAudio, isTrue);
      expect(player.capabilities.adaptiveStreaming, isFalse);
      unawaited(player.dispose());
    });
  });

  group('speakers', () {
    test('the list is read from the library: id, name and which one is the default', () {
      final native = FakeNative()
        ..devices = '[{"id":"{a}","name":"Speakers (Realtek)","default":true},{"id":"{b}","name":"HDMI","default":false}]';
      final outputs = DVWindowsMedia.audioOutputsFrom(native);
      expect(outputs.map((o) => o.name), <String>['Speakers (Realtek)', 'HDMI']);
      expect(outputs.first.isDefault, isTrue);
      expect(outputs.last.id, '{b}');
    });

    test('a library that cannot list gives an empty list, not an error', () {
      final native = FakeNative()..devices = 'not json';
      expect(DVWindowsMedia.audioOutputsFrom(native), isEmpty);
    });
  });

  group('the library file', () {
    test('where it looks: beside the program first, then the name alone', () {
      expect(
        dvWindowsMediaLibraryCandidates(executable: r'C:\Apps\mediabits\mediabits.exe', environment: <String, String>{}),
        <String>[r'C:\Apps\mediabits\dartvel_media_windows.dll', 'dartvel_media_windows.dll'],
      );
    });

    test('a path in the environment is tried before the others', () {
      expect(
        dvWindowsMediaLibraryCandidates(
            executable: r'C:\a\b.exe', environment: <String, String>{'DARTVEL_MEDIA_WINDOWS_DLL': r'D:\dev\x.dll'}).first,
        r'D:\dev\x.dll',
      );
    });
  });
}
