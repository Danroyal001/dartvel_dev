/// The minifier every Dartvel page goes through: the static build over its
/// files, and the web server over every page it renders on request, so the
/// two answer a route with the same bytes.
///
/// It is deliberately a whitespace-and-comments minifier and not a compressor.
/// It does not rename a variable, fold a constant or drop dead code, because
/// doing any of that safely needs a parser for the whole language and what it
/// is pointed at is small: a page, a service worker, a stylesheet.
///
/// Every scanner here is written around the cases where a wrong answer still
/// looks like the language: a descendant selector whose space was taken, a
/// `calc()` whose operators lost theirs, a `//` inside a string read as a
/// comment, two statements joined across the newline that was standing in for
/// a semicolon. A minifier that throws is a bug that gets fixed; one that
/// silently changes what a page means is a bug that ships.
library;

import 'document_slots.dart' show dvDocumentSlotCloseFor;

/// Elements whose surrounding whitespace is part of the sentence.
///
/// `<span>a</span> <span>b</span>` reads "a b"; dropping that space runs the
/// two words together, which is exactly the kind of change that renders
/// without complaint. Between anything else -- a div, a section, a list item
/// -- the whitespace is indentation and goes.
const Set<String> _inline = <String>{
  'a', 'abbr', 'b', 'bdi', 'bdo', 'big', 'br', 'button', 'cite', 'code',
  'data', 'del', 'dfn', 'em', 'font', 'i', 'img', 'input', 'ins', 'kbd',
  'label', 'map', 'mark', 'meter', 'output', 'picture', 'q', 'ruby', 's',
  'samp', 'select', 'small', 'span', 'strong', 'sub', 'sup', 'svg', 'textarea',
  'time', 'tt', 'u', 'var', 'wbr',
};

/// Elements whose contents are not markup and are copied as they were typed.
const Set<String> _verbatim = <String>{'pre', 'textarea'};

bool _isSpace(String c) => c == ' ' || c == '\n' || c == '\r' || c == '\t' || c == '\f';

/// [html] without its comments, its indentation or the whitespace between
/// its tags, with `<pre>` and `<textarea>` left exactly as they were written
/// and inline `<style>` and `<script>` blocks minified as what they are.
String dvMinifyHtml(String html) {
  final StringBuffer out = StringBuffer();
  // The tag last written, and the one coming, decide whether the whitespace
  // between them was a word break or an indent.
  String previousTag = '';
  int i = 0;

  while (i < html.length) {
    final String c = html[i];

    if (c == '<') {
      // A comment. Two kinds survive: `<!--[if IE]>`, which is markup a
      // browser acts on, and `<!-- dartvel:... -->`, which is where the
      // build and the server find the block they replace.
      //
      // Taking a Dartvel marker out is the quiet kind of wrong. The server
      // renders a route by replacing what is between the markers; with no
      // markers its regex matches nothing, so it adds a second block instead
      // of replacing the first, and every page ships the home page's words
      // underneath its own. The page renders and the crawler reads both.
      if (html.startsWith('<!--', i)) {
        final int end = html.indexOf('-->', i + 4);
        final int stop = end < 0 ? html.length : end + 3;
        final String comment = html.substring(i, stop);
        // A project's own HTML at the page's edges (document_slots.dart):
        // copied as written, so a vendor's script runs exactly as pasted and
        // the hash a policy lists for it is the hash of what is sent.
        final String? slotClose = dvDocumentSlotCloseFor(comment);
        if (slotClose != null) {
          final int closeAt = html.indexOf(slotClose, stop);
          final int through = closeAt < 0 ? html.length : closeAt + slotClose.length;
          out.write(html.substring(i, through));
          i = through;
          previousTag = '';
          continue;
        }
        if (comment.startsWith('<!--[') || _isMarker(comment)) {
          out.write(comment);
        }
        i = stop;
        continue;
      }
      final int close = _tagEnd(html, i);
      final String tag = html.substring(i, close);
      final String name = _tagName(tag);
      out.write(tag);
      i = close;

      if (_verbatim.contains(name) && !tag.startsWith('</')) {
        final int end = _closingTag(html, name, i);
        out.write(html.substring(i, end));
        i = end;
        previousTag = name;
        continue;
      }
      if ((name == 'script' || name == 'style') && !tag.startsWith('</')) {
        final int end = _closingTag(html, name, i);
        final String body = html.substring(i, end == html.length ? end : _bodyEnd(html, name, i));
        final String minified = name == 'style'
            ? dvMinifyCss(body)
            : _isJsonScript(tag)
                ? _minifyJson(body)
                : dvMinifyJs(body);
        out.write(minified);
        i = i + body.length;
        previousTag = name;
        continue;
      }
      previousTag = name;
      continue;
    }

    // A text node, up to the next tag.
    final int next = html.indexOf('<', i);
    final int stop = next < 0 ? html.length : next;
    final String text = html.substring(i, stop);
    i = stop;
    final String collapsed = _collapse(text);
    if (collapsed.trim().isEmpty) {
      // Whitespace on its own. Keep one space only where both sides are
      // elements that sit in a line of text.
      final String nextTag = next < 0 ? '' : _tagName(html.substring(next, _tagEnd(html, next)));
      final bool between = _inline.contains(previousTag) && _inline.contains(nextTag);
      if (between && collapsed.isNotEmpty) out.write(' ');
      continue;
    }
    out.write(collapsed);
  }
  return out.toString();
}

