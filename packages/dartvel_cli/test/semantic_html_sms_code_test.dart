// A texted code's field, captured from the running app, comes out of the
// document as a one-time-code input that reads the code from the message
// (WebOTP) before Flutter has taken over. The app marks the field with the
// semantics identifier `dartvel:sms-code`; only that field carries the
// script, and the page's policy lists it by hash.
import 'package:dartvel_cli/src/build/semantic_html.dart';
import 'package:dartvel_cli/src/build/semantics_capture.dart' show dvSemanticsExtractScript;
import 'package:dartvel_core/dartvel.dart' show dvInlineScriptHashes, dvPageContentSecurityPolicy;
import 'package:dartvel_core/framework.dart' show dvWebOtpScript;
import 'package:test/test.dart';

void main() {
  test('the capture reads the field mark the app wrote', () {
    final DVSemanticNode node = DVSemanticNode.fromJson(<String, Object?>{
      'role': 'textbox',
      'label': 'Code',
      'field': 'text',
      'autocomplete': 'one-time-code',
      'smsCode': true,
    });
    expect(node.fieldSmsCode, isTrue);
    expect(DVSemanticNode.fromJson(<String, Object?>{'role': 'textbox', 'label': 'Code', 'field': 'text'}).fieldSmsCode,
        isFalse);
  });

  test('the capture script takes the mark from the node identifier', () {
    expect(dvSemanticsExtractScript, contains("'sms-code'"));
    expect(dvSemanticsExtractScript, contains('smsCode'));
  });

  test('a texted code field is written with the WebOTP script, CSP-hashed', () {
    final String html = dvSemanticHtml(<DVSemanticNode>[
      const DVSemanticNode(role: 'textbox', label: 'Code', fieldType: 'text', fieldSmsCode: true),
    ]);
    expect(html, contains('autocomplete="one-time-code"'));
    expect(html, contains('inputmode="numeric"'));
    expect(html, contains('data-dv-sms-code'));
    expect(html, contains('<script>$dvWebOtpScript</script>'));
    final String policy = dvPageContentSecurityPolicy("script-src 'self' 'inline-scripts'", html);
    for (final String hash in dvInlineScriptHashes(html)) {
      expect(policy, contains(hash));
    }
  });

  test('any other code field has no script', () {
    final String html = dvSemanticHtml(<DVSemanticNode>[
      const DVSemanticNode(
          role: 'textbox', label: 'Authenticator code', fieldType: 'text', fieldAutocomplete: 'one-time-code'),
    ]);
    expect(html, contains('autocomplete="one-time-code"'));
    expect(html, isNot(contains(dvWebOtpScript)));
    expect(html, isNot(contains('data-dv-sms-code')));
  });
}
