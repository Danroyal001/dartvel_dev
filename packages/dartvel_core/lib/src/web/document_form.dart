/// A server-rendered form that posts to a backend function, so it works with
/// scripting off.
///
/// A page's data names the form ([DVDocumentForm], written into the document
/// as `DVDocumentBlock.form`): the backend function it posts to, its fields,
/// the words on its button and the page an accepted send goes on to. The
/// server writes it as a real `<form method="post">` with what this request
/// adds ([DVDocumentFormState]): a fresh form stamp (`form_protection.dart`),
/// what the person typed and each refusal next to its field after a refused
/// post, and the words the refusal earned. Those parts are read when the page
/// is rendered, never kept with the data, so a cached page never hands two
/// people one stamp.
///
/// The generated route for the function answers that post ([DVFormPosts])
/// with a 303: on to the form's next page when it was accepted, back to the
/// form when it was refused, with what was typed and what was wrong left in
/// the request's session (`DV.Session` flash data) for the page to draw.
/// Both pages go through the one render path. When the application's script
/// has taken over, the same function is called as JSON and none of this
/// runs.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import '../edge/form_protection.dart' show DVFormProtection;
import '../http/wintercg.dart';
import '../session/session_data.dart';
import '../validation/error_bag.dart';
import 'document_fields.dart' show dvDocumentTrap;

const HtmlEscape _text = HtmlEscape(HtmlEscapeMode.element);
const HtmlEscape _attribute = HtmlEscape(HtmlEscapeMode.attribute);

/// One field of a [DVDocumentForm]: [name] is the backend function's
/// parameter it fills, [label] what a person reads (and how the app finds
/// the input when it takes over). [type] is an `<input>` type (`text`,
/// `email`, `tel`, `url`, ...) or `textarea`.
class DVDocumentField {
  const DVDocumentField(this.name, this.label, {this.type = 'text', this.required = false, this.autocomplete});

  final String name;
  final String label;
  final String type;

  /// Announced to a screen reader (`aria-required`). Not the browser's own
  /// `required`: its bubble would stop the post before the server could say
  /// what is wrong in the application's words.
  final bool required;

  /// The token a browser's autofill matches on.
  final String? autocomplete;

  Map<String, Object?> toJson() => <String, Object?>{
        'name': name,
        'label': label,
        'type': type,
        if (required) 'required': true,
        if (autocomplete != null) 'autocomplete': autocomplete,
      };

  factory DVDocumentField.fromJson(Map<String, Object?> json) => DVDocumentField(
        '${json['name'] ?? ''}',
        '${json['label'] ?? ''}',
        type: '${json['type'] ?? 'text'}',
        required: json['required'] == true,
        autocomplete: json['autocomplete'] as String?,
      );
}

/// A form in a page's server-rendered document, posting to the backend
/// function at [action] (its path under the API base, as the function's file
/// names it: `functions/contact/send.post.dart` is `/contact/send`).
class DVDocumentForm {
  const DVDocumentForm({required this.action, required this.fields, required this.submit, this.next});

  final String action;
  final List<DVDocumentField> fields;

  /// The button's words.
  final String submit;

  /// The page an accepted send goes on to, a path on this site; back to the
  /// form when null.
  final String? next;

  Map<String, Object?> toJson() => <String, Object?>{
        'action': action,
        'submit': submit,
        if (next != null) 'next': next,
        'fields': <Map<String, Object?>>[for (final DVDocumentField field in fields) field.toJson()],
      };

  factory DVDocumentForm.fromJson(Map<String, Object?> json) => DVDocumentForm(
        action: '${json['action'] ?? ''}',
        submit: '${json['submit'] ?? ''}',
        next: json['next'] as String?,
        fields: <DVDocumentField>[
          for (final Object? field in (json['fields'] as List?) ?? const <Object?>[])
            if (field is Map) DVDocumentField.fromJson(field.cast<String, Object?>()),
        ],
      );

