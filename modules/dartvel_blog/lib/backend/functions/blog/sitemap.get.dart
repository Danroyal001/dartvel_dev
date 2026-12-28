import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_blog/src/store.dart';

/// Every live blog page as a sitemap, written on request: the site's own
/// sitemap.xml is made at build time and cannot know a post written in
/// Studio since.
@DVBackendFunction(rawPath: '/_dartvel/blog/sitemap.xml')
Future<Response> blogSitemapXml(Request request) async => Response.text(
      await blogSitemap(request),
      headers: Headers()
        ..set('content-type', 'application/xml; charset=utf-8')
        ..set('cache-control', 'public, max-age=300'),
    );
