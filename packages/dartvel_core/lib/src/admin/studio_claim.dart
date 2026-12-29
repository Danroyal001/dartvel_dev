/// Claiming Studio on a fresh deployment with a one-time setup code.
///
/// A web-server build starts with nobody allowed into Studio, and the only
/// way in used to be `dartvel admin grant` run by hand on the server. Now, on
/// a start with no Studio owner, the server prints a setup code to its log
/// and keeps only a SHA-256 hash of it. The first person who types the code
/// on `<mount>/setup`, signed in to an account of the application or freshly
/// signed up, is granted Studio. The code is then deleted, and while anybody
/// holds a grant no code is issued or accepted again.
///
/// The code is what proves the claimer can read the server's log, which is
/// the same proof `dartvel admin grant` asks for (a shell on the server),
/// asked in a browser. It carries 140 bits from a secure random, so guessing
/// is not a strategy, and attempts are rate limited per client anyway.
library;

import 'dart:convert';
import 'dart:io' show stdout;
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../dartvel.dart' show DVAuthAuthorization, DVApiScopes;
import '../database/adapter.dart';
import '../database/records.dart';
import '../edge/rate_limiter.dart';
import '../tenancy/tenants.dart';
import 'studio_access.dart';

/// What a claim attempt came to.
enum DVStudioClaimOutcome {
  /// The code was right: the account now owns Studio and the code is gone.
  claimed,

  /// The code was not the one issued.
  wrongCode,

  /// Studio already has an owner, so nothing can be claimed.
  owned,

  /// No owner, and no code was issued (or the last one was used).
  noCode,

  /// Too many attempts from this client: try again later.
  limited,
}

/// Where Studio's setup stands, as the setup page shows it.
enum DVStudioSetupState {
  /// A code is waiting to be claimed.
  claim,

  /// Somebody holds a Studio grant.
  owned,

  /// Nobody owns Studio and no code is waiting.
  none,
}

/// Whether [a] and [b] hold the same bytes, looking at every byte whatever
/// differs, so the time taken says nothing about where they differ.
bool dvConstantTimeEquals(List<int> a, List<int> b) {
  int difference = a.length ^ b.length;
  final int length = max(a.length, b.length);
  for (int index = 0; index < length; index++) {
    final int left = index < a.length ? a[index] : 0;
    final int right = index < b.length ? b[index] : 0;
    difference |= left ^ right;
  }
  return difference == 0;
}

/// The one-time code that lets the first person claim Studio.
class DVStudioClaim {
  DVStudioClaim(
    this.adapter, {
    DVStudioGrants? grants,
    DVRateLimiter? limiter,
    Random? random,
    DateTime Function()? clock,
    this.attemptLimit = defaultAttemptLimit,
  })  : grants = grants ?? DVStudioGrants(adapter),
        _limiter = limiter ?? DVRateLimiter.shared,
        _random = random ?? Random.secure(),
        _clock = clock ?? DateTime.now;

  final DVDatabaseAdapter adapter;
  final DVStudioGrants grants;
  final DVRateLimit attemptLimit;
  final DVRateLimiter _limiter;
  final Random _random;
  final DateTime Function() _clock;

  /// The table the hash is kept in, one row at most.
  static const String table = 'dv_studio_claim';

  /// Five attempts per client per 15 minutes, right or wrong.
  static const DVRateLimit defaultAttemptLimit =
      DVRateLimit(5, Duration(minutes: 15));

  /// 32 characters nobody misreads when copying by hand: no 0/O, no 1/I.
  static const String alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  /// Characters in a code: 28 of 32 symbols, 140 bits.
  static const int codeLength = 28;

  /// The randomness in one code.
  static int get codeBits => codeLength * 5;

  static const String _row = 'setup';

  static const DVRecordShape _shape = DVRecordShape(
    collection: table,
    key: 'id',
    fields: <String, DVFieldType>{
      'id': DVFieldType.text,
      'code_hash': DVFieldType.text,
      'created_at': DVFieldType.integer,
    },
  );

  DVRecordAdapter get _records => DVRecordAdapter.over(adapter);

  Future<void>? _ready;
  Future<void> _ensure() => _ready ??= _records.ensure(_shape);

  /// Whether Studio has an owner: anybody holds a Studio grant, on any
  /// tenant, or the application registered its own `Studio.access` rule,
  /// which decides who its operators are instead of the grants.
  Future<bool> hasOwner() async =>
      _applicationDecides() || (await grants.list()).isNotEmpty;

  /// Whether `Studio.access` is answered by the application's own rule
  /// rather than the grants default (a declared one, which it overrides).
  static bool _applicationDecides() {
    const DVAuthAuthorization authorization = DVAuthAuthorization();
    final String key = DVApiScopes.policyKeyOf(dvStudioAccessAction);
    if (!authorization.registeredPolicies.contains(key)) return false;
    return !authorization.declaredPolicies.contains(key) ||
        authorization.overriddenPolicies.contains(key);
  }