  /// The form as HTML, with [state]'s parts for this request.
  String toHtml([DVDocumentFormState? state]) {
    final DVDocumentFormState now = state ?? DVDocumentFormState();
    final StringBuffer out = StringBuffer(
        '<form method="post" action="${_attribute.convert('${DVFormPosts.apiBasePath}$action')}" class="dv-form">');
    if (now.message.isNotEmpty) {
      out.write('<p role="alert" class="dv-form-message">${_text.convert(now.message)}</p>');
    }
    for (final DVDocumentField field in fields) {
      final String id = 'dv-form-${_idPart(field.name)}';
      final String name = _attribute.convert(field.name);
      final String label = _attribute.convert(field.label);
      final Object? typed = now.values[field.name];
      final String value = typed == null ? '' : '$typed';
      final String? error = now.errors.first(field.name);
      final StringBuffer extra = StringBuffer(' data-dv-field="$label"');
      if (field.required) extra.write(' aria-required="true"');
      if (field.autocomplete != null) extra.write(' autocomplete="${_attribute.convert(field.autocomplete!)}"');
      if (error != null) extra.write(' aria-invalid="true" aria-describedby="$id-error"');
      out.write('<p><label for="$id">${_text.convert(field.label)}</label> ');
      if (field.type == 'textarea') {
        out.write('<textarea id="$id" name="$name"$extra>${_text.convert(value)}</textarea>');
      } else {
        final String type = RegExp(r'^[a-z-]+$').hasMatch(field.type) ? field.type : 'text';
        out.write('<input id="$id" type="$type" name="$name"$extra');
        if (value.isNotEmpty) out.write(' value="${_attribute.convert(value)}"');
        out.write('>');
      }
      if (error != null) {
        out.write(' <span id="$id-error" class="dv-form-error">${_text.convert(error)}</span>');
      }
      out.write('</p>');
    }
    out.write(dvDocumentTrap(id: 'dv-form-trap'));
    out.write('<input type="hidden" name="${DVFormPosts.backField}" value="${_attribute.convert(now.back ?? '')}">');
    if (next != null) {
      out.write('<input type="hidden" name="${DVFormPosts.nextField}" value="${_attribute.convert(next!)}">');
    }
    if (now.stamp != null) {
      out.write('<input type="hidden" name="${DVFormPosts.stampField}" value="${_attribute.convert(now.stamp!)}">');
    }
    out.write('<p><button type="submit">${_text.convert(submit)}</button></p></form>');
    return out.toString();
  }

  static String _idPart(String name) => name.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-');

  /// The id of the form element [inCapture] adds.
  static const String captureFormId = 'dv-form';

  /// The class of the button [inCapture] makes a submit button.
  static const String submitClass = 'dv-form-submit';

