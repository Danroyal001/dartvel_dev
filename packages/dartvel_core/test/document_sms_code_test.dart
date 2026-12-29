// A texted code's field in the server-rendered page reads the code from the
// message itself (WebOTP), before Flutter has taken over.
//
// The page is the document for 8 to 15 seconds on a phone on mobile data, and
// that is exactly when the text arrives. The field asks the browser for it
// the moment it is in the page; the code it gets is typed into the field as a
// person would, so the handover carries it into the app's own field. Under a
// Dartvel page's Content-Security-Policy the only script that runs is one the
// policy lists by hash, so the asking is a script element whose text never
// changes -- one hash for every page -- and never an inline handler or eval.
import 'package:dartvel_core/dartvel.dart'
    show dvInlineScriptHashes, dvPageContentSecurityPolicy;
import 'package:dartvel_core/framework.dart' show dvDocumentField, dvWebOtpScript;
import 'package:test/test.dart';

void main() {
  final String code = dvDocumentField(type: 'text', label: 'Code', id: 'c', smsCode: true);

  test('a texted code field is a one-time-code input the browser fills', () {
    expect(code, contains('autocomplete="one-time-code"'));
    expect(code, contains('inputmode="numeric"'));
    expect(code, contains('data-dv-sms-code'));
  });

  test('it carries the WebOTP script, which the page policy lists', () {
    expect(code, contains('<script>$dvWebOtpScript</script>'));
    final String policy = dvPageContentSecurityPolicy("script-src 'self' 'inline-scripts'", code);
    expect(policy, contains(dvInlineScriptHashes(code).single));
    expect(policy, isNot(contains('unsafe-inline')));
  });

  test('two texted code fields on a page need one hash', () {
    final String two = code + dvDocumentField(type: 'text', label: 'Again', id: 'd', smsCode: true);
    expect(dvInlineScriptHashes(two), hasLength(1));
  });

  test('a code field that was not texted, and every other field, carry no script', () {
    expect(dvDocumentField(type: 'text', label: 'Code', id: 'c', autocomplete: 'one-time-code'),
        isNot(contains('<script')));
    expect(dvDocumentField(type: 'text', label: 'Code', id: 'c', autocomplete: 'one-time-code'),
        isNot(contains('data-dv-sms-code')));
  });

  test('the script asks WebOTP only where the browser has it, and can be cancelled', () {
    expect(dvWebOtpScript, contains('"OTPCredential" in w'));
    expect(dvWebOtpScript, contains('navigator.credentials.get'));
    expect(dvWebOtpScript, contains('transport:["sms"]'));
    expect(dvWebOtpScript, contains('AbortController'));
    // Shared with the app, which takes the request over at the handover.
    expect(dvWebOtpScript, contains('__dvWebOtp'));
    // Typed as a person types, so the handover carries it.
    expect(dvWebOtpScript, contains('"input"'));
  });

  test('the script evaluates nothing and reads as no tag', () {
    expect(dvWebOtpScript, isNot(contains('eval')));
    expect(dvWebOtpScript, isNot(contains('Function(')));
    expect(dvWebOtpScript, isNot(contains('<')));
    expect(dvWebOtpScript, isNot(contains('>')));
  });
}
