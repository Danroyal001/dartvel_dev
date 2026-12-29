import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_blog/src/feeds.dart';
import 'package:dartvel_blog/src/store.dart';

/// The blog's RSS 2.0 feed, outside the API base path so a feed reader can
/// be given it as it is.
@DVBackendFunction(rawPath: '/_dartvel/blog/rss.xml')
Future<Response> blogRssFeed(Request request) async => Response.text(
      blogRss(await blogFeedFor(request)),
      headers: Headers()
        ..set('content-type', 'application/rss+xml; charset=utf-8')
        ..set('cache-control', 'public, max-age=300'),
    );
