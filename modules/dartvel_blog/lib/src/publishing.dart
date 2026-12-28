/// The rules a post is published, tagged and addressed by. Pure, so the
/// server, the client and the tests share them.
library;

/// Whether a post shows to readers at [now]: published, and its scheduled
/// time (if any) reached. A draft is never live, whatever its date says.
bool blogPostIsLive({
  required bool published,
  required DateTime? publishAt,
  required DateTime now,
}) =>
    published && (publishAt == null || !publishAt.isAfter(now));

/// The tags in [text], a comma-separated list as Studio's field holds it:
/// trimmed, no empties, each tag once (case ignored, first spelling kept).
List<String> blogTags(String text) {
  final Set<String> seen = <String>{};
  final List<String> tags = <String>[];
  for (final String raw in text.split(',')) {
    final String tag = raw.trim();
    if (tag.isEmpty || !seen.add(tag.toLowerCase())) continue;
    tags.add(tag);
  }
  return tags;
}

const Map<String, String> _plainLetters = <String, String>{
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'æ': 'ae',
  'ç': 'c', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ì': 'i', 'í': 'i',
  'î': 'i', 'ï': 'i', 'ñ': 'n', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o',
  'ö': 'o', 'ø': 'o', 'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ý': 'y',
  'ÿ': 'y', 'ß': 'ss', 'œ': 'oe',
};

/// [text] as an address segment: lowercase letters and digits, words joined
/// by one hyphen. `post` when nothing is left.
String blogSlug(String text) {
  final StringBuffer out = StringBuffer();
  bool gap = false;
  for (final String char in text.toLowerCase().split('')) {
    final String letter = _plainLetters[char] ?? char;
    if (RegExp(r'^[a-z0-9]+$').hasMatch(letter)) {
      if (gap && out.isNotEmpty) out.write('-');
      out.write(letter);
      gap = false;
    } else {
      gap = true;
    }
  }
  return out.isEmpty ? 'post' : out.toString();
}

/// Minutes to read [body] at about 200 words a minute, at least one.
int blogReadingMinutes(String body) {
  final int words = body.split(RegExp(r'\s+')).where((String w) => w.isNotEmpty).length;
  final int minutes = (words / 200).ceil();
  return minutes < 1 ? 1 : minutes;
}