  Future<Map<String, Object?>?> _pending() async {
    await _ensure();
    final List<Map<String, Object?>> rows =
        await _records.find(table, where: DVFilter.equals('id', _row));
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> _forget() async {
    await _ensure();
    await _records.delete(table, where: DVFilter.equals('id', _row));
  }

  /// Where the setup stands.
  Future<DVStudioSetupState> state() async {
    if (await hasOwner()) return DVStudioSetupState.owned;
    return await _pending() == null
        ? DVStudioSetupState.none
        : DVStudioSetupState.claim;
  }

  /// What the server calls as it starts.
  ///
  /// With an owner: throws away any code left over and says nothing. With no
  /// owner and no code: issues one and prints it, once. With a code already
  /// waiting (a restart): prints only how to get a fresh one, because the
  /// code itself is not kept. Answers the code as printed when one was
  /// issued.
  Future<String?> startUp({
    required String mount,
    void Function(String line)? announce,
  }) async {
    final void Function(String line) say = announce ?? stdout.writeln;
    if (await hasOwner()) {
      await _forget();
      return null;
    }
    if (await _pending() != null) {
      _remind(mount, say);
      return null;
    }
    final String code = _newCode();
    try {
      await _records.insert(table, <String, Object?>{
        'id': _row,
        'code_hash': _hash(code),
        'created_at': _clock().toUtc().millisecondsSinceEpoch,
      });
    } on Object {
      // Another process of the same application issued one first.
      _remind(mount, say);
      return null;
    }
    _announce(code, mount, say);
    return _grouped(code);
  }

  /// Issues a fresh code, replacing any waiting one, and prints it. For
  /// `dartvel admin setup-code`, when the log with the first one is lost.
  /// Throws [StateError] once Studio has an owner.
  Future<String> issue({
    required String mount,
    void Function(String line)? announce,
  }) async {
    if (await hasOwner()) {
      throw StateError('Studio already has an owner, so no setup code is '
          'issued. Grant more people with dartvel admin grant.');
    }
    await _forget();
    final String code = _newCode();
    await _records.insert(table, <String, Object?>{
      'id': _row,
      'code_hash': _hash(code),
      'created_at': _clock().toUtc().millisecondsSinceEpoch,
    });
    _announce(code, mount, announce ?? stdout.writeln);
    return _grouped(code);
  }

  /// Lets [userId] claim Studio with [code], typed by a client known as
  /// [source] (its address, for the rate limit).
  Future<DVStudioClaimOutcome> claim({
    required String code,
    required String userId,
    required String source,
    String tenant = DVTenants.defaultTenant,
  }) async {
    if (await hasOwner()) {
      await _forget();
      return DVStudioClaimOutcome.owned;
    }
    final DVRateAttempt<DVStudioClaimOutcome> attempt =
        await _limiter.attempt<DVStudioClaimOutcome>(
      'dv-studio-claim:$source',
      attemptLimit,
      () => _check(code, userId, tenant),
    );
    return attempt.allowed ? attempt.value! : DVStudioClaimOutcome.limited;
  }

  Future<DVStudioClaimOutcome> _check(
      String code, String userId, String tenant) async {
    final Map<String, Object?>? row = await _pending();
    if (row == null) return DVStudioClaimOutcome.noCode;
    final String stored = '${row['code_hash']}';
    final String given = _hash(_normalise(code));
    if (!dvConstantTimeEquals(utf8.encode(stored), utf8.encode(given))) {
      return DVStudioClaimOutcome.wrongCode;
    }
    // Spend the code: of two right claims at once, one deletes the row.
    final int spent = await _records.delete(
      table,
      where: DVFilter.all(<DVFilter>[
        DVFilter.equals('id', _row),
        DVFilter.equals('code_hash', stored),
      ]),
    );
    if (spent == 0) {
      return await hasOwner()
          ? DVStudioClaimOutcome.owned
          : DVStudioClaimOutcome.noCode;
    }
    await grants.grant(userId, tenant: tenant);
    return DVStudioClaimOutcome.claimed;
  }

  String _newCode() => String.fromCharCodes(<int>[
        for (int i = 0; i < codeLength; i++)
          alphabet.codeUnitAt(_random.nextInt(alphabet.length)),
      ]);

  /// What people type, as the code was issued: upper case, with the spaces
  /// and dashes taken out.
  static String _normalise(String typed) =>
      typed.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');

  static String _hash(String code) =>
      sha256.convert(utf8.encode(code)).toString();

  /// The code as printed: groups of four.
  static String _grouped(String code) => <String>[
        for (int i = 0; i < code.length; i += 4)
          code.substring(i, min(i + 4, code.length)),
      ].join('-');

  static void _announce(
      String code, String mount, void Function(String line) say) {
    say('');
    say('Studio has no owner yet. Open $mount/setup, enter this setup code,');
    say('and sign in or create the account that will own Studio:');
    say('');
    say('    ${_grouped(code)}');
    say('');
    say('The code works once and is printed only now; the server keeps just');
    say('a hash of it. If this log is lost, print a new one with:');
    say('    dartvel admin setup-code --database <data dir>/data.db');
    say('');
  }

  static void _remind(String mount, void Function(String line) say) {
    say('');
    say('Studio has no owner yet, and a setup code was printed when this');
    say('application first started. Claim Studio at $mount/setup, or print');
    say('a new code with: dartvel admin setup-code --database <data dir>/data.db');
    say('');
  }
}
