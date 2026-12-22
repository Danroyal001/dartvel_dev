// A data model designed in Studio is keyed the way the generator keys the
// model it writes out: by its id where it has one, even when it also has a
// slug. The slug is the page's address, not the record's key.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

DVStudioModelSpec course(String key) => DVStudioModelSpec(
      model: 'Course',
      table: dvStudioTableFor('Course'),
      key: key,
      fields: const <DVStudioFieldSpec>[
        DVStudioFieldSpec(name: 'id', type: 'String'),
        DVStudioFieldSpec(name: 'slug', type: 'String'),
        DVStudioFieldSpec(name: 'title', type: 'String'),
      ],
      origin: DVStudioModelOrigin.studio,
    );

void main() {
  test('a model with an id and a slug is keyed by its id', () {
    expect(
      dvStudioDefinitionProblems(course('id'),
          others: const <String, DVStudioModelSpec>{}),
      isEmpty,
    );
  });

  test('keying it by its slug is refused, as find() would not use it', () {
    expect(
      dvStudioDefinitionProblems(course('slug'),
          others: const <String, DVStudioModelSpec>{}),
      contains(contains('found by its id')),
    );
  });

  test('a model with a slug and no id is still keyed by its slug', () {
    const DVStudioModelSpec tag = DVStudioModelSpec(
      model: 'Tag',
      table: 'tags',
      key: 'slug',
      fields: <DVStudioFieldSpec>[
        DVStudioFieldSpec(name: 'slug', type: 'String'),
        DVStudioFieldSpec(name: 'label', type: 'String'),
      ],
      origin: DVStudioModelOrigin.studio,
    );
    expect(
      dvStudioDefinitionProblems(tag,
          others: const <String, DVStudioModelSpec>{}),
      isEmpty,
    );
  });
}
