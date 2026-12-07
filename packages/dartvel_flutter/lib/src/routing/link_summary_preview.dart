/// The card a link shows when there is no page of the app to build for it:
/// a link to another site, a file, an email address or a phone number, or a
/// route of the app that registered no preview.
///
/// It says what the destination is straight away (its kind and address), and
/// fills in what the destination says about itself -- title, description,
/// site name, icon and image -- once that arrives:
///
/// - another site: from the app's own server (`/_dartvel/link-preview`, a
///   built-in of every Dartvel server), which fetches the page with SSRF
///   checks and serves its image and icon from the app's own origin, so the
///   page's Content-Security-Policy is untouched;
/// - a route of the app on the web: from the route's own server-rendered
///   document, on the same origin;
/// - a file, `mailto:`, `tel:` and anything else: nothing is fetched.
///
/// On the plain `web` target there is no server to ask, so a link to another
/// site keeps the address card.
library dartvel_flutter.routing.link_summary_preview;

import 'dart:async';
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart'
    show
        DVLinkKind,
        DVLinkPreviewData,
        DVLinkPreviewServer,
        dvLinkKindOf,
        dvParseLinkPreview;
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import '../../dartvel_flutter.dart' show DV;
import 'link_interception.dart' show dvSameWebOrigin;

/// Where a link's card gets what its destination says about itself.
abstract final class DVLinkSummaries {
  /// Loads the summary of [href], or null when there is nothing to add to the
  /// address card. Replaceable for tests and for a host that answers it
  /// another way.
  static Future<DVLinkPreviewData?> Function(String href) load = _load;

  static final Map<String, Future<DVLinkPreviewData?>> _memo =
      <String, Future<DVLinkPreviewData?>>{};

  /// [load]ed once per address for the life of the app: a reader resting on
  /// the same link twice is not two fetches.
  static Future<DVLinkPreviewData?> of(String href) {
    if (_memo.length > 500) _memo.clear();
    return _memo.putIfAbsent(
      href,
      () => load(href).then<DVLinkPreviewData?>(
        (DVLinkPreviewData? data) => data,
        onError: (Object _) => null,
      ),
    );
  }

  @visibleForTesting
  static void reset() {
    load = _load;
    _memo.clear();
  }

  static const Duration _patience = Duration(seconds: 8);

  static Future<DVLinkPreviewData?> _load(String href) async {
    if (dvLinkKindOf(href).kind != DVLinkKind.page) return null;
    final Uri? target = Uri.tryParse(href);
    if (target == null) return null;
    final bool sameSite = !target.hasScheme ||
        (kIsWeb && dvSameWebOrigin(target, Uri.base));
    // An address with another scheme and not on this site (an extension's own
    // pages, say) has no web page to summarise.
    if (!sameSite && !target.isScheme('http') && !target.isScheme('https')) return null;
    if (sameSite) {
      // A page of this app: its own server-rendered document says what it
      // is. Only on the web, where there is a document on this origin.
      if (!kIsWeb) return null;
      final Uri url = Uri.base.resolveUri(target);
      final http.Response response = await http.get(url, headers: const <String, String>{
        'accept': 'text/html',
      }).timeout(_patience);
      final String type = response.headers['content-type'] ?? '';
      if (response.statusCode != 200 || !type.contains('text/html')) {
        return null;
      }
      final DVLinkPreviewData data = dvParseLinkPreview(response.body, url);
      // A picture from another origin would be fetched by the browser itself,
      // which the page's policy may refuse; the page's own pictures are fine.
      String? local(String? image) {
        if (image == null) return null;
        final Uri? parsed = Uri.tryParse(image);
        return parsed != null && dvSameWebOrigin(parsed, Uri.base) ? image : null;
      }

      return DVLinkPreviewData(
        url: href,
        title: data.title,
        description: data.description,
        siteName: data.siteName,
        image: local(data.image),
        icon: local(data.icon),
      );
    }
    final Uri? server = _server();
    if (server == null) return null;
    final Uri endpoint = server.resolve(DVLinkPreviewServer.path).replace(
      queryParameters: <String, String>{'url': href},
    );
    final http.Response response = await http.get(endpoint, headers: const <String, String>{
      'accept': 'application/json',
    }).timeout(_patience);
    if (response.statusCode != 200 ||
        !(response.headers['content-type'] ?? '').contains('json')) {
      return null;
    }
    final Object? json = jsonDecode(response.body);
    if (json is! Map) return null;
    final DVLinkPreviewData data =
        DVLinkPreviewData.fromJson(json.cast<String, Object?>());
    // The image and icon are paths on that server.
    String? onServer(String? path) {
      if (path == null || !path.startsWith(DVLinkPreviewServer.imagePath)) {
        return null;
      }
      return server.resolve(path).toString();
    }

    return data.copyWith(url: href, image: onServer(data.image), icon: onServer(data.icon));
  }