/// Whether [comment] is one of the markers a build or a server looks for.
///
/// `<!-- dartvel:text -->`, `:seo`, `:preload`, `:splash`, `:prerendered` and
/// whatever is added next: the shape is the contract, so a new marker needs
/// no change here.
bool _isMarker(String comment) {
  final String inner = comment
      .replaceFirst('<!--', '')
      .replaceFirst('-->', '')
      .trim();
  return inner.startsWith('dartvel:') || inner.startsWith('/dartvel:');
}

/// Whitespace runs in [text] as one space each, the leading and trailing runs
/// included: `Read ` before a link is a word break and `one\n  two` is one.
String _collapse(String text) {
  if (text.isEmpty) return '';
  final bool leading = _isSpace(text[0]);
  final bool trailing = _isSpace(text[text.length - 1]);
  final List<String> words =
      text.split(RegExp(r'\s+')).where((String w) => w.isNotEmpty).toList();
  if (words.isEmpty) return ' ';
  return '${leading ? ' ' : ''}${words.join(' ')}${trailing ? ' ' : ''}';
}

/// The index just past the `>` that closes the tag opening at [start], with
/// quoted attribute values skipped so a `>` inside one does not end it.
int _tagEnd(String html, int start) {
  String? quote;
  for (int i = start + 1; i < html.length; i++) {
    final String c = html[i];
    if (quote != null) {
      if (c == quote) quote = null;
      continue;
    }
    if (c == '"' || c == "'") {
      quote = c;
      continue;
    }
    if (c == '>') return i + 1;
  }
  return html.length;
}

/// The lower-case name of the element [tag] opens or closes.
String _tagName(String tag) {
  int i = 1;
  if (i < tag.length && tag[i] == '/') i++;
  final int start = i;
  while (i < tag.length && !_isSpace(tag[i]) && tag[i] != '>' && tag[i] != '/') {
    i++;
  }
  return tag.substring(start, i).toLowerCase();
}

/// Where the `</[name]>` after [from] begins, or the end of [html].
int _bodyEnd(String html, String name, int from) {
  final int at = html.toLowerCase().indexOf('</$name', from);
  return at < 0 ? html.length : at;
}

/// Where the content that started at [from] ends, the closing tag included.
int _closingTag(String html, String name, int from) {
  final int at = _bodyEnd(html, name, from);
  if (at == html.length) return html.length;
  return _tagEnd(html, at);
}

/// Whether [tag] opens a script holding data rather than code: structured
/// data, a state blob, an import map. Minifying those as JavaScript would
/// strip nothing and risks reading a `//` inside a URL as a comment.
bool _isJsonScript(String tag) {
  final String lower = tag.toLowerCase();
  return lower.contains('application/ld+json') ||
      lower.contains('application/json') ||
      lower.contains('importmap') ||
      lower.contains('speculationrules');
}

/// [json] without the whitespace outside its strings.
String _minifyJson(String json) {
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < json.length; i++) {
    final String c = json[i];
    if (c == '"') {
      final int end = _stringEnd(json, i, '"');
      out.write(json.substring(i, end));
      i = end - 1;
      continue;
    }
    if (_isSpace(c)) continue;
    out.write(c);
  }
  return out.toString();
}

