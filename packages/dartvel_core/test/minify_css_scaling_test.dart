// The server minifies every page it renders on request, and a captured
// page's layout stylesheet is hundreds of kilobytes of rules (sigmadev.digital
// /pricing-plans-and-services: 593 KB, 5,539 rules). Dropping each rule's last
// semicolon copied the whole output so far, once per closing brace, so one
// render spent seconds in the minifier copying a page it did not change.
import 'package:dartvel_core/dartvel.dart' show dvMinifyCss, dvMinifyHtml;
import 'package:test/test.dart';

String _layout(int rules) => <String>[
      '@media screen and (scripting:enabled){html:not([data-dv-app]){',
      for (int i = 0; i < rules; i++)
        '#dvp$i{left:${i % 400}px;top:calc(${i * 3}.5px + -443.33vw);width:16px;height:16px;z-index:$i;}',
      '}}',
    ].join();

void main() {
  test('each rule loses its last semicolon, and nothing else changes', () {
    expect(dvMinifyCss('a { color: red; }\nb{margin:0;padding:0;}'), 'a{color:red}b{margin:0;padding:0}');
    expect(dvMinifyCss('@media (x){a{b:c;}}'), '@media (x){a{b:c}}');
    expect(dvMinifyCss('a{content:";}";}'), 'a{content:";}"}');
    expect(dvMinifyCss('a{b:c;} ;'), 'a{b:c};');
    expect(dvMinifyCss('a{b:c ; }'), 'a{b:c}');
    expect(dvMinifyCss('a{b:c;/* x */}'), 'a{b:c}');
  });

  test('a captured page\'s layout stylesheet minifies in linear time', () {
    final String small = _layout(2000);
    final String large = _layout(40000); // 20 times the rules, about 3.6 MB
    final Stopwatch smallWatch = Stopwatch()..start();
    final String smallOut = dvMinifyCss(small);
    smallWatch.stop();
    final Stopwatch largeWatch = Stopwatch()..start();
    final String largeOut = dvMinifyCss(large);
    largeWatch.stop();
    expect(smallOut, isNot(contains(';}')));
    expect(largeOut, isNot(contains(';}')));
    expect(largeOut.length, lessThan(large.length));
    // Quadratic, 20 times the input is 400 times the time (minutes); linear,
    // it is 20. A wide margin, so a loaded machine does not fail it.
    expect(largeWatch.elapsedMilliseconds, lessThan(5000), reason: 'took ${largeWatch.elapsedMilliseconds} ms');
  });

  test('a page carrying that stylesheet minifies in well under a second', () {
    final String page = '<!DOCTYPE html><html><head><title>P</title></head><body>'
        '<div class="dvl"><style class="dvl-style">${_layout(6000)}</style><p>Plans</p></div></body></html>';
    final Stopwatch watch = Stopwatch()..start();
    final String out = dvMinifyHtml(page);
    watch.stop();
    expect(out, contains('<p>Plans</p>'));
    expect(watch.elapsedMilliseconds, lessThan(1500), reason: 'took ${watch.elapsedMilliseconds} ms');
  });
}
