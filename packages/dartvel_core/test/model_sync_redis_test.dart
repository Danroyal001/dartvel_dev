// Model sync and presence across server instances, over Redis.
//
// What was built before this carried a change inside one process only, so a
// save on one instance reached no watcher on another, and nothing said so.
// The tests that matter here are the ones where "worked" and "worked on one
// machine" look the same: a process hearing its own echo and delivering every
// change twice, a tenant's change reaching another tenant's watcher on the
// other instance, a Redis that drops the connection and is never heard from
// again, a junk message on the channel taking a server down, and a save that
// fails because Redis was down after the row was already written.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

import 'support/local_redis.dart';

class Note {
  const Note(this.id, this.text);

  final String id;
  final String text;
}

Future<void> eventually(
  bool Function() condition, {
  String reason = 'it never became true',
  Duration within = const Duration(seconds: 10),
}) async {
  final DateTime deadline = DateTime.now().add(within);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail(reason);
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
}

Future<void> main() async {
  final LocalRedis? redis = await LocalRedis.start();
  if (redis == null) {
    test('model sync over redis (skipped: no redis-server on this machine)',
        () {},
        skip: 'Install redis-server to run the Redis fanout tests.');
    return;
  }
  tearDownAll(redis.stop);

  late DVRedisClient inspector;
  setUp(() async {
    inspector = await DVRedisClient.connect(port: redis.port);
    await inspector.command(<String>['FLUSHDB']);
  });
  tearDown(() async {
    await inspector.close();
    await DVModelSync.reset();
    await DVPresence.reset();
    DVTenants.reset();
  });

  group('the fanout between two instances', () {
    late DVRedisFanout first;
    late DVRedisFanout second;

    setUp(() async {
      first = await DVRedisFanout.connect(redis.url);
      second = await DVRedisFanout.connect(redis.url);
    });
    tearDown(() async {
      await first.close();
      await second.close();
    });

    test('a change sent by one instance arrives at the other, whole', () async {
      final List<Map<String, Object?>> heard = <Map<String, Object?>>[];
      second.models.incoming.listen(heard.add);

      await first.models.send(<String, Object?>{
        'type': 'Note',
        'kind': 'created',
        'tenant': 'acme',
        'model': <String, Object?>{'id': 'n1', 'text': 'héllo, 世界'},
      });

      await eventually(() => heard.isNotEmpty);
      expect(heard.single['type'], 'Note');
      expect(heard.single['tenant'], 'acme');
      expect((heard.single['model']! as Map)['text'], 'héllo, 世界',
          reason: 'multi-byte text must survive the wire');
    });

    test('an instance does not hear itself: that would deliver every change '
        'twice', () async {
      final List<Map<String, Object?>> own = <Map<String, Object?>>[];
      final List<Map<String, Object?>> other = <Map<String, Object?>>[];
      first.models.incoming.listen(own.add);
      second.models.incoming.listen(other.add);

      await first.models.send(<String, Object?>{'type': 'Note', 'kind': 'created'});

      await eventually(() => other.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(own, isEmpty);
      expect(other, hasLength(1));
    });

    test('model changes and presence travel on their own channels', () async {
      final List<Map<String, Object?>> models = <Map<String, Object?>>[];
      final List<Map<String, Object?>> presence = <Map<String, Object?>>[];
      second.models.incoming.listen(models.add);
      second.presence.incoming.listen(presence.add);

      await first.presence.send(<String, Object?>{'op': 'join', 'channel': 'room'});

      await eventually(() => presence.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(models, isEmpty);
    });

    test('two prefixes are two applications on one Redis', () async {
      final DVRedisFanout other =
          await DVRedisFanout.connect(redis.url, prefix: 'other:');
      addTearDown(other.close);
      final List<Map<String, Object?>> heard = <Map<String, Object?>>[];
      other.models.incoming.listen(heard.add);
      final List<Map<String, Object?>> mine = <Map<String, Object?>>[];
      second.models.incoming.listen(mine.add);

      await first.models.send(<String, Object?>{'type': 'Note'});

      await eventually(() => mine.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(heard, isEmpty);
    });

    test('junk on the channel is ignored, and the next real change still '
        'arrives', () async {
      final List<Map<String, Object?>> heard = <Map<String, Object?>>[];
      second.models.incoming.listen(heard.add);

      await inspector.command(<String>['PUBLISH', 'dartvel:sync:models', 'not json']);
      await inspector.command(<String>['PUBLISH', 'dartvel:sync:models', '[1,2]']);
      await inspector.command(<String>['PUBLISH', 'dartvel:sync:models', '{"o":1}']);
      await first.models.send(<String, Object?>{'type': 'Note', 'kind': 'created'});

      await eventually(() => heard.isNotEmpty);
      expect(heard, hasLength(1));
    });

    test('a dropped connection is reconnected, and changes arrive again',
        () async {
      final List<Map<String, Object?>> heard = <Map<String, Object?>>[];
      second.models.incoming.listen(heard.add);
      await first.models.send(<String, Object?>{'type': 'Note', 'n': 1});
      await eventually(() => heard.length == 1);

      // Redis closes every subscriber connection, as a failover or a network
      // blip does.
      await inspector.command(<String>['CLIENT', 'KILL', 'TYPE', 'pubsub']);
      await eventually(() => second.reconnects >= 1,
          reason: 'the subscriber never noticed the connection was gone');

      // Nothing sent while it was away is replayed: pub/sub does not keep it.
      // What matters is that it listens again.
      await eventually(() {
        unawaited(first.models.send(<String, Object?>{'type': 'Note', 'n': 2}));
        return heard.any((Map<String, Object?> e) => e['n'] == 2);
      }, reason: 'after a reconnect no change was ever heard again');
    });

    test('a publisher whose connection was dropped sends again after it',
        () async {
      final List<Map<String, Object?>> heard = <Map<String, Object?>>[];
      second.models.incoming.listen(heard.add);
      await first.models.send(<String, Object?>{'type': 'Note', 'n': 1});
      await eventually(() => heard.length == 1);

      await inspector.command(<String>['CLIENT', 'KILL', 'TYPE', 'normal', 'SKIPME', 'yes']);

      await eventually(() {
        first.models
            .send(<String, Object?>{'type': 'Note', 'n': 2})
            .catchError((Object _) {});
        return heard.any((Map<String, Object?> e) => e['n'] == 2);
      }, reason: 'the publisher never recovered');
    });
  });

  group('DVModelSync over the fanout', () {
    late DVRedisFanout fanout;

    setUp(() async {
      DVModelSync.registerCodec<Note>(
        name: 'Note',
        encode: (Note n) => <String, Object?>{'id': n.id, 'text': n.text},
        decode: (Map<String, Object?> json) =>
            Note(json['id']! as String, json['text']! as String),
      );
      fanout = await DVRedisFanout.connect(redis.url);
      DVModelSync.useTransport(fanout.models);
    });
    tearDown(() => fanout.close());

    test('a save whose change cannot be sent is still saved and heard locally',
        () async {
      final List<String> heard = <String>[];
      DVModelSync.changes<Note>().listen((DVModelChange<Note> c) => heard.add(c.model.id));
      // Redis goes away after the row was written.
      DVModelSync.useTransport(_FailingTransport());

      await DVModelSync.publish<Note>(const Note('n1', 'x'),
          kind: DVModelChangeKind.created);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(heard, <String>['n1'],
          reason: 'the write succeeded; failing the request because a '
              'notification could not be sent loses the user\'s save');
    });
  });

  group('across real processes', () {
    Future<Process> spawn(List<String> args) => Process.start(
          Platform.resolvedExecutable,
          <String>['test/support/sync_child.dart', redis.url, ...args],
        );

    Future<List<String>> lines(Process p, {required String until}) async {
      final List<String> out = <String>[];
      final Completer<void> ready = Completer<void>();
      p.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((String l) {
        out.add(l);
        if (l == until && !ready.isCompleted) ready.complete();
      });
      p.stderr.drain<void>();
      await ready.future.timeout(const Duration(seconds: 60));
      return out;
    }

    test('a save on one server reaches a watcher on another, in its own '
        'tenant only', () async {
      final Process acme = await spawn(<String>['watch', 'acme', '170']);
      final Process globex = await spawn(<String>['watch', 'globex', '170']);
      final List<String> acmeOut = await lines(acme, until: 'READY');
      final List<String> globexOut = await lines(globex, until: 'READY');

      final Process publisher =
          await spawn(<String>['publish', 'acme', 'n7', 'hello']);
      publisher.stdout.drain<void>();
      publisher.stderr.drain<void>();
      expect(await publisher.exitCode.timeout(const Duration(minutes: 3)), 0);

      await eventually(() => acmeOut.contains('GOT n7:hello'),
          within: const Duration(seconds: 90),
          reason: 'the other instance never heard the change: $acmeOut');
      expect(acmeOut.where((String l) => l.startsWith('GOT')), hasLength(1),
          reason: 'delivered once');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(globexOut.where((String l) => l.startsWith('GOT')), isEmpty,
          reason: 'another tenant\'s change must not cross');
      expect(acmeOut, contains('PRESENT pub-n7'),
          reason: 'presence joined on one instance shows on the other');

      acme.kill();
      globex.kill();
    }, timeout: const Timeout(Duration(minutes: 4)));
  });
}

class _FailingTransport implements DVModelSyncTransport {
  @override
  Stream<Map<String, Object?>> get incoming => const Stream<Map<String, Object?>>.empty();

  @override
  Future<void> send(Map<String, Object?> envelope) =>
      Future<void>.error(const DVRedisException('connection closed'));
}
