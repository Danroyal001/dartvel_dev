// One answer to "may this caller do that to this model's records".
//
// A data model declares who may view, create, update and delete its records
// with `@DVModel(access: DVModelAccess(...))`. The data API asked that (after
// any registered policy); GraphQL asked only a registered policy and refused
// otherwise; the model's pages asked only a registered view policy and were
// public otherwise. So `view: DVAccess.anyone` read over /_dartvel/data and
// was refused over /graphql, and `view: DVAccess.team` was refused over
// GraphQL but published on the record's page.
//
// The silent failure covered here is the page: a team-only model whose page
// answers 200 to anybody looks like a working site.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart'
    show DVModelPageAccess, dvModelActionAllowed;
import 'package:test/test.dart';

class MaAccount {
  MaAccount(this.name);
  final String name;
}

class MaRecord {}

void main() {
  const DVAuthAuthorization authorization = DVAuthAuthorization();
  const DVModelAccess access = DVModelAccess(
    view: DVAccess.anyone,
    create: DVAccess.signedIn,
    update: DVAccess.team,
    delete: DVAccess.nobody,
  );

  setUpAll(() {
    authorization.registerAction(
      dvStudioAccessAction,
      (Object? caller, Object? _) => caller is MaAccount && caller.name == 'owner',
    );
  });

  Future<bool> overGraphQL(String action, Object? caller, DVModelAccess? rules) async {
    try {
      await DVGraphQL.authorizeModel(
        'MaArticle.$action',
        resource: MaRecord(),
        user: caller,
        access: rules,
      );
      return true;
    } on DVGraphQLForbidden {
      return false;
    }
  }

  final Map<String, Object?> callers = <String, Object?>{
    'nobody signed in': null,
    'a signed-in reader': MaAccount('reader'),
    'the team': MaAccount('owner'),
  };
  final Map<String, Map<String, bool>> expected = <String, Map<String, bool>>{
    'nobody signed in': <String, bool>{
      'view': true, 'viewAny': true, 'create': false, 'update': false, 'delete': false,
    },
    'a signed-in reader': <String, bool>{
      'view': true, 'viewAny': true, 'create': true, 'update': false, 'delete': false,
    },
    'the team': <String, bool>{
      'view': true, 'viewAny': true, 'create': true, 'update': true, 'delete': false,
    },
  };

  for (final MapEntry<String, Object?> who in callers.entries) {
    test('GraphQL, the data API rule and the page agree for ${who.key}', () async {
      for (final MapEntry<String, bool> rule in expected[who.key]!.entries) {
        final bool shared = await dvModelActionAllowed(
          'MaArticle',
          rule.key,
          caller: who.value,
          resource: MaRecord(),
          access: access,
        );
        expect(shared, rule.value, reason: '${rule.key} for ${who.key}');
        expect(
          await overGraphQL(rule.key, who.value, access),
          rule.value,
          reason: 'GraphQL ${rule.key} for ${who.key}',
        );
      }
      expect(
        await const DVModelPageAccess().mayView(
          'MaArticle', who.value, MaRecord(), access: access),
        isTrue,
      );
    });
  }

  test('a team-only model is not published on its page', () async {
    const DVModelAccess teamOnly = DVModelAccess();
    expect(
      await const DVModelPageAccess().mayView('MaArticle', null, MaRecord(), access: teamOnly),
      isFalse,
    );
    expect(await overGraphQL('view', null, teamOnly), isFalse);
    expect(
      await const DVModelPageAccess().mayView(
        'MaArticle', MaAccount('owner'), MaRecord(), access: teamOnly),
      isTrue,
    );
  });

  test('a registered policy wins over the declared access on every surface', () async {
    authorization.registerAction(
      'MaPolicied.view',
      (Object? caller, Object? _) => caller is MaAccount,
    );
    const DVModelAccess open = DVModelAccess(view: DVAccess.anyone);
    expect(
      await dvModelActionAllowed('MaPolicied', 'view', caller: null, access: open),
      isFalse,
    );
    expect(
      await const DVModelPageAccess().mayView('MaPolicied', null, MaRecord(), access: open),
      isFalse,
    );
  });

  test('with neither a policy nor declared access each surface keeps its default', () async {
    // GraphQL refuses what nothing answers; a page is public unless the
    // record is personal; protected fields are never shown.
    expect(await overGraphQL('update', MaAccount('owner'), null), isFalse);
    expect(
      await const DVModelPageAccess().mayView('MaUndeclared', null, MaRecord()),
      isTrue,
    );
    expect(
      await const DVModelPageAccess()
          .mayView('MaUndeclared', null, MaRecord(), personal: true),
      isFalse,
    );
    expect(
      await const DVModelPageAccess().mayViewProtected(
          'MaUndeclared', MaAccount('owner'), MaRecord()),
      isFalse,
    );
  });
}
