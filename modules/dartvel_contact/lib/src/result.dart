/// What the form is told after sending: sent, or what to fix by field.
library;

class const ContactResult({
  final bool sent = false,
  final Map<String, String> problems = const <String, String>{},
  final String message = '',
}) {
  factory ContactResult.fromJson(Map<String, Object?> json) => ContactResult(
        sent: json['sent'] == true,
        problems: <String, String>{
          for (final MapEntry<Object?, Object?> entry in ((json['problems'] as Map?) ?? const <Object?, Object?>{}).entries)
            '${entry.key}': '${entry.value}',
        },
        message: '${json['message'] ?? ''}',
      );

  Map<String, Object?> toJson() => <String, Object?>{'sent': sent, 'problems': problems, 'message': message};
}
