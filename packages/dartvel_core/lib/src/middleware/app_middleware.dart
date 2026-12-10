/// Middleware an application writes itself.
///
/// The built-in keys (`DVMiddlewares.auth`, `.rateLimit` and the rest) cover
/// what every server needs. What an application needs beyond them -- "only an
/// admin", "stamp this response with the build" -- used to have nowhere to go:
/// the key set was closed, and the one class that looked like a way in,
/// `MiddlewareManager`, was called by nothing, so a middleware added to it
/// never ran.
///
/// An application defines a middleware once, as a private function in
/// `lib/backend/middleware/`:
///
/// ```dart
/// @DVMiddleware.define('role')
/// Future<void> _role(DVMiddlewareCall call) async {
///   final String wanted = call.argument(0);
///   if (call.data['role'] != wanted) {
///     call.refuse(403, 'That needs the $wanted role.');
///   }
///   call.afterResponse((DVMiddlewareResponse response) {
///     response.headers['x-checked-role'] = wanted;
///   });
/// }
/// ```
///
/// and names it, with arguments, on any backend function:
///
/// ```dart
/// @DVBackendFunction(
///   middleware: [DVMiddlewares.auth, DVMiddlewares.use('role', args: ['admin'])],
/// )
/// ```
///
/// The generated backend registers the function and refuses to start when a
/// route names a middleware nobody defined, as it does for a policy.
library;

import 'dart:async';

/// What a middleware sees of one request, and how it answers.
///
/// One instance per middleware per request. [data] is shared by every
/// middleware on the route, so an earlier one can leave a value for a later
/// one.
class DVMiddlewareCall {
  /// Built by the runtime for each middleware it runs.
  DVMiddlewareCall({
    required this.request,
    required this.arguments,
    required this.data,
    required void Function(int status, String message) onRefuse,
    required void Function(FutureOr<void> Function(DVMiddlewareResponse))
        onAfter,
  })  : _onRefuse = onRefuse,
        _onAfter = onAfter;

  /// The request, as the server hands it over (a `dartvel_shelf` request on
  /// the generated backend).
  final Object? request;

  /// The arguments the route declared, in order: `role:admin,editor` is
  /// `['admin', 'editor']`.
  final List<String> arguments;

  /// What the chain resolved so far (the locale, the tenant, the enabled
  /// flags) and what earlier middleware left for this one. Writable.
  final Map<String, Object?> data;

  final void Function(int status, String message) _onRefuse;
  final void Function(FutureOr<void> Function(DVMiddlewareResponse)) _onAfter;

  /// The argument at [index].
  ///
  /// Throws a [StateError] naming the missing position, so a route that
  /// declared `role` without saying which fails loudly at its first request
  /// instead of comparing against nothing.
  String argument(int index) {
    if (index < 0 || index >= arguments.length) {
      throw StateError(
        'This middleware was declared with ${arguments.length} argument(s) '
        'and asked for number ${index + 1}.',
      );
    }
    return arguments[index];
  }

  /// Stops the request with [status] and [message].
  ///
  /// The function is not called and no later middleware runs. [status] is a
  /// refusal status, 400 to 499, or 503 for "down"; [message] is shown to the
  /// caller, so write it for them and put nothing from the request in it.
  void refuse(int status, String message) => _onRefuse(status, message);

  /// Runs [hook] on the response once the function has answered, before it is
  /// sent. Hooks run in the reverse order the middleware ran, so the first
  /// middleware sees the response last.
  void afterResponse(FutureOr<void> Function(DVMiddlewareResponse response) hook) =>
      _onAfter(hook);
}

/// A response a middleware may change on its way out.
///
/// Status, headers and the body, and nothing else: whatever is not here
/// (a stream the function is still writing, a server-sent event feed) is left
/// as it was.
class DVMiddlewareResponse {
  /// The response the function produced.
  DVMiddlewareResponse({
    required this.status,
    required Map<String, String> headers,
  }) : headers = Map<String, String>.of(headers);

  /// The status. Assign to change it.
  int status;

