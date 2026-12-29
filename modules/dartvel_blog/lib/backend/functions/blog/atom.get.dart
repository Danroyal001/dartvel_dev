import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_blog/src/feeds.dart';
import 'package:dartvel_blog/src/store.dart';

/// The blog's Atom feed.
@DVBackendFunction(rawPath: '/_dartvel/blog/atom.xml')
Future<Response> blogAtomFeed(Request request) async => Response.text(
      blogAtom(await blogFeedFor(request)),
      headers: Headers()
        ..set('content-type', 'application/atom+xml; charset=utf-8')
        ..set('cache-control', 'public, max-age=300'),
    );
