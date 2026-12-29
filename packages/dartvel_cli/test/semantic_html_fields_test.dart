// The fields of a form, in the document the server sends.
//
// A page's form used to vanish from its server-rendered HTML: the capture
// walked links, headings and Flutter's semantics nodes and skipped the
// <input> Flutter puts inside a text field's node, so a sign-in page went out
// as its heading and nothing else. A reader before Flutter painted, a reader
// with no scripting and a screen reader in the document all met a form with
// no fields. Now a field is a labelled input, and a password field carries the
// same eye the running app draws: a button named "Show password", with that
// name as its tooltip, and aria-pressed for whether the password is showing.
import 'package:dartvel_cli/src/build/semantic_html.dart';
import 'package:test/test.dart';

DVSemanticNode field(String label, {String type = 'text'}) =>
    DVSemanticNode(role: 'textbox', label: label, fieldType: type);

/// The eye the running app put beside a password field. The document writes
/// its own, so the captured one must not come out a second time.
const DVSemanticNode capturedEye = DVSemanticNode(role: 'reveal');

void main() {
  kindFieldTests();
  honeypotTests();
  group('a captured text field', () {
    test('is a labelled input, named for the field it was', () {
      final String html = dvSemanticHtml(<DVSemanticNode>[field('Email', type: 'email')]);
      expect(html, contains('<label for="dv-field-1">Email</label>'));
      expect(html, contains('<input id="dv-field-1" type="email" name="Email" '
          'data-dv-field="Email"'));
    });

    test('a multi-line field is a textarea', () {
      final String html =
          dvSemanticHtml(<DVSemanticNode>[field('Notes', type: 'textarea')]);
      expect(html, contains('<textarea id="dv-field-1" name="Notes" '
          'data-dv-field="Notes"></textarea>'));
    });

    test('two fields get two ids', () {
      final String html = dvSemanticHtml(<DVSemanticNode>[
        field('Email', type: 'email'),
        field('Password', type: 'password'),
      ]);
      expect(html, contains('id="dv-field-1"'));
      expect(html, contains('id="dv-field-2"'));
    });

    test('a field with no name is not written: an input nobody can name is '
        'one a screen reader announces as "edit text"', () {
      expect(dvSemanticHtml(<DVSemanticNode>[field('')]), isEmpty);
    });

    test('its label is escaped', () {
      final String html = dvSemanticHtml(<DVSemanticNode>[field('"><script>')]);
      expect(html, isNot(contains('<script>')));
    });
  });

  group('a captured password field', () {
    late String html;
    setUp(() {
      html = dvSemanticHtml(<DVSemanticNode>[
        field('Password', type: 'password'),
        capturedEye,
      ]);
    });

    test('is a password input', () {
      expect(html, contains('<input id="dv-field-1" type="password" '
          'name="Password" data-dv-field="Password"'));
    });

    test('has the eye: a real button, named, with its tooltip, not pressed, '
        'pointing at the field it reveals', () {
      final RegExpMatch? button =
          RegExp(r'<button[^>]*class="dv-reveal"[^>]*>([^<]*)</button>')
              .firstMatch(html);
      expect(button, isNotNull, reason: html);
      final String tag = button!.group(0)!;
      expect(tag, contains('type="button"'));
      expect(tag, contains('aria-label="Show password"'));
      expect(tag, contains('title="Show password"'));
      expect(tag, contains('aria-pressed="false"'));
      expect(tag, contains('aria-controls="dv-field-1"'));
      // A name in the document too, for a reader with no styles.
      expect(button.group(1), 'Show password');
    });

    // Pressing it is checked in Chrome, under the page's own policy
    // (semantic_html_reveal_csp_browser_test.dart). Here: what that policy
    // would refuse. An inline handler is not a script element, no hash
    // allows it, and a Dartvel page never writes 'unsafe-inline'.
    test("no inline event handler: the page's policy would refuse it", () {
      expect(RegExp(r'\son[a-z]+\s*=', caseSensitive: false).hasMatch(html), isFalse,
          reason: html);
      expect(RegExp(r'<button[^>]*class="dv-reveal"[^>]*data-dv-reveal').hasMatch(html), isTrue,
          reason: 'the eye is found by its data attribute: $html');
    });

    test('the eye the app drew is not written a second time', () {
      expect(RegExp('class="dv-reveal"').allMatches(html), hasLength(1));
    });
  });

  test('a captured eye with no field before it writes nothing', () {
    expect(dvSemanticHtml(const <DVSemanticNode>[capturedEye]), isEmpty);
  });

  test('read from the capture: a textbox node keeps its field type', () {
    final List<DVSemanticNode> nodes = DVSemanticNode.listFromJson(
        '[{"role":"textbox","label":"Password","field":"password"}]');
    expect(nodes.single.fieldType, 'password');
    expect(dvSemanticHtml(nodes), contains('type="password"'));
  });
}