/// The index just past the quote that closes the string opening at [start],
/// with backslash escapes skipped.
int _stringEnd(String source, int start, String quote) {
  for (int i = start + 1; i < source.length; i++) {
    if (source[i] == r'\') {
      i++;
      continue;
    }
    if (source[i] == quote) return i + 1;
  }
  return source.length;
}

/// The at-rules whose braces hold rules rather than declarations.
final RegExp _groupingRule = RegExp(r'^@(-[a-z]+-)?(media|supports|layer|container|document|scope|starting-style)\b');

/// [css] without its comments or the whitespace that only made it readable.
///
/// The spaces that carry meaning stay: the one between `nav` and `a` that
/// makes a descendant selector, the ones around the operators in `calc()`,
/// and every character inside a string.
String dvMinifyCss(String css) {
  final StringBuffer out = StringBuffer();
  int depth = 0;
  int parens = 0;
  // For each open brace, whether it holds rules (`@media`, `@supports` and
  // the other grouping rules) rather than declarations. Inside one, a
  // selector is still a selector: the space in `@media (x){nav :hover{}}` is
  // a combinator, and taking it made the rule match nothing.
  final List<bool> holdsRules = <bool>[];
  // The start of the current rule's prelude (its selector or at-rule), as
  // written: enough of it to name a grouping rule. Only the start, so a
  // layout stylesheet of thousands of rules is not copied once per brace.
  final StringBuffer prelude = StringBuffer();
  bool space = false;
  // Nothing needs a space before it at the start of a file, and nothing needs
  // one after a brace, a semicolon or a comma.
  bool tightAfter = true;
  // A semicolon is held back until the next token: before a `}` it closes
  // nothing and is dropped. Taking it back out of the buffer meant copying
  // everything written so far, once per closing brace -- seconds for the
  // layout stylesheet a captured page carries.
  bool semicolon = false;
  void release() {
    if (semicolon) out.write(';');
    semicolon = false;
  }

  for (int i = 0; i < css.length; i++) {
    final String c = css[i];

    if (c == '/' && i + 1 < css.length && css[i + 1] == '*') {
      final int end = css.indexOf('*/', i + 2);
      i = end < 0 ? css.length : end + 1;
      // A comment separates two tokens exactly as whitespace does.
      space = true;
      continue;
    }
    if (_isSpace(c)) {
      space = true;
      continue;
    }

    // In a declaration or inside parentheses, `:` separates a property from
    // its value. In a selector it starts a pseudo-class, where the space in
    // `p :first-child` is a combinator and not decoration.
    final bool inRules = depth == 0 || holdsRules.last;
    final bool inValue = !inRules || parens > 0;
    final bool selector = inRules && parens == 0;
    final bool combinator = selector && (c == '>' || c == '+' || c == '~');
    final bool tightBefore =
        c == '{' || c == '}' || c == ';' || c == ',' || c == ')' || (c == ':' && inValue) || combinator;
    final bool nowTightAfter =
        c == '{' || c == '}' || c == ';' || c == ',' || c == '(' || (c == ':' && inValue) || combinator;

    // The last declaration's semicolon closes nothing.
    if (c == '}') {
      semicolon = false;
    } else {
      release();
    }

    if (space && !tightBefore && !tightAfter && out.isNotEmpty) {
      out.write(' ');
      if (prelude.length < 24) prelude.write(' ');
    }
    space = false;

    if (c == '"' || c == "'") {
      final int end = _stringEnd(css, i, c);
      out.write(css.substring(i, end));
      i = end - 1;
      tightAfter = false;
      continue;
    }

    if (c == ';') {
      semicolon = true;
    } else {
      out.write(c);
      if (prelude.length < 24) prelude.write(c);
    }
    tightAfter = nowTightAfter;

    if (c == '{') {
      depth++;
      holdsRules.add(_groupingRule.hasMatch(prelude.toString()));
    }
    if (c == '}' && depth > 0) {
      depth--;
      holdsRules.removeLast();
    }
    if (c == '{' || c == '}' || c == ';') prelude.clear();
    if (c == '(') parens++;
    if (c == ')' && parens > 0) parens--;
  }
  release();
  return out.toString().trim();
}

