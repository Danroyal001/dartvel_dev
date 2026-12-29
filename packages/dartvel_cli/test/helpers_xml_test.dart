// One XML/HTML escaper for every file the build writes.
//
// Twelve build and packaging steps each kept a private `_xml`, and they did
// not agree: the iOS shim left `"` as it was (a display name with a quote
// broke the attribute it went into), and only the shortcuts escaped `'`. A
// value is now escaped the same way into an AndroidManifest attribute, an
// Info.plist string, a desktop entry's MIME XML, an AppStream file and the
// docs site's HTML.
import 'package:dartvel_cli/src/utils/helpers.dart';
import 'package:test/test.dart';

void main() {
  test('escapes the five characters XML and HTML attributes need', () {
    expect(escXml('Sales & "returns" <a> it\'s'),
        'Sales &amp; &quot;returns&quot; &lt;a&gt; it&#39;s');
  });

  test('an ampersand is escaped first, so an escape is never escaped twice', () {
    expect(escXml('&lt;'), '&amp;lt;');
  });
}