// The type, inputmode and autocomplete Flutter's own <input> carries for a
// field's `kind` are written into the server-rendered input, so a phone opens
// the dial pad and a password manager fills the field before Flutter runs.
void kindFieldTests() {
  group('a captured field with an input kind', () {
    test('keeps inputmode and autocomplete', () {
      final String html = dvSemanticHtml(<DVSemanticNode>[
        const DVSemanticNode(
          role: 'textbox',
          label: 'Phone',
          fieldType: 'tel',
          fieldInputMode: 'tel',
          fieldAutocomplete: 'tel',
        ),
      ]);
      expect(html, contains('type="tel"'));
      expect(html, contains('inputmode="tel"'));
      expect(html, contains('autocomplete="tel"'));
    });

    test('reads them from the prerender step\'s node', () {
      final DVSemanticNode node = DVSemanticNode.fromJson(<String, Object?>{
        'role': 'textbox',
        'label': 'Price',
        'field': 'text',
        'inputmode': 'decimal',
        'autocomplete': 'off',
      });
      expect(node.fieldInputMode, 'decimal');
      // Flutter writes off where no hint was given: not a kind, not kept.
      expect(node.fieldAutocomplete, isNull);
    });

    test('a field with no kind writes neither attribute', () {
      final String html = dvSemanticHtml(<DVSemanticNode>[
        const DVSemanticNode(role: 'textbox', label: 'Notes', fieldType: 'text', fieldInputMode: 'text'),
      ]);
      // The page's honeypot carries autocomplete="off" of its own; the claim is
      // about the captured field.
      final String field = RegExp(r'<input id="dv-field-1"[^>]*>').firstMatch(html)!.group(0)!;
      expect(html, isNot(contains('inputmode')));
      expect(field, isNot(contains('autocomplete')));
    });

    test('an inputmode that is not a keyboard name is dropped', () {
      final String html = dvSemanticHtml(<DVSemanticNode>[
        const DVSemanticNode(role: 'textbox', label: 'X', fieldType: 'text', fieldInputMode: '"><script>'),
      ]);
      expect(html, isNot(contains('<script>')));
      expect(html, isNot(contains('inputmode')));
    });
  });
}

void honeypotTests() {
  group('the honeypot', () {
    test('a document with fields carries exactly one, after its first field', () {
      final String html = dvSemanticHtml(<DVSemanticNode>[
        field('Email', type: 'email'),
        field('Password', type: 'password'),
      ]);
      expect('class="dv-trap"'.allMatches(html).length, 1);
      expect(html.indexOf('dv-trap'), greaterThan(html.indexOf('dv-field-1')));
      expect(html, contains('aria-hidden="true"'));
      expect(html, contains('tabindex="-1"'));
    });

    test('a document without fields carries none', () {
      expect(dvSemanticHtml(const <DVSemanticNode>[DVSemanticNode(label: 'Hello')]),
          isNot(contains('dv-trap')));
    });
  });
}
