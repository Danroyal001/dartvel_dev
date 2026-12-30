// A rule inside @media is still a rule: its selector is a selector, not a
// declaration. The minifier read every `:` inside a brace as a property's
// colon and took the space before it, so `@media (scripting:none){.dv-fallback
// :is(input){...}}` came out as `.dv-fallback:is(input)` -- the reading
// column itself had to be an input -- and with scripting off a form's fields
// kept the browser's own look, white in dark mode with near-white words.
import 'package:dartvel_core/dartvel.dart' show dvMinifyCss;
import 'package:test/test.dart';

void main() {
  test('a descendant pseudo-class selector inside @media keeps its space', () {
    expect(
      dvMinifyCss('@media (scripting:none){.dv-fallback :is(input,textarea){color:red}}'),
      '@media (scripting:none){.dv-fallback :is(input,textarea){color:red}}',
    );
    expect(
      dvMinifyCss('@media (prefers-color-scheme: dark) { :where(.dv-fallback) :is(button) { color: #fff; } }'),
      '@media (prefers-color-scheme:dark){:where(.dv-fallback) :is(button){color:#fff}}',
    );
  });

  test('nested grouping rules keep it too', () {
    expect(
      dvMinifyCss('@media (scripting:none){@media (prefers-color-scheme:dark){nav :hover{a:b}}}'),
      '@media (scripting:none){@media (prefers-color-scheme:dark){nav :hover{a:b}}}',
    );
    expect(dvMinifyCss('@supports (display:grid){p :first-child{x:y}}'), '@supports (display:grid){p :first-child{x:y}}');
  });

  test('declarations inside @media still lose the spaces around their colon', () {
    expect(dvMinifyCss('@media (x){a{color : red;}}'), '@media (x){a{color:red}}');
    expect(dvMinifyCss('@font-face{font-family : x;}'), '@font-face{font-family:x}');
  });
}
