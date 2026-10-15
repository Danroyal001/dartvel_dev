import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

// The generator reads model sources as text, so nothing else proves these
// annotations are valid Dart. This file is compiled by the test runner: if a
// field constructor is not a usable const annotation, it fails to build.
@DVModel()
class _Post {
  @DVModel.featuredImage()
  final DVImage cover;
  @DVModel.pageTitle()
  final String headline;
  @DVModel.mainContent()
  final String body;
  @DVModel.pageOrder(3)
  final String author;
  @DVModel.hideFromPage()
  final String internalReference;
  @DVModel.sensitiveField()
  final String auditToken;
  @DVModel.searchableField()
  final String tags;

  const _Post({
    required this.cover,
    required this.headline,
    required this.body,
    required this.author,
    required this.internalReference,
    required this.auditToken,
    required this.tags,
  });
}

void main() {
  test('page-composition annotations are model-scoped', () {
    // Grouped under DVModel like sensitiveField/searchableField, rather than
    // standing alone.
    expect(const DVModel.featuredImage().pageRole,
        DVModelPageRole.featuredImage);
    expect(const DVModel.pageTitle().pageRole, DVModelPageRole.pageTitle);
    expect(const DVModel.mainContent().pageRole, DVModelPageRole.mainContent);
    expect(const DVModel.hideFromPage().pageRole, DVModelPageRole.hidden);

    expect(const DVModel.pageOrder(3).pageOrderIndex, 3);
    expect(const DVModel.pageOrder(3).pageRole, isNull);
  });

  test('a model is versioned and hard-deleted unless it says otherwise', () {
    expect(const DVModel().version, isTrue);
    expect(const DVModel().softDelete, isFalse);
    const DVModel declared = DVModel(version: false, softDelete: true);
    expect(declared.version, isFalse);
    expect(declared.softDelete, isTrue);
    // A field annotation says nothing about how the model is written.
    expect(const DVModel.sensitiveField().version, isTrue);
    expect(const DVModel.sensitiveField().softDelete, isFalse);
  });

  test('a model generates public pages unless it opts out', () {
    expect(const DVModel().generatePublicPages, isTrue);
    expect(const DVModel(generatePublicPages: false).generatePublicPages,
        isFalse);
    // A field annotation mirrors the model's default rather than stating a
    // second, contradicting one.
    expect(const DVModel.sensitiveField().generatePublicPages, isTrue);
    expect(const DVModel.searchableField().generatePublicPages, isTrue);
    expect(const DVModel.pageTitle().generatePublicPages, isTrue);
    expect(const DVModel.model3dField().generatePublicPages, isTrue);
    expect(const DVModel.retain(years: 7, because: 'tax law')
        .generatePublicPages, isTrue);
  });

  test('seeing a sensitive field is a policy action of its own', () {
    // Distinct from view: a policy that lets anybody read an article must
    // not, by that alone, let anybody read its sensitive fields.
    expect(DVPolicyAction.viewSensitive, 'viewSensitive');
    expect(DVPolicyAction.viewSensitive, isNot(DVPolicyAction.view));
  });

  test('a model annotation carries no field-scoped metadata', () {
    const model = DVModel();

    expect(model.pageRole, isNull);
    expect(model.pageOrderIndex, isNull);
    expect(model.showInForms, isFalse);
  });

  test('the annotated input compiles and stays a private schema input', () {
    const post = _Post(
      cover: DVImage.asset('assets/cover.png'),
      headline: 'Headline',
      body: 'Body',
      author: 'Ada',
      internalReference: 'ref-1',
      auditToken: 'token',
      tags: 'dart',
    );

    expect(post.headline, 'Headline');
  });

  test('serializeDVModel resolves serializers for dynamic or Object references by runtimeType', () {
    registerDVModelSerializer<_Post>((post) => <String, Object?>{
      'headline': post.headline,
      'author': post.author,
    });
    const post = _Post(
      cover: DVImage.asset('assets/cover.png'),
      headline: 'Headline',
      body: 'Body',
      author: 'Ada',
      internalReference: 'ref-1',
      auditToken: 'token',
      tags: 'dart',
    );
    final Object dynamicRef = post;
    final Map<String, Object?>? serialized = serializeDVModel(dynamicRef);
    expect(serialized, isNotNull);
    expect(serialized!['headline'], 'Headline');
    expect(serialized['author'], 'Ada');
  });
}