/// [js] without its comments and without the indentation, and with every
/// line it had.
///
/// Lines are never joined. JavaScript inserts semicolons at newlines, so
/// `const a = 1` followed by `const b = 2` is two statements on two lines and
/// one syntax error on one. Nothing inside a string, a template literal or a
/// regular expression is touched.
String dvMinifyJs(String js) {
  final StringBuffer out = StringBuffer();
  bool space = false;
  bool newline = false;
  // What was written last decides whether the next `/` opens a regular
  // expression or divides: `return /x/` is a pattern, `a / x` is division.
  String previous = '';

  void flush() {
    if (out.isEmpty) return;
    if (newline) {
      out.write('\n');
    } else if (space) {
      out.write(' ');
    }
    space = false;
    newline = false;
  }

  void write(String text) {
    flush();
    out.write(text);
    previous = text.trimRight();
    space = false;
    newline = false;
  }

  for (int i = 0; i < js.length; i++) {
    final String c = js[i];

    if (c == '/' && i + 1 < js.length && js[i + 1] == '/') {
      final int end = js.indexOf('\n', i);
      i = end < 0 ? js.length : end - 1;
      space = true;
      continue;
    }
    if (c == '/' && i + 1 < js.length && js[i + 1] == '*') {
      final int end = js.indexOf('*/', i + 2);
      final String comment = js.substring(i, end < 0 ? js.length : end + 2);
      if (comment.contains('\n')) newline = true;
      space = true;
      i = end < 0 ? js.length : end + 1;
      continue;
    }
    if (c == '\n') {
      newline = true;
      space = true;
      continue;
    }
    if (_isSpace(c)) {
      space = true;
      continue;
    }
    if (c == '"' || c == "'") {
      final int end = _stringEnd(js, i, c);
      write(js.substring(i, end));
      i = end - 1;
      continue;
    }
    if (c == '`') {
      final int end = _templateEnd(js, i);
      write(js.substring(i, end));
      i = end - 1;
      continue;
    }
    if (c == '/' && _regexCanStart(previous)) {
      final int end = _regexEnd(js, i);
      write(js.substring(i, end));
      i = end - 1;
      continue;
    }
    if (_isIdent(c)) {
      final int start = i;
      while (i < js.length && _isIdent(js[i])) {
        i++;
      }
      write(js.substring(start, i));
      i = i - 1;
      continue;
    }
    write(c);
  }
  return out.toString();
}

bool _isIdent(String c) {
  final int code = c.codeUnitAt(0);
  return (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122) ||
      (code >= 48 && code <= 57) ||
      code == 36 ||
      code == 95;
}

/// Whether a `/` written after [previous] opens a regular expression.
bool _regexCanStart(String previous) {
  if (previous.isEmpty) return true;
  final String last = previous[previous.length - 1];
  if ('(,=:[!&|?{};+-*%^~<>'.contains(last)) return true;
  // `return /x/` and `typeof /x/` are patterns; `a /x/` is two divisions.
  for (final String word in const <String>[
    'return', 'typeof', 'case', 'in', 'of', 'new', 'delete', 'void',
    'instanceof', 'do', 'else', 'yield', 'await', 'throw',
  ]) {
    if (previous == word || previous.endsWith(' $word')) return true;
  }
  return false;
}

/// The index just past the backtick closing the template starting at [start],
/// with `${...}` interpolations -- which may hold another template -- spanned.
int _templateEnd(String js, int start) {
  int braces = 0;
  for (int i = start + 1; i < js.length; i++) {
    final String c = js[i];
    if (c == r'\') {
      i++;
      continue;
    }
    if (braces == 0 && c == '`') return i + 1;
    if (c == r'$' && i + 1 < js.length && js[i + 1] == '{') {
      braces++;
      i++;
      continue;
    }
    if (braces > 0) {
      if (c == '{') braces++;
      if (c == '}') braces--;
      if (c == '`') i = _templateEnd(js, i) - 1;
    }
  }
  return js.length;
}

/// The index just past the `/` closing the regular expression at [start], its
/// flags included, with escapes and character classes spanned.
int _regexEnd(String js, int start) {
  bool inClass = false;
  for (int i = start + 1; i < js.length; i++) {
    final String c = js[i];
    if (c == r'\') {
      i++;
      continue;
    }
    if (c == '\n') return start + 1;
    if (c == '[') inClass = true;
    if (c == ']') inClass = false;
    if (c == '/' && !inClass) {
      int end = i + 1;
      while (end < js.length && RegExp('[a-z]').hasMatch(js[end])) {
        end++;
      }
      return end;
    }
  }
  return js.length;
}

