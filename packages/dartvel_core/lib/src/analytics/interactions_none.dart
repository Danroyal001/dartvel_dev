// Outside a browser: no landing address, no tab session, no beacon. Batches
// are posted over HTTP where dart:io is, and dropped where nothing can send.
import 'interactions.dart';
import 'interactions_io.dart'
    if (dart.library.js_interop) 'interactions_io_none.dart' as io;

Uri? dvInteractionLanding() => null;

String? dvInteractionReferrer() => null;

bool dvDoNotTrack() => false;

DVInteractionSession dvInteractionSession(String key) =>
    DVMemoryInteractionSession();

Future<bool> dvSendInteractions(Uri endpoint, String body,
        {required bool beacon}) =>
    io.dvPostInteractions(endpoint, body);

void dvOnPageHidden(void Function() hidden) {}