  /// The headers, names in lower case. Add, change or remove entries.
  final Map<String, String> headers;

  List<int>? _replacement;

  /// The new body when a hook replaced it, otherwise null.
  List<int>? get replacementBody => _replacement;

  /// Replaces the body with [bytes]. The generated route sets the
  /// content-length and keeps the content type unless a hook changed it.
  void replaceBody(List<int> bytes) => _replacement = List<int>.of(bytes);
}

/// A middleware an application defined.
typedef DVMiddlewareHandler = FutureOr<void> Function(DVMiddlewareCall call);

/// The middleware an application defined, by name.
///
/// Filled by the generated backend from the `@DVMiddleware.define` functions
/// before any route exists. Tests may call [define] directly.
abstract final class DVMiddlewareRegistry {
  static final Map<String, DVMiddlewareHandler> _handlers =
      <String, DVMiddlewareHandler>{};

  /// Registers [handler] under [name].
  ///
  /// [name] is lower camel case and may not be one of the built-in keys:
  /// defining `auth` would silently replace nothing and shadow nothing, which
  /// is worse than refusing it. Defining a name twice is an error for the
  /// same reason.
  static void define(String name, DVMiddlewareHandler handler) {
    if (!dvIsMiddlewareName(name)) {
      throw ArgumentError.value(
        name,
        'name',
        'a middleware name starts with a lower case letter and holds letters, '
            'digits and underscores.',
      );
    }
    if (_handlers.containsKey(name)) {
      throw StateError('A middleware named "$name" is already defined.');
    }
    _handlers[name] = handler;
  }

  /// Whether a middleware is defined under [name].
  static bool isDefined(String name) => _handlers.containsKey(name);

  /// The handler for [name], or null.
  static DVMiddlewareHandler? handlerFor(String name) => _handlers[name];

  /// Throws when any of [names] is not defined. The generated router calls it
  /// before serving, so a route naming a middleware nobody wrote fails at
  /// start instead of on its first request.
  static void verifyDefined(Iterable<String> names) {
    final List<String> missing = <String>[
      for (final String name in names)
        if (!_handlers.containsKey(name)) name,
    ]..sort();
    if (missing.isEmpty) return;
    throw StateError(
      'These middleware are named by a route and defined by nothing: '
      '${missing.join(', ')}. Define each with @DVMiddleware.define(...) in '
      'lib/backend/middleware/.',
    );
  }

  /// Forgets every definition. For tests.
  static void reset() => _handlers.clear();
}

/// Whether [name] can name a middleware.
bool dvIsMiddlewareName(String name) =>
    RegExp(r'^[a-z][A-Za-z0-9_]*$').hasMatch(name);

/// A declared middleware, as the generated route carries it.
///
/// The generated list holds strings, and `role:admin,editor` is one: the name,
/// a colon and the arguments joined by commas, each percent-encoded so a
/// comma, a colon or a quote inside an argument cannot be taken for syntax.
class DVMiddlewareToken {
  /// The token for [name] with [arguments].
  const DVMiddlewareToken(this.name, [this.arguments = const <String>[]]);

  /// Reads the string form.
  factory DVMiddlewareToken.parse(String token) {
    final int colon = token.indexOf(':');
    if (colon < 0) return DVMiddlewareToken(token);
    final String rest = token.substring(colon + 1);
    return DVMiddlewareToken(
      token.substring(0, colon),
      rest.isEmpty
          ? const <String>[]
          : <String>[
              for (final String part in rest.split(','))
                Uri.decodeComponent(part),
            ],
    );
  }

  /// The middleware's name.
  final String name;

  /// Its arguments, decoded.
  final List<String> arguments;

  /// The string the generated route carries.
  String get encoded => arguments.isEmpty
      ? name
      : '$name:${arguments.map(_encodeArgument).join(',')}';

  static String _encodeArgument(String value) => Uri.encodeComponent(value)
      .replaceAll("'", '%27')
      .replaceAll('(', '%28')
      .replaceAll(')', '%29')
      .replaceAll('*', '%2A')
      .replaceAll('!', '%21');

  @override
  String toString() => encoded;
}
