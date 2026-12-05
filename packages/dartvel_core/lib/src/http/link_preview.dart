/// What a link points at, read from the page there: the card a Dartvel link
/// shows on a resting pointer, a keyboard focus or a long press.
///
/// A link into the app previews the page itself, built live. A link to
/// another site has no page to build, so its card is made of what the site
/// says about itself -- its `<title>`, meta description and the Open Graph and
/// Twitter tags every share sheet reads. A link to a file, an email address
/// or a phone number says what it is and where it goes.
///
/// Everything here is plain text by the time it leaves: entities decoded,
/// markup dropped, control characters removed, lengths capped. Nothing a
/// remote page wrote is ever rendered as HTML.
library dartvel_core.http.link_preview;

/// What kind of destination a link has.
enum DVLinkKind {
  /// A web page: the card can show its title, description and image.
  page,

  /// A file served as itself -- a PDF, a contact card, an archive.
  file,

  /// A `mailto:` address.
  email,

  /// A `tel:` number.
  phone,

  /// An `sms:` number.
  message,

  /// Any other scheme.
  other,
}

/// What a link's card shows.
final class DVLinkPreviewData {
  const DVLinkPreviewData({
    required this.url,
    this.kind = DVLinkKind.page,
    this.label,
    this.title,
    this.description,
    this.siteName,
    this.image,
    this.icon,
  });

  /// The address the link names.
  final String url;

  final DVLinkKind kind;

  /// What the destination is, in words: "PDF document", "Email".
  final String? label;

  final String? title;
  final String? description;

  /// The site's own name (`og:site_name`), or its host.
  final String? siteName;

  /// The page's share image. An absolute http(s) URL when read from a page; a
  /// path on the app's own server once the server has offered it.
  final String? image;

  /// The site's icon, as [image].
  final String? icon;

  DVLinkPreviewData copyWith({String? image, String? icon, String? url}) =>
      DVLinkPreviewData(
        url: url ?? this.url,
        kind: kind,
        label: label,
        title: title,
        description: description,
        siteName: siteName,
        image: image ?? this.image,
        icon: icon ?? this.icon,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'url': url,
        'kind': kind.name,
        if (label != null) 'label': label,
        if (title != null) 'title': title,
        if (description != null) 'description': description,
        if (siteName != null) 'siteName': siteName,
        if (image != null) 'image': image,
        if (icon != null) 'icon': icon,
      };

  /// Reads what [toJson] wrote. Anything that is not a string is ignored and
  /// every string is cleaned and capped again: the JSON came over a network.
  factory DVLinkPreviewData.fromJson(Map<String, Object?> json) {
    String? text(String key, int max) {
      final Object? value = json[key];
      return value is String ? _clean(value, max) : null;
    }

    final Object? kind = json['kind'];
    return DVLinkPreviewData(
      url: text('url', 2048) ?? '',
      kind: DVLinkKind.values.firstWhere(
        (DVLinkKind k) => k.name == kind,
        orElse: () => DVLinkKind.page,
      ),
      label: text('label', 60),
      title: text('title', _titleMax),
      description: text('description', _descriptionMax),
      siteName: text('siteName', 80),
      image: text('image', 2048),
      icon: text('icon', 2048),
    );
  }
}

const int _titleMax = 160;
const int _descriptionMax = 300;

/// What a link to a file is called, by its extension.
const Map<String, String> _fileLabels = <String, String>{
  'pdf': 'PDF document',
  'vcf': 'Contact card',
  'vcard': 'Contact card',
  'ics': 'Calendar event',
  'doc': 'Word document',
  'docx': 'Word document',
  'odt': 'Document',
  'rtf': 'Document',
  'txt': 'Text file',
  'md': 'Text file',
  'csv': 'Spreadsheet',
  'xls': 'Spreadsheet',
  'xlsx': 'Spreadsheet',
  'ods': 'Spreadsheet',
  'ppt': 'Presentation',
  'pptx': 'Presentation',
  'odp': 'Presentation',
  'key': 'Presentation',
  'zip': 'Archive',
  'gz': 'Archive',
  'tgz': 'Archive',
  'tar': 'Archive',
  'rar': 'Archive',
  '7z': 'Archive',
  'png': 'Image',
  'jpg': 'Image',
  'jpeg': 'Image',
  'gif': 'Image',
  'webp': 'Image',
  'avif': 'Image',
  'svg': 'Image',
  'mp3': 'Audio',
  'm4a': 'Audio',
  'wav': 'Audio',
  'ogg': 'Audio',
  'flac': 'Audio',
  'mp4': 'Video',
  'webm': 'Video',
  'mov': 'Video',
  'mkv': 'Video',
  'apk': 'Android app',
  'aab': 'Android app',
  'ipa': 'iOS app',
  'dmg': 'Installer',
  'pkg': 'Installer',
  'exe': 'Installer',
  'msi': 'Installer',
  'deb': 'Installer',
  'rpm': 'Installer',
  'json': 'JSON file',
  'xml': 'XML file',
  'epub': 'E-book',
};

