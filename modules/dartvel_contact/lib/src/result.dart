/// What the form is told after sending: sent, or what to fix by field.
///
/// It is a [DVFormAnswer], so the server-rendered form posted with scripting
/// off is answered from it too: on to the thank-you page when sent, back to
/// the form with each problem next to its field when not.
library;

import 'package:dartvel_core/dartvel.dart' show DVFormAnswer;

class const ContactResult({
  final bool sent = false,
  final Map<String, String> problems = const <String, String>{},
  final String message = '',
}) implements DVFormAnswer {
  factory ContactResult.fromJson(Map<String, Object?> json) => ContactResult(
        sent: json['sent'] == true,
        problems: <String, String>{
          for (final MapEntry<Object?, Object?> entry in ((json['problems'] as Map?) ?? const <Object?, Object?>{}).entries)
            '${entry.key}': '${entry.value}',
        },
        message: '${json['message'] ?? ''}',
      );

  @override
  bool get accepted => sent;

  @override
  Map<String, String> get fieldErrors => problems;

  Map<String, Object?> toJson() => <String, Object?>{'sent': sent, 'problems': problems, 'message': message};
}
