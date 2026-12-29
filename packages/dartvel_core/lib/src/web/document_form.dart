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
