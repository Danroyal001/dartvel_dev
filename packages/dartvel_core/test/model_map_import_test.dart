import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';
void main() {
  test('keyed model maps become typed-import rows without losing keys', () {
    final rows=dvModelMapNdjson('{"one":{"verdict":"reject","key":"forged"}}',keyField:'key');
    expect(rows,contains('"key":"one"'));
    expect(rows,isNot(contains('forged')));
  });
  test('non-object rows fail rather than disappearing', () {
    expect(()=>dvModelMapNdjson('{"one":"invalid"}',keyField:'key'),throwsFormatException);
  });
}