  /// The app's own server, or null where it has none to ask.
  static Uri? _server() {
    if (kIsWeb) {
      // A web-server build is served by its own binary. A plain `web` build
      // sits on a static host with nothing at /_dartvel/.
      return const bool.fromEnvironment('DARTVEL_WEB_SERVER') ? Uri.base : null;
    }
    try {
      final String base = DV.baseUrl;
      return base.isEmpty ? null : Uri.parse(base);
    } on Object {
      return null;
    }
  }
}

/// The icon for what a link points at.
IconData dvLinkKindIcon(DVLinkKind kind, String label) => switch (kind) {
      DVLinkKind.email => Icons.mail_outline,
      DVLinkKind.phone => Icons.call_outlined,
      DVLinkKind.message => Icons.sms_outlined,
      DVLinkKind.file when label == 'PDF document' => Icons.picture_as_pdf_outlined,
      DVLinkKind.file when label == 'Contact card' => Icons.contact_page_outlined,
      DVLinkKind.file when label == 'Calendar event' => Icons.event_outlined,
      DVLinkKind.file when label == 'Image' => Icons.image_outlined,
      DVLinkKind.file => Icons.insert_drive_file_outlined,
      DVLinkKind.page => Icons.public,
      DVLinkKind.other => Icons.link,
    };

/// The body of a summary card: what the destination is, then what it says
/// about itself once that has arrived.
class DVLinkSummaryPreview extends StatefulWidget {
  const DVLinkSummaryPreview({
    super.key,
    required this.href,
    required this.address,
    this.name,
    this.internal = false,
  });

  /// Where the link goes, as its anchor's href says it.
  final String href;

  /// The address line at the foot of the card.
  final String address;

  /// The link's own name, shown when the destination gives no title.
  final String? name;

  /// A route of this app rather than another site.
  final bool internal;

  @override
  State<DVLinkSummaryPreview> createState() => _DVLinkSummaryPreviewState();
}

class _DVLinkSummaryPreviewState extends State<DVLinkSummaryPreview> {
  Future<DVLinkPreviewData?>? _summary;
  late ({DVLinkKind kind, String label}) _kind;

  @override
  void initState() {
    super.initState();
    _kind = dvLinkKindOf(widget.href);
    if (_kind.kind == DVLinkKind.page) {
      _summary = DVLinkSummaries.of(widget.href);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Future<DVLinkPreviewData?>? summary = _summary;
    if (summary == null) return _body(context, null);
    return FutureBuilder<DVLinkPreviewData?>(
      future: summary,
      builder: (BuildContext context, AsyncSnapshot<DVLinkPreviewData?> snapshot) =>
          _body(context, snapshot.data),
    );
  }

  Widget _body(BuildContext context, DVLinkPreviewData? data) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final String label = widget.internal ? 'Page on this site' : _kind.label;
    final String? title = data?.title ?? widget.name;
    final String? site = data?.siteName;
    final String? image = data?.image;
    final String? icon = data?.icon;
    final Widget kindIcon = Icon(
      widget.internal ? Icons.article_outlined : dvLinkKindIcon(_kind.kind, _kind.label),
      size: 16,
      color: colors.onSurfaceVariant,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (image != null)
          SizedBox(
            height: 150,
            child: ColoredBox(
              color: colors.surfaceContainerHighest,
              child: Image.network(
                image,
                fit: BoxFit.cover,
                // A picture that does not load leaves its band empty rather
                // than an error glyph in the middle of the card.
                errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
                    const SizedBox.shrink(),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  SizedBox.square(
                    dimension: 16,
                    child: icon == null
                        ? kindIcon
                        : Image.network(
                            icon,
                            width: 16,
                            height: 16,
                            errorBuilder: (BuildContext context, Object error,
                                    StackTrace? stack) =>
                                kindIcon,
                          ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      site == null || site.isEmpty ? label : '$site · $label',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              if (title != null && title.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
              if (data?.description case final String description
                  when description.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: colors.surfaceContainerHighest,
          child: Text(
            widget.address,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}
