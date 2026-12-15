// One "server process" for the model sync tests: a Dart process of its own
// that shares nothing with the test but a Redis.
//
//   sync_child.dart <redis url> publish <tenant> <id> <text>
//   sync_child.dart <redis url> watch <tenant> <seconds>
//
// `watch` prints READY once it is subscribed, then one `GOT <id>:<text>` line
// for every change its tenant sees, and `PRESENT <member ids>` for presence.
import 'dart:async';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';

class Note {
  const Note(this.id, this.text);

  final String id;
  final String text;
}

Future<void> main(List<String> args) async {
  final String url = args[0];
  final String mode = args[1];
  final String tenant = args[2];
  DVModelSync.registerCodec<Note>(
    name: 'Note',
    encode: (Note n) => <String, Object?>{'id': n.id, 'text': n.text},
    decode: (Map<String, Object?> json) =>
        Note(json['id']! as String, json['text']! as String),
  );
  final DVRedisFanout fanout = await DVRedisFanout.connect(url);
  DVModelSync.useTransport(fanout.models);
  DVPresence.useTransport(fanout.presence);
  const DVTenants().currentTenant = tenant;

  if (mode == 'publish') {
    await DVModelSync.publish<Note>(
      Note(args[3], args[4]),
      kind: DVModelChangeKind.created,
    );
    await DVPresence.join('room', DVPresenceMember(id: 'pub-${args[3]}'));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await fanout.close();
    exit(0);
  }

  DVModelSync.changes<Note>().listen((DVModelChange<Note> change) {
    stdout.writeln('GOT ${change.model.id}:${change.model.text}');
  });
  DVPresence.channel('room').listen((DVPresenceEvent event) {
    stdout.writeln('PRESENT ${event.member.id}');
  });
  stdout.writeln('READY');
  await Future<void>.delayed(Duration(seconds: int.parse(args[3])));
  await fanout.close();
  exit(0);
}