  /// [captured], a page the build captured and laid out in the app's look
  /// (SSR-first), made this form for this request; null when the capture
  /// does not draw it.
  ///
  /// The capture already draws the form as the app does: each field an
  /// input carrying its label in `data-dv-field`, the honeypot, and the
  /// button as a named control, each with the id the layout places it by.
  /// Served as it is, the first frame is the app's and Flutter takes over in
  /// place; what it lacks is what makes it send. So each field is named after
  /// the function's parameter and joined to a form element (the `form`
  /// attribute, so nothing moves) that carries [state]'s stamp, where the
  /// form came from and where an accepted send goes; the button becomes a
  /// submit button with the same id and words; and after a refused post each
  /// field carries what was typed, and each problem and the summary are
  /// written beside it. Those are visible in the reading column (scripting
  /// off, print, large text) and read out by a screen reader while the page
  /// is laid out, where the app's own form shows them once it has taken over.
  ///
  /// Null, so the caller serves the form's own document, when a field or the
  /// button is not in [captured] exactly once, or a form was already added.
  String? inCapture(String captured, [DVDocumentFormState? state]) {
    final DVDocumentFormState now = state ?? DVDocumentFormState();
    if (captured.contains('id="$captureFormId"')) return null;
    String out = captured;
    int? first;
    for (final DVDocumentField field in fields) {
      final RegExp control = RegExp(
          '<(input|textarea)\\b([^>]*\\bdata-dv-field="${RegExp.escape(_attribute.convert(field.label))}"[^>]*)>');
      final List<RegExpMatch> found = control.allMatches(out).toList();
      if (found.length != 1) return null;
      final RegExpMatch match = found.single;
      final bool textarea = match.group(1) == 'textarea';
      String attributes = match.group(2)!;
      final String? id = RegExp(r'\bid="([^"]*)"').firstMatch(attributes)?.group(1);
      if (id == null) return null;
      final Object? typed = now.values[field.name];
      final String value = typed == null ? '' : '$typed';
      final String? error = now.errors.first(field.name);
      attributes = attributes.replaceFirst(RegExp(r'\sname="[^"]*"'), '');
      final StringBuffer extra = StringBuffer(' name="${_attribute.convert(field.name)}" form="$captureFormId"');
      if (field.required) extra.write(' aria-required="true"');
      if (error != null) extra.write(' aria-invalid="true" aria-describedby="$id-error"');
      if (!textarea && value.isNotEmpty) extra.write(' value="${_attribute.convert(value)}"');
      final String start = '<${match.group(1)}${attributes.trimRight()}$extra>';
      int end = match.end;
      String replaced = start;
      if (textarea) {
        final int close = out.indexOf('</textarea>', end);
        if (close < 0) return null;
        replaced = '$start${_text.convert(value)}</textarea>';
        end = close + '</textarea>'.length;
      }
      if (error != null) {
        replaced = '$replaced <span id="$id-error" class="dv-form-error dvu">${_text.convert(error)}</span>';
      }
      out = out.replaceRange(match.start, end, replaced);
      // The field's paragraph (`<p>` or `<p class=...>`), where the form
      // element goes when this is the first field.
      final int paragraph = math.max(out.lastIndexOf('<p>', match.start), out.lastIndexOf('<p ', match.start));
      final int at = paragraph < 0 ? match.start : paragraph;
      first = first == null || at < first ? at : first;
    }
    if (first == null) return null;

    // The button: the control the capture named with the form's words.
    final String name = RegExp.escape(_attribute.convert(submit));
    final List<RegExpMatch> buttons = RegExp(
      '<strong\\b([^>]*\\brole="button"[^>]*\\baria-label="$name"[^>]*)>([\\s\\S]*?)</strong>',
    ).allMatches(out).toList();
    if (buttons.length != 1) return null;
    final String kept = buttons.single
        .group(1)!
        .replaceAll(RegExp(r'\s(role="button"|tabindex="[^"]*")'), '')
        .trimRight();
    final int buttonAt = buttons.single.start;
    if (buttonAt < first) return null;
    out = out.replaceRange(buttons.single.start, buttons.single.end,
        '<button type="submit" form="$captureFormId" class="$submitClass"$kept>${buttons.single.group(2)}</button>');

    // The honeypot goes with the post: the capture's own, or one of the form's.
    final RegExp trap = RegExp('<input\\b([^>]*\\bname="${DVFormPosts.trapField}"[^>]*)>');
    final List<RegExpMatch> traps = trap.allMatches(out).toList();
    if (traps.length > 1) return null;
    final bool capturedTrap = traps.length == 1;
    if (capturedTrap) {
      out = out.replaceRange(traps.single.start, traps.single.end, '<input${traps.single.group(1)!.trimRight()} form="$captureFormId">');
    }

    final StringBuffer form = StringBuffer(
        '<form id="$captureFormId" method="post" action="${_attribute.convert('${DVFormPosts.apiBasePath}$action')}" class="dv-form">');
    if (!capturedTrap) form.write(dvDocumentTrap(id: 'dv-form-trap'));
    form.write('<input type="hidden" name="${DVFormPosts.backField}" value="${_attribute.convert(now.back ?? '')}">');
    if (next != null) {
      form.write('<input type="hidden" name="${DVFormPosts.nextField}" value="${_attribute.convert(next!)}">');
    }
    if (now.stamp != null) {
      form.write('<input type="hidden" name="${DVFormPosts.stampField}" value="${_attribute.convert(now.stamp!)}">');
    }
    form.write('</form>');
    // While laid out, the app's painted button is under it: the submit
    // button draws nothing of its own. Gated as the layout is, so in the
    // reading column it is a visible button.
    form.write('<style>@media screen and (scripting:enabled){html:not([data-dv-app]):not([data-dv-plain]) .dvl .$submitClass{'
        'appearance:none;background:none;border:0;margin:0;padding:0;font:inherit;color:inherit;'
        'text-align:inherit;cursor:pointer}}</style>');
    if (now.message.isNotEmpty) {
      form.write('<p role="alert" class="dv-form-message dvu">${_text.convert(now.message)}</p>');
    }
    return out.replaceRange(first, first, form.toString());
  }
}


