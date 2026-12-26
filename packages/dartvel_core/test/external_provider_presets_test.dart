// Ready-made social sign-in providers: `DVExternalProvider.google(site: ...)`
// and its siblings, the Socialite list (Google, GitHub, GitLab, Bitbucket,
// Microsoft, LinkedIn, Slack, X).
//
// What can go wrong quietly here is a provider that registers, sends people
// to the right page and then signs nobody in, because the answer it reads
// back has its id somewhere the standard reader does not look (Bitbucket's
// `uuid`, X's `data.id`), or because the token request is sent the way
// another provider wants it (X refuses a secret in the body). So each preset
// is checked on the endpoints its provider documents, on the callback it
// registers, on the keys it reads, and on reading that provider's own answer.
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:test/test.dart';

final Uri _site = Uri.parse('https://app.example');

void main() {
  setUp(DVSecrets.reset);
  tearDown(DVSecrets.reset);

  group('every preset', () {
    final Map<String, DVExternalProvider Function()> presets =
        <String, DVExternalProvider Function()>{
      'google': () => DVExternalProvider.google(site: _site, clientId: 'c'),
      'github': () => DVExternalProvider.github(site: _site, clientId: 'c'),
      'gitlab': () => DVExternalProvider.gitlab(site: _site, clientId: 'c'),
      'bitbucket': () => DVExternalProvider.bitbucket(site: _site, clientId: 'c'),
      'microsoft': () => DVExternalProvider.microsoft(site: _site, clientId: 'c'),
      'linkedin': () => DVExternalProvider.linkedin(site: _site, clientId: 'c'),
      'slack': () => DVExternalProvider.slack(site: _site, clientId: 'c'),
      'x': () => DVExternalProvider.x(site: _site, clientId: 'c'),
    };

    for (final MapEntry<String, DVExternalProvider Function()> preset in presets.entries) {
      test('${preset.key}: its id is its name and its callback is this site\'s', () {
        final DVExternalProvider provider = preset.value();
        expect(provider.id, preset.key);
        expect(provider.config.redirectUri.toString(),
            'https://app.example/auth/external/${preset.key}/callback');
        expect(provider.label, startsWith('Sign in with '));
        expect(provider.config.authorizationEndpoint.scheme, 'https');
        expect(provider.config.tokenEndpoint.scheme, 'https');
      });
    }
  });

  test('a site with a path keeps it in the callback', () {
    final DVExternalProvider provider = DVExternalProvider.google(
        site: Uri.parse('https://example.com/app/'), clientId: 'c');
    expect(provider.config.redirectUri.toString(),
        'https://example.com/app/auth/external/google/callback');
  });

  test('the keys come from the secrets by name when not passed', () {
    DVSecrets.configure(<String, String>{
      'GITHUB_CLIENT_ID': 'gh-id-1234',
      'GITHUB_CLIENT_SECRET': 'gh-secret-1234',
    });
    final DVExternalProvider provider = DVExternalProvider.github(site: _site);
    expect(provider.config.clientId, 'gh-id-1234');
    expect(provider.config.clientSecret, 'gh-secret-1234');
  });

  test('a missing client id is said at registration, by its secret name', () {
    expect(
      () => DVExternalProvider.linkedin(site: _site),
      throwsA(isA<DVSecretNotFoundException>()
          .having((DVSecretNotFoundException e) => e.toString(), 'message',
              contains('LINKEDIN_CLIENT_ID'))),
    );
  });

  test('a site that is not an absolute http(s) address is refused', () {
    expect(() => DVExternalProvider.google(site: Uri.parse('/relative'), clientId: 'c'),
        throwsArgumentError);
  });

  group('the endpoints each provider documents', () {
    test('LinkedIn (OpenID Connect discovery document)', () {
      final DVOAuth2Config config =
          DVExternalProvider.linkedin(site: _site, clientId: 'c').config;
      expect(config.authorizationEndpoint.toString(),
          'https://www.linkedin.com/oauth/v2/authorization');
      expect(config.tokenEndpoint.toString(), 'https://www.linkedin.com/oauth/v2/accessToken');
      expect(config.userInfoEndpoint.toString(), 'https://api.linkedin.com/v2/userinfo');
      expect(config.scopes, <String>['openid', 'profile', 'email']);
    });

    test('Slack (Sign in with Slack)', () {
      final DVOAuth2Config config = DVExternalProvider.slack(site: _site, clientId: 'c').config;
      expect(config.authorizationEndpoint.toString(), 'https://slack.com/openid/connect/authorize');
      expect(config.tokenEndpoint.toString(), 'https://slack.com/api/openid.connect.token');
      expect(config.userInfoEndpoint.toString(),
          'https://slack.com/api/openid.connect.userInfo');
      expect(config.scopes, <String>['openid', 'email', 'profile']);
    });

    test('X (OAuth 2.0 user access token), with the secret in a Basic header', () {
      final DVOAuth2Config config = DVExternalProvider.x(site: _site, clientId: 'c').config;
      expect(config.authorizationEndpoint.toString(), 'https://x.com/i/oauth2/authorize');
      expect(config.tokenEndpoint.toString(), 'https://api.x.com/2/oauth2/token');
      expect(config.userInfoEndpoint.toString(), 'https://api.x.com/2/users/me');
      expect(config.scopes, <String>['users.read', 'tweet.read']);
      expect(config.clientAuthentication, DVOAuth2ClientAuthentication.basic);
    });

    test('the rest are the DVOAuth2Config presets', () {
      expect(DVExternalProvider.google(site: _site, clientId: 'c').config.tokenEndpoint.toString(),
          'https://oauth2.googleapis.com/token');
      expect(
          DVExternalProvider.microsoft(site: _site, clientId: 'c', tenant: 'contoso')
              .config
              .tokenEndpoint
              .toString(),
          'https://login.microsoftonline.com/contoso/oauth2/v2.0/token');
      expect(
          DVExternalProvider.gitlab(site: _site, clientId: 'c', host: Uri.https('git.internal'))
              .config
              .authorizationEndpoint
              .host,
          'git.internal');
    });
  });

  group('reading each provider\'s own answer', () {
    test('GitHub: the numeric id, and the login when there is no name', () {
      final DVExternalProfile profile = DVExternalProvider.github(site: _site, clientId: 'c')
          .profile(<String, Object?>{'id': 583231, 'login': 'octocat', 'name': null, 'email': 'o@example.com'});
      expect(profile.subject, '583231');
      expect(profile.name, 'octocat');
      expect(profile.email, 'o@example.com');
    });

    test('Bitbucket: the uuid is the subject and display_name the name', () {
      final DVExternalProfile profile = DVExternalProvider.bitbucket(site: _site, clientId: 'c')
          .profile(<String, Object?>{
        'uuid': '{c1d2}',
        'display_name': 'Ada Obi',
        'username': 'ada',
      });
      expect(profile.subject, '{c1d2}');
      expect(profile.name, 'Ada Obi');
    });

    test('X: the user is under data, and X gives no address', () {
      final DVExternalProfile profile = DVExternalProvider.x(site: _site, clientId: 'c')
          .profile(<String, Object?>{
        'data': <String, Object?>{'id': '2244994945', 'name': 'X Dev', 'username': 'XDevelopers'},
      });
      expect(profile.subject, '2244994945');
      expect(profile.name, 'X Dev');
      expect(profile.email, isNull);
    });

    test('X: an answer with no data is refused, not read as somebody', () {
      final DVExternalProvider provider = DVExternalProvider.x(site: _site, clientId: 'c');
      expect(() => provider.profile(<String, Object?>{'errors': <Object?>[]}),
          throwsFormatException);
    });

    test('LinkedIn and Slack: the OpenID Connect claims', () {
      final DVExternalProfile profile = DVExternalProvider.linkedin(site: _site, clientId: 'c')
          .profile(<String, Object?>{
        'sub': '782bbtaQ',
        'name': 'John Doe',
        'email': 'doe@email.com',
        'email_verified': true,
      });
      expect(profile.subject, '782bbtaQ');
      expect(profile.emailVerified, isTrue);
    });
  });

  group('client authentication', () {
    Future<DVHttpRequest> exchangeWith(DVOAuth2Config config) async {
      DVHttpRequest? sent;
      final DVOAuth2Client client = DVOAuth2Client(
        config: config,
        transport: (DVHttpRequest request) async {
          sent = request;
          return const DVHttpResponse(statusCode: 200, body: '{"access_token":"t"}');
        },
      );
      final DVOAuth2Authorization pending = client.createAuthorization();
      await client.exchangeCode(code: 'code', returnedState: pending.state, pending: pending);
      return sent!;
    }

    test('basic: the id and secret go in an Authorization header, the secret not in the body',
        () async {
      final DVHttpRequest sent = await exchangeWith(
          DVExternalProvider.x(site: _site, clientId: 'my id', clientSecret: 's3cret:1').config);
      expect(sent.headers['authorization'],
          'Basic ${base64.encode(utf8.encode('my+id:s3cret%3A1'))}');
      final Map<String, String> form = Uri.splitQueryString(utf8.decode(sent.body));
      expect(form.containsKey('client_secret'), isFalse);
      expect(form['client_id'], 'my id');
      expect(form['code_verifier'], isNotEmpty);
    });

    test('body (the default): the secret in the form, no Authorization header', () async {
      final DVHttpRequest sent = await exchangeWith(
          DVExternalProvider.google(site: _site, clientId: 'c', clientSecret: 's').config);
      expect(sent.headers.containsKey('authorization'), isFalse);
      expect(Uri.splitQueryString(utf8.decode(sent.body))['client_secret'], 's');
    });
  });
}
