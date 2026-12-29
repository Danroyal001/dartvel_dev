// A picture in the no-JS document fits the reading column. A record's image
// carries its real width ("width=1800") so its space is kept while it loads,
// and without a limit a browser with no scripting drew it 1800 pixels wide,
// off the side of a 44rem column and of a phone.
import 'package:dartvel_core/src/web/page_text.dart' show dvFallbackCss;
import 'package:test/test.dart';

void main() {
  test('pictures in the no-JS document are no wider than the column, and keep their shape', () {
    final RegExpMatch? rule = RegExp(r'\.dv-fallback img\{([^}]*)\}').firstMatch(dvFallbackCss);
    expect(rule, isNotNull);
    expect(rule!.group(1), contains('max-width:100%'));
    expect(rule.group(1), contains('height:auto'));
  });
}
