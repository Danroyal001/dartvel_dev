/// The contact form, in the application's theme (light or dark): labelled
/// fields, each problem next to its field, Enter sends, a busy button, and
/// an accepted send goes on to the thank-you page at its own address.
library;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme, ColorScheme;

import '../dartvel_client/dartvel_client.dart';
import 'result.dart';
import 'rules.dart';

/// What the form holds while it is filled in.
class const ContactDraft({
  final String name = '',
  final String email = '',
  final String subject = '',
  final String message = '',
  final bool busy = false,
  final ContactResult? result,
}) {
  ContactDraft copyWith({String? name, String? email, String? subject, String? message, bool? busy, ContactResult? result, bool clearResult = false}) =>
      ContactDraft(
        name: name ?? this.name,
        email: email ?? this.email,
        subject: subject ?? this.subject,
        message: message ?? this.message,
        busy: busy ?? this.busy,
        result: clearResult ? null : (result ?? this.result),
      );
}

String _setting(String key, String fallback) {
  final String? value = DV.Modules.maybeGet('contact')?.settings.get<String>(key);
  return value == null || value.trim().isEmpty ? fallback : value.trim();
}

Widget _field(
  BuildContext context, {
  required String label,
  required String value,
  required ValueChanged<String> onChanged,
  required VoidCallback onSubmitted,
  String? error,
  bool multiline = false,
  DVInputKind kind = DVInputKind.text,
}) =>
    DVText(value).modifier(const DVModifier().input(
      label: label,
      kind: kind,
      multiline: multiline,
      error: error,
      onChanged: onChanged,
      onSubmitted: multiline ? null : onSubmitted,
    ));

