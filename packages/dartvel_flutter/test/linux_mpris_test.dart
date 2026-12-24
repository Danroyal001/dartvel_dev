// The Linux now-playing surface: MPRIS on the session bus, which is what
// GNOME's and KDE's media controls, playerctl and a headset's buttons read.
//
// Run against a private dbus-daemon, never the desktop's own bus. The quiet
// failures: properties that never change so the shell shows a stale title,
// a position in milliseconds where MPRIS reads microseconds, and buttons the
// shell shows that reach nothing.
@TestOn('linux')
library;

import 'dart:async';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show dvNowPlaying;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/platform/linux/linux_media_gst.dart';
import 'package:dartvel_flutter/src/platform/linux/linux_mpris.dart';
import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';

const String _player = 'org.mpris.MediaPlayer2.Player';
final DBusObjectPath _path = DBusObjectPath('/org/mpris/MediaPlayer2');

void main() {
  Process? daemon;
  String? address;
  final bool hasDaemon = File('/usr/bin/dbus-daemon').existsSync();

  setUpAll(() async {
    if (!hasDaemon) return;
    daemon = await Process.start('dbus-daemon',
        <String>['--session', '--nofork', '--print-address']);
    address = (await daemon!.stdout
            .transform(const SystemEncoding().decoder)
            .first)
        .trim();
  });

  tearDownAll(() => daemon?.kill());

  late DBusClient service;
  late DBusClient shell;
  late DVMprisNowPlaying mpris;

  setUp(() async {
    if (!hasDaemon) return;
    service = DBusClient(DBusAddress(address!));
    shell = DBusClient(DBusAddress(address!));
    // A clock that stands still, so an extrapolated position is exact.
    mpris = DVMprisNowPlaying(
        client: service, identity: 'dartvel_test', now: () => DateTime(2026));
  });

  tearDown(() async {
    if (!hasDaemon) return;
    await mpris.close();
    await shell.close();
  });

  DBusRemoteObject remote() =>
      DBusRemoteObject(shell, name: mpris.busName, path: _path);

  test('publishing claims an MPRIS name and exposes the metadata', () async {
    await mpris.publish(
      const DVMediaSession(title: 'Episode 4', artist: 'The Show', album: 'S1'),
      const DVNowPlayingState(
          playing: true,
          position: Duration(seconds: 5),
          duration: Duration(minutes: 30)),
    );
    expect(mpris.busName, 'org.mpris.MediaPlayer2.dartvel_test');
    final List<String> names = await shell.listNames();
    expect(names, contains(mpris.busName));

    final DBusRemoteObject player = remote();
    expect(
        (await player.getProperty(_player, 'PlaybackStatus')).asString(),
        'Playing');
    final Map<String, DBusValue> metadata =
        (await player.getProperty(_player, 'Metadata')).asStringVariantDict();
    expect(metadata['xesam:title']!.asString(), 'Episode 4');
    expect(metadata['xesam:artist']!.asStringArray().toList(), <String>['The Show']);
    expect(metadata['xesam:album']!.asString(), 'S1');
    // Microseconds, as MPRIS has it.
    expect(metadata['mpris:length']!.asInt64(), 30 * 60 * 1000000);
    expect((await player.getProperty(_player, 'Position')).asInt64(), 5000000);
    expect((await player.getProperty(_player, 'CanSeek')).asBoolean(), isTrue);
  }, skip: hasDaemon ? null : 'no dbus-daemon');

  test('a change is announced so the shell redraws', () async {
    await mpris.publish(const DVMediaSession(title: 'A'),
        const DVNowPlayingState(playing: true, position: .zero, duration: .zero));
    final Completer<Map<String, DBusValue>> changed =
        Completer<Map<String, DBusValue>>();
    final StreamSubscription<DBusPropertiesChangedSignal> sub =
        DBusRemoteObject(shell, name: mpris.busName, path: _path)
            .propertiesChanged
            .listen((DBusPropertiesChangedSignal signal) {
      if (!changed.isCompleted) changed.complete(signal.changedProperties);
    });
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await mpris.publish(const DVMediaSession(title: 'A'),
        const DVNowPlayingState(playing: false, position: .zero, duration: .zero));
    final Map<String, DBusValue> props =
        await changed.future.timeout(const Duration(seconds: 5));
    expect(props['PlaybackStatus']!.asString(), 'Paused');
    await sub.cancel();
  }, skip: hasDaemon ? null : 'no dbus-daemon');

  test('the shell\'s buttons arrive as commands', () async {
    await mpris.publish(const DVMediaSession(title: 'A'),
        const DVNowPlayingState(
            playing: true,
            position: Duration(seconds: 20),
            duration: Duration(minutes: 3)));
    final List<DVMediaCommand> commands = <DVMediaCommand>[];
    final StreamSubscription<DVMediaCommand> sub =
        mpris.commands.listen(commands.add);
    final DBusRemoteObject player = remote();
    await player.callMethod(_player, 'PlayPause', const <DBusValue>[]);
    await player.callMethod(_player, 'Pause', const <DBusValue>[]);
    await player.callMethod(_player, 'Play', const <DBusValue>[]);
    await player.callMethod(_player, 'Stop', const <DBusValue>[]);
    // Seek is relative, in microseconds.
    await player.callMethod(_player, 'Seek', <DBusValue>[const DBusInt64(10000000)]);
    await player.callMethod(_player, 'SetPosition',
        <DBusValue>[DBusObjectPath('/dev/dartvel/track'), const DBusInt64(42000000)]);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(commands, <DVMediaCommand>[
      const DVMediaCommand(DVTransportAction.togglePlay),
      const DVMediaCommand(DVTransportAction.pause),
      const DVMediaCommand(DVTransportAction.play),
      const DVMediaCommand(DVTransportAction.stop),
      const DVMediaCommand(DVTransportAction.seekTo,
          position: Duration(seconds: 30)),
      const DVMediaCommand(DVTransportAction.seekTo,
          position: Duration(seconds: 42)),
    ]);
    await sub.cancel();
  }, skip: hasDaemon ? null : 'no dbus-daemon');

  test('clearing takes the player off the bus', () async {
    await mpris.publish(const DVMediaSession(title: 'A'),
        const DVNowPlayingState(playing: true, position: .zero, duration: .zero));
    await mpris.clear();
    expect(await shell.listNames(), isNot(contains(mpris.busName)));
  }, skip: hasDaemon ? null : 'no dbus-daemon');

  test('no session bus: publishing is a no-op rather than a crash', () async {
    final DVMprisNowPlaying offline = DVMprisNowPlaying(
        client: DBusClient(DBusAddress('unix:path=/nonexistent/dartvel-bus')),
        identity: 'x');
    await offline.publish(const DVMediaSession(title: 'A'),
        const DVNowPlayingState(playing: true, position: .zero, duration: .zero));
    expect(offline.lastFailure, isNotNull);
    await offline.close();
  });

  // The binding is what puts MPRIS in front of every player: a player
  // claims the process's now-playing surface, never a backend by name.
  test('the Linux media binding puts players on MPRIS', () async {
    DVLinuxMedia.registerNowPlaying(
        client: DBusClient(DBusAddress(address!)), identity: 'dartvel_bound');
    addTearDown(DVMediaBackends.reset);
    final Object player = Object();
    await dvNowPlaying.claim(
      player,
      const DVMediaSession(title: 'Through the binding'),
      const DVNowPlayingState(playing: true, position: .zero, duration: .zero),
      onCommand: (_) {},
    );
    expect(await shell.listNames(),
        contains('org.mpris.MediaPlayer2.dartvel_bound'));
    await dvNowPlaying.release(player);
    expect(await shell.listNames(),
        isNot(contains('org.mpris.MediaPlayer2.dartvel_bound')));
  }, skip: hasDaemon ? null : 'no dbus-daemon');
}
