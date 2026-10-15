import 'package:dartvel_cli/src/module_trust/capability_analysis.dart';
import 'package:test/test.dart';

void main() {
  test(
    'named storage root declares one capability, dynamic keys are permitted',
    () {
      final result = dvAnalyseModuleSources({
        'lib/read.dart':
            "final storage = DV.FileStorage.root('data'); storage.get(key);",
      });
      expect(result.uses.filesystem, contains('data'));
      expect(result.unresolved, isEmpty);
    },
  );
  test('computed named root is unresolved', () {
    final result = dvAnalyseModuleSources({
      'lib/read.dart': 'DV.FileStorage.root(rootName).get(key);',
    });
    expect(result.unresolved, isNotEmpty);
  });
}
