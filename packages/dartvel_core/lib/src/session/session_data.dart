/// What a request's session holds: values, flash data and old input.
///
/// This is not who is signed in (`DVSessionAuthentication` is). It is the
/// place the post-then-redirect flow leaves a message for the next request: a
/// confirmation, the errors a refused form earned, and what the person typed
/// so the form can be drawn again with it. It follows a browser, signed in or
/// not, and keeps working across a sign-in.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../auth/sessions.dart' show DVSessionCookie;
import '../cache/dv_cache.dart';
import '../http/wintercg.dart';
import '../validation/validator.dart';

/// Where a session's values are kept between requests.
///
/// The default, [DVCacheSessionDataStore], is `DV.Cache`, so `dartvel.cache`
/// decides whether sessions live in memory, Redis or anywhere else the cache
/// can. Set [current] to use something else.
abstract interface class DVSessionDataStore {
  /// The store requests use.
  static DVSessionDataStore current = DVCacheSessionDataStore();

  /// What [id] holds, or null when nothing is stored (or it expired).
  Future<Map<String, Object?>?> read(String id);

  /// Stores [data] under [id] for [ttl] from now.
  Future<void> write(String id, Map<String, Object?> data, Duration ttl);

  /// Forgets [id].
  Future<void> delete(String id);
}