/// What a response of [contentType] is called, when it is not HTML.
String dvLinkFileLabelForType(String contentType) {
  final String type = contentType.split(';').first.trim().toLowerCase();
  return switch (type) {
    'application/pdf' => 'PDF document',
    'text/vcard' || 'text/x-vcard' => 'Contact card',
    'text/calendar' => 'Calendar event',
    'application/zip' || 'application/gzip' || 'application/x-tar' => 'Archive',
    'application/json' => 'JSON file',
    'text/plain' => 'Text file',
    'text/csv' => 'Spreadsheet',
    _ when type.startsWith('image/') => 'Image',
    _ when type.startsWith('audio/') => 'Audio',
    _ when type.startsWith('video/') => 'Video',
    _ => 'File',
  };
}

/// What [href] is, without fetching it: its [DVLinkKind] and a label.
///
/// A link is a file when its path ends in a file extension Dartvel knows
/// (`.pdf`, `.vcf`, `.zip`...). Relative addresses are read as paths on the
/// app's own site.
({DVLinkKind kind, String label}) dvLinkKindOf(String href) {
  final Uri? uri = Uri.tryParse(href.trim());
  if (uri == null) return (kind: DVLinkKind.other, label: 'Link');
  switch (uri.scheme.toLowerCase()) {
    case 'mailto':
      return (kind: DVLinkKind.email, label: 'Email');
    case 'tel':
      return (kind: DVLinkKind.phone, label: 'Phone call');
    case 'sms':
      return (kind: DVLinkKind.message, label: 'Text message');
    case '':
    case 'http':
    case 'https':
      final String path = uri.path;
      final int slash = path.lastIndexOf('/');
      final String last = path.substring(slash + 1);
      final int dot = last.lastIndexOf('.');
      if (dot > 0) {
        final String? label = _fileLabels[last.substring(dot + 1).toLowerCase()];
        if (label != null) return (kind: DVLinkKind.file, label: label);
      }
      return (kind: DVLinkKind.page, label: 'Web page');
    default:
      return (kind: DVLinkKind.other, label: 'Link');
  }
}

/// The card for a page, read from [html] fetched from [pageUrl].
///
/// Titles prefer `og:title`, then `twitter:title`, then `<title>`;
/// descriptions `og:description`, `twitter:description`, then the meta
/// description; the site name is `og:site_name`, `application-name`, or the
/// host without `www.`. The image is `og:image` (or `twitter:image`) and the
/// icon the first `rel=icon` that is not SVG, then `apple-touch-icon`, then
/// `/favicon.ico`; both resolved against [pageUrl] and kept only when they
/// are http(s).
DVLinkPreviewData dvParseLinkPreview(String html, Uri pageUrl) {
  // Only the head says anything about the page, and scripts, styles and
  // comments say nothing at all -- a meta tag written inside a script string
  // is not the page's.
  final int headEnd = html.toLowerCase().indexOf('</head');
  String head = headEnd < 0 ? html : html.substring(0, headEnd);
  head = head
      .replaceAll(RegExp(r'<!--[\s\S]*?(-->|$)'), ' ')
      .replaceAll(
          RegExp(r'<(script|style|template)\b[\s\S]*?(</\1\s*>|$)',
              caseSensitive: false),
          ' ');

  final Map<String, String> meta = <String, String>{};
  for (final RegExpMatch tag
      in RegExp(r'<meta\b([^>]*)>', caseSensitive: false).allMatches(head)) {
    final Map<String, String> attributes = _attributes(tag.group(1)!);
    final String? key = (attributes['property'] ?? attributes['name'])
        ?.trim()
        .toLowerCase();
    final String? content = attributes['content'];
    if (key == null || content == null) continue;
    meta.putIfAbsent(key, () => content);
  }

  final List<(String rel, String href, String type)> icons =
      <(String, String, String)>[];
  for (final RegExpMatch tag
      in RegExp(r'<link\b([^>]*)>', caseSensitive: false).allMatches(head)) {
    final Map<String, String> attributes = _attributes(tag.group(1)!);
    final String rel = (attributes['rel'] ?? '').toLowerCase();
    final String? href = attributes['href'];
    if (href == null || !rel.split(RegExp(r'\s+')).any(
        (String word) => word == 'icon' || word == 'apple-touch-icon')) {
      continue;
    }
    icons.add((rel, href, (attributes['type'] ?? '').toLowerCase()));
  }

  final String? titleTag = RegExp(r'<title\b[^>]*>([\s\S]*?)</title',
          caseSensitive: false)
      .firstMatch(head)
      ?.group(1);

  String? first(List<String?> values, int max) {
    for (final String? value in values) {
      if (value == null) continue;
      final String cleaned = _clean(_decodeEntities(value), max);
      if (cleaned.isNotEmpty) return cleaned;
    }
    return null;
  }

  String? absolute(String? raw) {
    if (raw == null) return null;
    final String trimmed = _decodeEntities(raw).trim();
    if (trimmed.isEmpty) return null;
    final Uri? resolved = Uri.tryParse(trimmed);
    if (resolved == null) return null;
    final Uri url = pageUrl.resolveUri(resolved);
    if (url.scheme != 'http' && url.scheme != 'https') return null;
    if (url.host.isEmpty) return null;
    final String text = url.toString();
    return text.length > 2048 ? null : text;
  }

  bool isSvg((String, String, String) icon) =>
      icon.$3.contains('svg') ||
      icon.$2.toLowerCase().split('?').first.endsWith('.svg');
  String? icon;
  for (final (String rel, String href, String type) candidate in icons) {
    if (isSvg(candidate) || candidate.$1.contains('mask-icon')) continue;
    if (!candidate.$1.split(RegExp(r'\s+')).contains('icon')) continue;
    icon = absolute(candidate.$2);
    if (icon != null) break;
  }
  if (icon == null) {
    for (final (String rel, String href, String type) candidate in icons) {
      if (isSvg(candidate)) continue;
      icon = absolute(candidate.$2);
      if (icon != null) break;
    }
  }
  icon ??= absolute('/favicon.ico');

  String host = pageUrl.host.toLowerCase();
  if (host.startsWith('www.')) host = host.substring(4);

  return DVLinkPreviewData(
    url: pageUrl.toString(),
    kind: DVLinkKind.page,
    label: 'Web page',
    title: first(<String?>[meta['og:title'], meta['twitter:title'], titleTag],
        _titleMax),
    description: first(<String?>[
      meta['og:description'],
      meta['twitter:description'],
      meta['description'],
    ], _descriptionMax),
    siteName: first(
        <String?>[meta['og:site_name'], meta['application-name'], host], 80),
    image: absolute(meta['og:image:secure_url'] ??
        meta['og:image'] ??
        meta['og:image:url'] ??
        meta['twitter:image'] ??
        meta['twitter:image:src']),
    icon: icon,
  );
}