/// What one request adds to a server-rendered form: the stamp it carries,
/// the page it goes back to, and after a refused post, what was typed, what
/// was wrong with it and the words the refusal earned.
class DVDocumentFormState {
  DVDocumentFormState({
    this.stamp,
    this.back,
    this.values = const <String, Object?>{},
    DVErrorBag? errors,
    this.message = '',
  }) : errors = errors ?? DVErrorBag.empty;

  final String? stamp;
  final String? back;
  final Map<String, Object?> values;
  final DVErrorBag errors;
  final String message;

  /// The state for the page at [path] on this request: a stamp from the
  /// installed form protection, and whatever a refused post left in the
  /// request's session.
  static Future<DVDocumentFormState> forRequest({required String path}) async {
    final DVFormProtection? protection = DVFormProtection.installed;
    final String? stamp = protection != null && protection.enabled ? protection.stamps.issue() : null;
    Map<String, Object?> values = const <String, Object?>{};
    DVErrorBag errors = DVErrorBag.empty;
    String message = '';
    if (dvHasRequestSession()) {
      const DVRequestSession session = DVRequestSession();
      final Map<String, Object?>? old = await session.get<Map<String, Object?>>(DVFormPosts._inputKey);
      if (old != null) {
        values = <String, Object?>{
          for (final MapEntry<String, Object?> entry in old.entries)
            if (!DVFormPosts.isOwnField(entry.key)) entry.key: entry.value,
        };
      }
      errors = await session.errors();
      final Map<String, Object?>? said = await session.get<Map<String, Object?>>(DVFormPosts.messageKey);
      message = '${said?['message'] ?? ''}';
    }
    return DVDocumentFormState(stamp: stamp, back: path, values: values, errors: errors, message: message);
  }
}

final Object _stateKey = Object();

/// Runs [body], a render, with [state] as every form's request parts.
R dvRenderWithDocumentForm<R>(DVDocumentFormState state, R Function() body) =>
    runZoned(body, zoneValues: <Object?, Object?>{_stateKey: state});

/// The form state of the render running now, or null.
DVDocumentFormState? dvDocumentFormState() {
  final Object? state = Zone.current[_stateKey];
  return state is DVDocumentFormState ? state : null;
}

/// Runs [render] for the page at [path] with its forms' request parts when
/// [hasForm] says the page has one; otherwise just runs it, touching neither
/// the session nor the stamps.
Future<R> dvWithDocumentForms<R>(bool hasForm, String path, R Function() render) async {
  if (!hasForm) return render();
  final DVDocumentFormState state = await DVDocumentFormState.forRequest(path: path);
  return dvRenderWithDocumentForm(state, render);
}

/// What a backend function's result says about a form's submission, for a
/// plain HTML post: whether it was taken, and if not, what to fix by field
/// and the words for the person. A result that is not one counts as
/// accepted.
abstract interface class DVFormAnswer {
  bool get accepted;
  Map<String, String> get fieldErrors;
  String get message;
}

/// How the generated route answers a server-rendered form's plain post.
abstract final class DVFormPosts {
  /// Where the backend functions are served; the generated server sets it
  /// from `dartvel.apiBasePath`.
  static String apiBasePath = '/api';

  /// The page the form was on.
  static const String backField = '_dv_back';

  /// The page an accepted send goes on to.
  static const String nextField = '_dv_next';

  /// The form stamp the server drew the form with.
  static const String stampField = '_dv_stamp';

  /// The honeypot (`dvDocumentTrap`).
  static const String trapField = 'dv-trap';

  static const String _inputKey = 'dv.old';

  /// Where the words of the last answer wait for the page.
  static const String messageKey = 'dv.form';

  /// Whether [name] is one of the form's own fields rather than the
  /// person's.
  static bool isOwnField(String name) => name.startsWith('_dv') || name == trapField;