/// A store in this process's memory, for tests and a single-process server.
final class DVMemorySessionDataStore implements DVSessionDataStore {
  /// A memory store; [now] is for a test's clock.
  DVMemorySessionDataStore({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final Map<String, (String, DateTime)> _entries = <String, (String, DateTime)>{};

  @override
  Future<Map<String, Object?>?> read(String id) async {
    final (String, DateTime)? entry = _entries[id];
    if (entry == null) return null;
    if (!entry.$2.isAfter(_now())) {
      _entries.remove(id);
      return null;
    }
    return Map<String, Object?>.from(jsonDecode(entry.$1) as Map);
  }

  @override
  Future<void> write(String id, Map<String, Object?> data, Duration ttl) async {
    _entries[id] = (jsonEncode(data), _now().add(ttl));
  }

  @override
  Future<void> delete(String id) async => _entries.remove(id);
}

/// A store in `DV.Cache`: the default.
final class DVCacheSessionDataStore implements DVSessionDataStore {
  /// The cache store.
  DVCacheSessionDataStore();

  static String _key(String id) => 'dv.session.data.$id';

  @override
  Future<Map<String, Object?>?> read(String id) async {
    final String? raw = await const DVCache().get<String>(_key(id));
    return raw == null ? null : Map<String, Object?>.from(jsonDecode(raw) as Map);
  }

  @override
  Future<void> write(String id, Map<String, Object?> data, Duration ttl) =>
      const DVCache().set(_key(id), jsonEncode(data), ttl: ttl);

  @override
  Future<void> delete(String id) => const DVCache().delete(_key(id));
}

/// One request's view of its session.
///
/// Loaded the first time anything asks, written (and a cookie issued) only if
/// something changed, so a request that never touches the session costs
/// nothing and sets no cookie.
final class DVSessionData {
  DVSessionData._(this._presented, this._secure);

  /// How long a session survives without a request. Each write renews it.
  static Duration lifetime = const Duration(hours: 2);

  /// Input that is never flashed as old input, so a refused sign-up does not
  /// write the password into the store. Names are compared as written.
  static Set<String> dontFlash = <String>{
    'password',
    'password_confirmation',
    'passwordConfirmation',
    'current_password',
    'currentPassword',
  };

  static const Symbol _zoneKey = #dartvelRequestSession;
  static final RegExp _idShape = RegExp(r'^[A-Za-z0-9_-]{43}$');
  static final Random _random = Random.secure();

  final String? _presented;
  final bool _secure;

  String? _id;
  bool _loaded = false;
  bool _dirty = false;
  bool _flushed = false;
  bool _issue = false;
  String? _retired;
  Map<String, Object?> _values = <String, Object?>{};
  List<String> _flashNew = <String>[];
  List<String> _flashOld = <String>[];
  final Map<String, Object?> _now = <String, Object?>{};

  String get _cookieName => _secure ? '__Host-dv_data' : 'dv_data';

  static DVSessionData _current() {
    final Object? found = Zone.current[_zoneKey];
    if (found is DVSessionData) return found;
    throw StateError(
      'DV.Session is a request\'s session, and there is no request here. Call '
      'it from a backend function, or from code a backend function awaits.',
    );
  }

  static String _newId() {
    final Uint8List bytes = Uint8List.fromList(
      List<int>.generate(32, (int _) => _random.nextInt(256)),
    );
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    final String? presented = _presented;
    if (presented == null || !_idShape.hasMatch(presented)) return;
    try {
      final Map<String, Object?>? stored = await DVSessionDataStore.current.read(presented);
      // An id nobody stored is not adopted: a visitor handed a chosen id would
      // otherwise fill a session the person who chose it can read.
      if (stored == null) return;
      _id = presented;
      _values = Map<String, Object?>.from((stored['data'] as Map?) ?? const <String, Object?>{});
      final Map<String, Object?> flash =
          Map<String, Object?>.from((stored['flash'] as Map?) ?? const <String, Object?>{});
      _flashNew = <String>[...((flash['new'] as List?) ?? const <Object?>[]).cast<String>()];
      _flashOld = <String>[...((flash['old'] as List?) ?? const <Object?>[]).cast<String>()];
    } on Object {
      // A store that is down must not take the page with it: the session reads
      // as empty and the request goes on.
      _id = null;
    }
  }

  void _changed() {
    _dirty = true;
  }

  static void _encodable(Object? value) {
    try {
      jsonEncode(value);
    } on Object {
      throw ArgumentError.value(
        value,
        'value',
        'a session holds what JSON can: text, numbers, booleans, lists and '
        'maps of those',
      );
    }
  }

  /// Writes what changed and answers the `Set-Cookie` to send, or null.
  Future<String?> _commit() async {
    if (!_loaded && !_dirty) return null;
    // Flash ages on every request that saw the session: what the last request
    // flashed was readable in this one and goes now; what this one flashed is
    // readable in the next.
    final bool pending = _flashOld.isNotEmpty || _flashNew.isNotEmpty;
    for (final String key in _flashOld) {
      _values.remove(key);
    }
    _flashOld = _flashNew;
    _flashNew = <String>[];
    if (!_dirty && !pending) return null;
    try {
      final String? id = _id;
      if (_flushed) {
        if (id != null) await DVSessionDataStore.current.delete(id);
        return null;
      }
      final String? retired = _retired;
      if (retired != null) await DVSessionDataStore.current.delete(retired);
      if (_values.isEmpty && _flashOld.isEmpty) {
        if (id != null) await DVSessionDataStore.current.delete(id);
        return null;
      }
      final String stored = id ?? (_id = _newId());
      await DVSessionDataStore.current.write(stored, <String, Object?>{
        'data': _values,
        'flash': <String, Object?>{'new': _flashNew, 'old': _flashOld},
      }, lifetime);
      if (id == null || _issue) return _setCookie(stored);
    } on Object {
      return null;
    }
    return null;
  }

  String _setCookie(String id) => _secure
      ? '$_cookieName=$id; Path=/; HttpOnly; Secure; SameSite=Lax'
      : '$_cookieName=$id; Path=/; HttpOnly; SameSite=Lax';
}

/// `DV.Session`, as a server's code sees it: the values, flash data and old
/// input of the request being answered.
///
/// ```dart
/// await DV.Session.put('cart', {'items': 2});
/// final Map<String, Object?>? cart = await DV.Session.get('cart');
///
/// // After a refused form post, before redirecting back:
/// await DV.Session.flashInput(input);
/// // On the page it goes back to:
/// final String? typed = await DV.Session.old('email');
/// final DVErrorBag errors = await DV.Session.errors();
/// ```
///
/// Values are JSON. Everything is async because the store may be remote, and
/// everything throws a [StateError] outside a request rather than doing
/// nothing.
final class DVRequestSession {
  /// The one instance.
  const DVRequestSession();

  /// The value under [key], or [fallback].
  Future<T?> get<T>(String key, [T? fallback]) async {
    final DVSessionData session = DVSessionData._current();
    final Object? now = session._now[key];
    if (now is T) return now;
    await session._load();
    final Object? value = session._values[key];
    return value is T ? value : fallback;
  }

  /// Whether [key] holds a value.
  Future<bool> has(String key) async {
    final DVSessionData session = DVSessionData._current();
    await session._load();
    return session._values[key] != null || session._now[key] != null;
  }

  /// Every value, flash data included.
  Future<Map<String, Object?>> all() async {
    final DVSessionData session = DVSessionData._current();
    await session._load();
    return Map<String, Object?>.unmodifiable(session._values);
  }

  /// Keeps [value] under [key] for later requests.
  Future<void> put(String key, Object? value) async {
    DVSessionData._encodable(value);
    final DVSessionData session = DVSessionData._current();
    await session._load();
    session._values[key] = value;
    session._flashNew.remove(key);
    session._flashOld.remove(key);
    session._changed();
  }

  /// Reads [key] and removes it.
  Future<T?> pull<T>(String key, [T? fallback]) async {
    final T? value = await get<T>(key, fallback);
    await forget(key);
    return value;
  }

  /// Removes [key].
  Future<void> forget(String key) async {
    final DVSessionData session = DVSessionData._current();
    await session._load();
    if (session._values.remove(key) != null) session._changed();
    session._flashNew.remove(key);
    session._flashOld.remove(key);
  }

  /// Removes everything, and the stored session with it.
  Future<void> flush() async {
    final DVSessionData session = DVSessionData._current();
    await session._load();
    session._values = <String, Object?>{};
    session._flashNew = <String>[];
    session._flashOld = <String>[];
    session._flushed = true;
    session._changed();
  }

  /// Moves the session to a new id, keeping what it holds, and retires the old
  /// one. Call it when the person's standing changes (after a sign-in), so an
  /// id somebody else learned earlier opens nothing.
  Future<void> regenerate() async {
    final DVSessionData session = DVSessionData._current();
    await session._load();
    session._retired = session._id;
    session._id = DVSessionData._newId();
    session._issue = true;
    session._changed();
  }

  /// Keeps [value] for the next request only: "Profile saved." after the
  /// redirect.
  Future<void> flash(String key, Object? value) async {
    await put(key, value);
    final DVSessionData session = DVSessionData._current();
    session._flashNew.add(key);
  }

  /// Makes [value] readable for the rest of this request and no later one.
  Future<void> flashNow(String key, Object? value) async {
    DVSessionData._encodable(value);
    DVSessionData._current()._now[key] = value;
  }

  /// Carries every flash value of the last request one request further.
  Future<void> reflash() async {
    final DVSessionData session = DVSessionData._current();
    await session._load();
    session._flashNew = <String>[...session._flashNew, ...session._flashOld];
    session._flashOld = <String>[];
    session._changed();
  }

  /// Carries just [keys] of the last request's flash one request further.
  Future<void> keep(List<String> keys) async {
    final DVSessionData session = DVSessionData._current();
    await session._load();
    for (final String key in keys) {
      if (session._flashOld.remove(key)) session._flashNew.add(key);
    }
    session._changed();
  }

  static const String _inputKey = 'dv.old';
  static const String _errorsKey = 'dv.errors';

  /// Flashes what a person typed, for the page a refused form goes back to.
  /// [DVSessionData.dontFlash] and [except] are left out, so a password is never
  /// written to the store.
  Future<void> flashInput(
    Map<String, Object?> input, {
    List<String> except = const <String>[],
  }) =>
      flash(_inputKey, <String, Object?>{
        for (final MapEntry<String, Object?> entry in input.entries)
          if (!DVSessionData.dontFlash.contains(entry.key) &&
              !except.contains(entry.key) &&
              _plain(entry.value))
            entry.key: entry.value,
      });

  static bool _plain(Object? value) =>
      value == null || value is String || value is num || value is bool || value is List || value is Map;

  /// What the person typed into [field] last time, or [fallback]: the value a
  /// form is drawn with after it was refused.
  Future<T?> old<T>(String field, [T? fallback]) async {
    final Map<String, Object?>? input = await get<Map<String, Object?>>(_inputKey);
    final Object? value = input?[field];
    return value is T ? value : fallback;
  }

  /// Whether the last refused form had a value for [field].
  Future<bool> hasOld(String field) async {
    final Map<String, Object?>? input = await get<Map<String, Object?>>(_inputKey);
    return input != null && input.containsKey(field);
  }

  /// The errors a refused form earned, as the bag a 422 carries; empty when
  /// nothing was refused.
  Future<DVErrorBag> errors() async =>
      DVErrorBag.fromJson(await get<Map<String, Object?>>(_errorsKey));

  /// Flashes [errors] for the page a refused form goes back to.
  Future<void> flashErrors(DVErrorBag errors) => flash(_errorsKey, errors.toJson());
}

/// Flashes a refused form post: the errors, and what was typed, so the page
/// it goes back to can say what is wrong and draw the form with its values.
/// The generated route calls it for a form-encoded post that fails
/// validation; a function that handles a form by hand calls it itself.
Future<void> dvFlashRefusedForm(
  DVValidationFailed refusal,
  Map<String, Object?> input,
) async {
  const DVRequestSession session = DVRequestSession();
  await session.flashErrors(refusal.errors);
  await session.flashInput(input);
}

/// Whether code is running inside a request's session scope
/// ([dvWithRequestSession]), so `DV.Session` may be asked.
bool dvHasRequestSession() => Zone.current[DVSessionData._zoneKey] is DVSessionData;

/// Runs [body] as the request's session scope and, when the session changed,
/// sets the cookie on the [Response] it returns, or hands it to [onCookie] when
/// the response is the server's own type.
///
/// The generated backend wraps every route in this, beside the tenant scope.
/// A route that never touches `DV.Session` pays for a zone and nothing else.
Future<T> dvWithRequestSession<T>(
  Object? request,
  Future<T> Function() body, {
  void Function(T result, String setCookie)? onCookie,
}) async {
  // A [Request], or the server's own request type, which core cannot name: both
  // have a url and headers that answer get.
  final dynamic incoming = request;
  final Uri url = incoming.url as Uri;
  final dynamic headers = incoming.headers;
  final bool secure = !DVSessionCookie.plainLocal(
    url,
    forwardedProto: headers.get('x-forwarded-proto') as String?,
    host: headers.get('host') as String?,
  );
  final String name = secure ? '__Host-dv_data' : 'dv_data';
  final DVSessionData session = DVSessionData._(_cookie(headers.get('cookie') as String?, name), secure);
  final T result = await runZoned(body, zoneValues: <Object?, Object?>{DVSessionData._zoneKey: session});
  final String? setCookie = await session._commit();
  if (setCookie != null) {
    if (onCookie != null) {
      onCookie(result, setCookie);
    } else if (result is Response) {
      result.headers.append('set-cookie', setCookie);
    }
  }
  return result;
}

String? _cookie(String? header, String name) {
  if (header == null) return null;
  for (final String part in header.split(';')) {
    final String trimmed = part.trim();
    if (trimmed.startsWith('$name=')) return trimmed.substring(name.length + 1);
  }
  return null;
}