/// The attributes of one tag, names lower-cased, values as written.
Map<String, String> _attributes(String source) {
  final Map<String, String> attributes = <String, String>{};
  for (final RegExpMatch match in RegExp(
    r'''([a-zA-Z_:][-a-zA-Z0-9_:.]*)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+)))?''',
  ).allMatches(source)) {
    final String name = match.group(1)!.toLowerCase();
    attributes.putIfAbsent(
        name, () => match.group(2) ?? match.group(3) ?? match.group(4) ?? '');
  }
  return attributes;
}

/// Plain text: tags dropped, control and direction-override characters
/// removed, whitespace collapsed, cut to [max] characters with an ellipsis.
String _clean(String text, int max) {
  String out = text
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll(
          RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F-\u009F'
              r'​-‏‪-‮⁦-⁩﻿]'),
          '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final List<int> runes = out.runes.toList();
  if (runes.length > max) {
    out = '${String.fromCharCodes(runes.take(max)).trimRight()}…';
  }
  return out;
}

const Map<String, String> _namedEntities = <String, String>{
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': ' ',
  'ndash': '–',
  'mdash': '—',
  'hellip': '…',
  'lsquo': '‘',
  'rsquo': '’',
  'ldquo': '“',
  'rdquo': '”',
  'laquo': '«',
  'raquo': '»',
  'middot': '·',
  'bull': '•',
  'copy': '©',
  'reg': '®',
  'trade': '™',
  'times': '×',
  'eacute': 'é',
  'egrave': 'è',
  'aacute': 'á',
  'agrave': 'à',
  'iacute': 'í',
  'oacute': 'ó',
  'uacute': 'ú',
  'ntilde': 'ñ',
  'ccedil': 'ç',
  'uuml': 'ü',
  'ouml': 'ö',
  'auml': 'ä',
  'szlig': 'ß',
  'euro': '€',
  'pound': '£',
  'naira': '₦',
};

String _decodeEntities(String text) => text.replaceAllMapped(
      RegExp(r'&(#[xX][0-9a-fA-F]{1,6}|#[0-9]{1,7}|[a-zA-Z]{2,8});'),
      (Match match) {
        final String body = match.group(1)!;
        if (body.startsWith('#')) {
          final int? code = body[1] == 'x' || body[1] == 'X'
              ? int.tryParse(body.substring(2), radix: 16)
              : int.tryParse(body.substring(1));
          if (code == null ||
              code == 0 ||
              code > 0x10FFFF ||
              (code >= 0xD800 && code <= 0xDFFF)) {
            return '';
          }
          return String.fromCharCode(code);
        }
        return _namedEntities[body.toLowerCase()] ?? match.group(0)!;
      },
    );
