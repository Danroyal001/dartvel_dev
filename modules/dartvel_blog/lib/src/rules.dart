/// What a blog post has to be, in the framework's rule vocabulary. The same
/// rules are on the BlogPost data model, so a post written in Studio or
/// through the data API is held to them: a post with no slug, or one an
/// address cannot carry, would be listed and linked with no page of its own.
library;

import 'package:dartvel_core/dartvel.dart' show DVRule, DVValidationResult, dvValidate;

/// A slug: lowercase letters and digits in words joined by single hyphens.
const List<DVRule> blogSlugRules = <DVRule>[
  DVRule.required,
  DVRule.max(120),
  DVRule.regex(r'^[a-z0-9]+(?:-[a-z0-9]+)*$'),
];
const List<DVRule> blogTitleRules = <DVRule>[DVRule.required, DVRule.max(200)];

/// The words for each refusal: what to do, not what went wrong.
const Map<String, String> blogSlugMessages = <String, String>{
  'required': 'Give the post a slug, like my-first-post.',
  'max': 'Keep the slug under 120 characters.',
  'regex': 'Use lowercase letters, digits and hyphens, like my-first-post.',
};
const Map<String, String> blogTitleMessages = <String, String>{
  'required': 'Give the post a title.',
  'max': 'Keep the title under 200 characters.',
};

/// What is wrong with a post's slug and title, by field, one sentence each.
/// Empty when both are fine.
Future<Map<String, String>> blogPostProblems({required String slug, required String title}) async {
  final DVValidationResult result = await dvValidate(
    <String, Object?>{'slug': slug, 'title': title.trim()},
    const <String, List<DVRule>>{'slug': blogSlugRules, 'title': blogTitleRules},
    messages: <String, String>{
      for (final MapEntry<String, String> entry in blogSlugMessages.entries) 'slug.${entry.key}': entry.value,
      for (final MapEntry<String, String> entry in blogTitleMessages.entries) 'title.${entry.key}': entry.value,
    },
  );
  return <String, String>{
    for (final String field in result.errors.fields) field: result.errors.first(field)!,
  };
}
