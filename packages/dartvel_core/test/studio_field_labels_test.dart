// A refusal is read by the person filling in the form, so it names a field
// the way the form labels it ("Publish at"), never by its name in code
// ("publishAt").
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/src/admin/studio_api.dart' show dvStudioMissingFields;
import 'package:test/test.dart';

void main() {
  test('a field is called by its label: words split at capitals, first one capitalised', () {
    expect(dvStudioFieldLabel('publishAt'), 'Publish at');
    expect(dvStudioFieldLabel('title'), 'Title');
    expect(dvStudioFieldLabel('coverImageUrl'), 'Cover image url');
    expect(dvStudioFieldLabel('line2Text'), 'Line2 text');
    expect(dvStudioFieldLabel(''), '');
  });

  test('a field left empty is named by its label', () {
    const DVStudioModelSpec spec = DVStudioModelSpec(
      model: 'Post',
      table: 'posts',
      key: 'id',
      fields: <DVStudioFieldSpec>[
        DVStudioFieldSpec(name: 'id', type: 'String'),
        DVStudioFieldSpec(name: 'publishAt', type: 'DateTime'),
      ],
    );
    expect(dvStudioMissingFields(spec, <String, Object?>{'id': 'a'}),
        <String, String>{'publishAt': 'Publish at cannot be empty.'});
  });

  test("a model's @DVModel.validate rule with no label of its own names the field by its label", () async {
    const DVModelRules rules = DVModelRules(
      model: 'Post',
      fields: <String, DVFieldRules>{
        'publishAt': DVFieldRules(<DVRule>[DVRule.required]),
        'shortTitle': DVFieldRules(<DVRule>[DVRule.min(3)], label: 'short heading'),
      },
    );
    final DVErrorBag errors = await rules.validate(<String, Object?>{'shortTitle': 'Hi'});
    expect(errors.first('publishAt'), 'Publish at is required.');
    expect(errors.first('shortTitle'), 'short heading has to be at least 3 characters.',
        reason: 'a label the model gives is kept');
  });

  test("a value a field's rules refuse is named by its label", () {
    expect(
      dvStudioValueProblem(
          const DVStudioFieldSpec(name: 'shortTitle', type: 'String', minLength: 3), 'Hi'),
      'Short title has to be at least 3 characters.',
    );
    expect(
      dvStudioValueProblem(const DVStudioFieldSpec(name: 'seats', type: 'int', max: 12), 20),
      'Seats has to be at most 12.',
    );
  });
}
