import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  test('CSV round trips multiline quotes, null and empty distinctly', () {
    final rows = <List<Object?>>[
      ['id', 'note', 'optional'],
      ['1', 'line\n"quoted",text', null],
      ['2', '', ''],
    ];
    final csv = dvEncodeCsv(rows);
    expect(dvDecodeCsv(csv), [
      ['id', 'note', 'optional'],
      ['1', 'line\n"quoted",text', null],
      ['2', '', ''],
    ]);
  });
  test('unterminated quote fails instead of truncating records', () {
    expect(() => dvDecodeCsv('id,note\n1,"broken'), throwsFormatException);
  });
}