  /// Whether [request] is a server-rendered form's post: form-encoded, and
  /// carrying the page it came from.
  static bool isFormPost(Request request, Object? body) {
    final String type = (request.headers.get('content-type') ?? '').toLowerCase();
    if (!type.contains('application/x-www-form-urlencoded') && !type.contains('multipart/form-data')) return false;
    return body is Map && body.containsKey(backField);
  }

  /// Whether the browser says the post came from this site's own page. A
  /// plain form sends no header a script could add, so this stands in for
  /// the CSRF header: the browser's own `Sec-Fetch-Site`, else the
  /// `Origin` it puts on every post, against the host asked. Neither is a
  /// refusal.
  static bool sameOrigin(Request request) {
    final String? site = request.headers.get('sec-fetch-site');
    if (site != null) return site.trim().toLowerCase() == 'same-origin';
    final String? origin = request.headers.get('origin');
    if (origin == null) return false;
    final Uri? from = Uri.tryParse(origin.trim());
    if (from == null || from.host.isEmpty) return false;
    final String host = (request.headers.get('host') ?? request.url.authority).toLowerCase();
    return from.authority.toLowerCase() == host;
  }

  /// The answer to a post whose function returned [result].
  static Future<Response> answer(Request request, Object? body, Object? result) async {
    final Map<String, String> fields = _fields(body);
    if (result is DVFormAnswer && !result.accepted) {
      return refused(request, body,
          message: result.message,
          errors: DVErrorBag(<String, List<String>>{
            for (final MapEntry<String, String> entry in result.fieldErrors.entries) entry.key: <String>[entry.value],
          }));
    }
    final String message = result is DVFormAnswer ? result.message : '';
    if (message.isNotEmpty && dvHasRequestSession()) {
      await const DVRequestSession().flash(messageKey, <String, Object?>{'message': message, 'accepted': true});
    }
    return _seeOther(_safe(fields[nextField]) ?? _safe(fields[backField]) ?? _referer(request) ?? '/');
  }

  /// The answer to a refused post: back to the form, with what was typed,
  /// [errors] by field and [message] waiting for it.
  static Future<Response> refused(Request request, Object? body, {String message = '', DVErrorBag? errors}) async {
    final Map<String, String> fields = _fields(body);
    if (dvHasRequestSession()) {
      const DVRequestSession session = DVRequestSession();
      await session.flashInput(<String, Object?>{
        for (final MapEntry<String, String> entry in fields.entries)
          if (!isOwnField(entry.key)) entry.key: entry.value,
      });
      if (errors != null && errors.isNotEmpty) await session.flashErrors(errors);
      if (message.isNotEmpty) await session.flash(messageKey, <String, Object?>{'message': message, 'accepted': false});
    }
    return _seeOther(_safe(fields[backField]) ?? _referer(request) ?? '/');
  }

  static Map<String, String> _fields(Object? body) => body is Map
      ? <String, String>{
          for (final MapEntry<Object?, Object?> entry in body.entries)
            if (entry.key != null && entry.value is! List<int>) '${entry.key}': '${entry.value ?? ''}',
        }
      : const <String, String>{};

  /// [path] when it is a path on this site, never another host or a scheme.
  static String? _safe(String? path) {
    if (path == null || path.isEmpty) return null;
    if (!path.startsWith('/') || path.startsWith('//') || path.contains('\\')) return null;
    if (path.contains(RegExp(r'[\x00-\x20\x7f]'))) return null;
    final Uri? uri = Uri.tryParse(path);
    if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
    return path;
  }

  static String? _referer(Request request) {
    final Uri? from = Uri.tryParse(request.headers.get('referer') ?? '');
    if (from == null || from.host.isEmpty) return null;
    final String host = (request.headers.get('host') ?? request.url.authority).toLowerCase();
    if (from.authority.toLowerCase() != host) return null;
    return _safe('${from.path.isEmpty ? '/' : from.path}${from.hasQuery ? '?${from.query}' : ''}');
  }

  static Response _seeOther(String location) => Response(
        303,
        headers: Headers(<String, Object?>{'location': location, 'cache-control': 'no-store'}),
        body: Stream<List<int>>.value(const <int>[]),
      );
}