/// The contact page.
Widget contactPage(BuildContext context) {
  final ColorScheme scheme = Theme.of(context).colorScheme;
  final DVSignal<ContactDraft> draft = context.signal<ContactDraft>(const ContactDraft());
  final ContactDraft current = draft.value;
  final ContactResult? result = current.result;
  final String heading = _setting('heading', 'Get in touch');
  final String intro = _setting('intro', '');
  // The same spam proof as every Dartvel form (dartvel.forms): a signed stamp
  // of when the form was drawn, the document's honeypot, and the captcha
  // when the project names one. contactSend requires it.
  final DVFormSpamGuard spam = context.signal(DVFormSpamGuard(action: 'contact')).value..start(context);

  Future<void> send() async {
    final ContactDraft now = draft.read();
    if (now.busy) return;
    // The same rules the server runs, so a mistake is shown at once; the
    // server checks again whatever this says.
    final Map<String, String> problems = await contactProblems(name: now.name, email: now.email, subject: now.subject, message: now.message);
    if (problems.isNotEmpty) {
      draft.value = now.copyWith(result: ContactResult(problems: problems, message: 'Check the fields marked below.'));
      return;
    }
    draft.value = now.copyWith(busy: true, clearResult: true);
    try {
      final ContactResult answer = await spam.submit(() => contactSend(
            name: now.name,
            email: now.email,
            subject: now.subject,
            message: now.message,
            fromJson: (Object? json) => ContactResult.fromJson((json as Map).cast<String, Object?>()),
          ));
      draft.value = draft.read().copyWith(busy: false, result: answer);
      // The thank-you page at its own address, where a plain post with
      // scripting off lands too: both ways of sending end at one URL.
      if (answer.sent && DV.Navigation.isAttached) DV.Navigation.navigate(contactSentTarget());
    } on DVFormRefused catch (refusal) {
      draft.value = draft.read().copyWith(busy: false, result: ContactResult(message: refusal.message));
    } catch (_) {
      draft.value = draft.read().copyWith(
        busy: false,
        result: const ContactResult(message: 'Your message could not be sent. Check your connection and try again.'),
      );
    }
  }

  void submit() => send();

  final List<Widget> body = <Widget>[
    DVText(heading).modifier(const DVModifier().semanticHeading(1).fontSize(36).fontWeight(FontWeight.w800).lineHeight(1.15).color(scheme.onSurface)),
    if (intro.isNotEmpty) DVText(intro).modifier(const DVModifier().fontSize(18).lineHeight(1.5).color(scheme.onSurfaceVariant)),
  ];

  if (result != null && result.sent) {
    body.add(DVBox.list(<Widget>[
      DVText(result.message).modifier(const DVModifier().fontSize(18).fontWeight(FontWeight.w600).lineHeight(1.5).color(scheme.onPrimaryContainer)),
      const DVText('Send another message').modifier(const DVModifier()
          .color(scheme.primary)
          .fontSize(15)
          .fontWeight(FontWeight.w600)
          .minimumTapTarget(width: 48, height: 48)
          .semanticButton()
          .tooltip('Clear the form to write another message')
          .onTap(() => draft.value = const ContactDraft())),
    ], spacing: 8).modifier(const DVModifier().padding(24).backgroundColor(scheme.primaryContainer).rounded(12)));
  } else {
    final Map<String, String> problems = result?.problems ?? const <String, String>{};
    if (result != null && result.message.isNotEmpty) {
      body.add(DVText(result.message).modifier(const DVModifier().fontSize(15).fontWeight(FontWeight.w600).color(scheme.error)));
    }
    body.addAll(<Widget>[
      _field(context, label: 'Your name', value: current.name, error: problems['name'], onSubmitted: submit,
          onChanged: (String v) => draft.value = draft.read().copyWith(name: v)),
      _field(context, label: 'Your email', value: current.email, kind: DVInputKind.email, error: problems['email'], onSubmitted: submit,
          onChanged: (String v) => draft.value = draft.read().copyWith(email: v)),
      _field(context, label: 'Subject (optional)', value: current.subject, error: problems['subject'], onSubmitted: submit,
          onChanged: (String v) => draft.value = draft.read().copyWith(subject: v)),
      _field(context, label: 'Message', value: current.message, multiline: true, error: problems['message'], onSubmitted: submit,
          onChanged: (String v) => draft.value = draft.read().copyWith(message: v)),
      DVText(current.busy ? 'Sending…' : 'Send message').modifier(const DVModifier()
          .color(scheme.onPrimary)
          .backgroundColor(scheme.primary)
          .fontSize(16)
          .fontWeight(FontWeight.w700)
          .paddingSymmetric(horizontal: 32, vertical: 15)
          .rounded(999)
          .opacity(current.busy ? 0.6 : 1)
          .minimumTapTarget(width: 48, height: 48)
          .semanticButton()
          .tooltip('Send your message')
          .onTap(submit)),
      spam.challenge(),
    ]);
  }

  return DVBox(
    DVBox.list(body, spacing: 24).modifier(const DVModifier().maxWidth(640).width(double.infinity)),
  ).modifier(const DVModifier().paddingSymmetric(horizontal: 16, vertical: 32).align(Alignment.topCenter));
}

/// Where an accepted send goes: the thank-you page, under wherever the
/// module is mounted.
DVRouteTarget contactSentTarget() =>
    DVRouteTarget(DV.Modules.maybeGet('contact')?.resolve(DVRoutes.sent.path) ?? DVRoutes.sent.path);

/// The thank-you page an accepted send goes on to (the server-rendered form
/// posted with scripting off lands here): the success words and a way back to
/// the form, in the application's theme.
Widget contactSentPage(BuildContext context) {
  final ColorScheme scheme = Theme.of(context).colorScheme;
  final String back = DV.Modules.maybeGet('contact')?.resolve(DVRoutes.index.path) ?? DVRoutes.index.path;
  return DVBox(
    DVBox.list(<Widget>[
      DVText(_setting('successMessage', 'Thank you. Your message has been sent.'))
          .modifier(const DVModifier().semanticHeading(1).fontSize(32).fontWeight(FontWeight.w800).lineHeight(1.2).color(scheme.onSurface)),
      DVBox.wrap(<Widget>[
        DVNavLink(
          to: DVRouteTarget(back),
          padding: EdgeInsets.zero,
          child: const DVText('Send another message')
              .modifier(const DVModifier().color(scheme.primary).fontSize(16).fontWeight(FontWeight.w600).lineHeight(1.4)),
        ),
      ]),
    ], spacing: 24).modifier(const DVModifier().maxWidth(640).width(double.infinity)),
  ).modifier(const DVModifier().paddingSymmetric(horizontal: 16, vertical: 32).align(Alignment.topCenter));
}
