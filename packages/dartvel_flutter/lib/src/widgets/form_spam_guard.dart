/// A form's spam protection on the device (`dartvel.forms`): the stamp the
/// server signs when the form is drawn, the honeypot of the server-rendered
/// document, and the captcha challenge when the project names one.
///
/// Every form has it without asking: `Model.Form()`, `DVForm`, and the
/// sign-up and sign-in pages. When the form is drawn it asks the server for a
/// ticket (`GET <api>/forms/stamp`); when it submits, every request the
/// framework's clients send to the application's own server while the
/// submission runs carries the stamp, what the honeypot held and the
/// challenge token, and the server decides.
///
/// The honeypot lives in the server-rendered document, the one place a
/// form-filling bot meets real inputs: a field moved off the screen, hidden
/// from screen readers and Tab, that a person never sees. The app draws no
/// copy of it -- a canvas has no inputs for a bot to fill -- and reads what
/// the document's held when it submits. Something there refuses the submit
/// here and on the server, in the same plain words as every refusal.
library;

import 'dart:async';

import 'package:dartvel_core/dartvel.dart' show DVFormRefused, DVFormTicket;
import 'package:dartvel_core/framework.dart'
    show DVFormProof, dvRunWithFormProof, dvTrapLabel;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Brightness, Theme, Tooltip;

import '../auth/session_client.dart' show DVSessionClient;
import 'form_challenge_stub.dart'
    if (dart.library.js_interop) 'form_challenge_web.dart' as challenge_view;
import 'password_reveal.dart' show dvServerField;

/// Turns the spam protection of the forms below it off, or back on.
///
/// For one form, such as a search box that is not worth a stamp:
/// `DVFormSpamProtection(enabled: false, child: Query.Form())`. A whole
/// project opts out with `dartvel.forms.spamProtection: false`.
class DVFormSpamProtection extends InheritedWidget {
  const DVFormSpamProtection({super.key, required this.enabled, required super.child});

  final bool enabled;

  /// Whether the forms at [context] are protected: yes unless a
  /// [DVFormSpamProtection] above says no.
  static bool enabledAt(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DVFormSpamProtection>()?.enabled ?? true;

  @override
  bool updateShouldNotify(DVFormSpamProtection oldWidget) => oldWidget.enabled != enabled;
}

/// The name of the challenge, its tooltip and its label for a screen reader.
const String dvFormChallengeName = 'Check that you are a person';

/// One form's protection: kept by the form's state for as long as it lives.
///
/// A form an application draws itself uses it too: call [start] once the
/// form has a context, run the submission through [submit], and show
/// [challenge] above the button.
class DVFormSpamGuard {
  DVFormSpamGuard({required this.action});

  /// What the form does, given to the challenge (`sign-up`, `sign-in`,
  /// `form`), so a token solved for one cannot be spent on another.
  final String action;

  /// The ticket the server gave for this drawing of the form, or null while
  /// it is coming or when there is none.
  final ValueNotifier<DVFormTicket?> ticket = ValueNotifier<DVFormTicket?>(null);

  bool _enabled = true;
  bool _started = false;
  Future<void>? _loading;
  String? _token;
  String? _trap;

  /// Asks for the first ticket. Called once the form has a context.
  void start(BuildContext context) {
    if (_started) return;
    _started = true;
    _enabled = DVFormSpamProtection.enabledAt(context);
    if (_enabled) _fetch();
  }

  void _fetch() {
    final DVSessionClient? client = DVSessionClient.installed;
    if (client == null) return;
    _token = null;
    _loading = client.formTicket().then((DVFormTicket? next) {
      ticket.value = next;
    });
  }

  /// Runs [body], the form's submission, carrying this form's proof.
  ///
  /// Throws [DVFormRefused] without running it when the document's
  /// honeypot holds anything. Afterwards the form gets a new ticket: a stamp
  /// is spent by the submission it passed, and a challenge token is single
  /// use.
  Future<R> submit<R>(FutureOr<R> Function() body) async {
    if (!_enabled) return body();
    final String trap = _trap ??= dvServerField(dvTrapLabel)?.value ?? '';
    if (trap.trim().isNotEmpty) throw const DVFormRefused();
    try {
      await _loading?.timeout(const Duration(seconds: 5));
    } on Object {
      // No ticket in time: the submission goes without, and the server says
      // whether that is enough.
    }
    final DVFormTicket? current = ticket.value;
    if (current == null || !current.enabled) return body();
    try {
      return await dvRunWithFormProof(
        DVFormProof(stamp: current.stamp, trap: trap, challenge: _token),
        () async => body(),
      );
    } finally {
      _fetch();
    }
  }

  /// The challenge, where the server asks for one; nothing otherwise.
  Widget challenge() => ValueListenableBuilder<DVFormTicket?>(
        valueListenable: ticket,
        builder: (BuildContext context, DVFormTicket? current, Widget? _) {
          final String? provider = current?.challengeProvider;
          final String? siteKey = current?.challengeSiteKey;
          if (current == null || provider == null || siteKey == null) {
            return const SizedBox.shrink();
          }
          // reCAPTCHA v3 asks nothing of the person and draws only its badge.
          final bool invisible = provider == 'recaptcha' && current.challengeVersion == 3;
          final Widget? view = challenge_view.dvFormChallengeView(
            provider: provider,
            siteKey: siteKey,
            version: current.challengeVersion,
            dark: Theme.of(context).brightness == Brightness.dark,
            action: action,
            onToken: (String? token) => _token = token,
          );
          final Widget body = view == null
              ? const Text('This form asks for a check that only runs in a web browser.')
              : SizedBox(width: 304, height: invisible ? 1 : 78, child: view);
          return KeyedSubtree(
            // A new ticket draws a new challenge: the last token was spent.
            key: ValueKey<String>('dv-form-challenge-${current.stamp}'),
            child: Tooltip(
              message: dvFormChallengeName,
              child: Semantics(label: dvFormChallengeName, container: true, child: body),
            ),
          );
        },
      );

  void dispose() => ticket.dispose();
}
