// A post goes through Draft, Review, Schedule and Publish in Studio: the
// BlogPost model asks for the content workflow, so Studio's Data screen runs
// its records through it and refuses a direct save. Read from what
// `dartvel routes` generated for Studio, which the module's other tests also
// build on.
import 'dart:io';

import 'package:test/test.dart';

void main() {
  test("Studio's spec for BlogPost says it goes through the workflow", () {
    final String pages = File('lib/dartvel_client/model_pages.g.dart').readAsStringSync();
    final int start = pages.indexOf("DVStudioModelSpec(\n    model: 'BlogPost'");
    expect(start, isNot(-1), reason: 'no Studio spec for BlogPost; run dartvel routes');
    final String spec = pages.substring(start, pages.indexOf('\n  ),', start));
    expect(spec, contains('workflow: true'));
  });

  test("a draft post is previewed on the post's own page", () {
    final String pages = File('lib/dartvel_client/model_pages.g.dart').readAsStringSync();
    final int start = pages.indexOf("DVStudioModelSpec(\n    model: 'BlogPost'");
    final String spec = pages.substring(start, pages.indexOf('\n  ),', start));
    expect(spec, contains("page: '/posts/:slug'"));
  });
}