// Server-only: registers the provider the "Sign in with 360" button uses.
import 'dart:io' show Platform;

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:dartvel_core/dv.dart';

// docs:start auth-external-register
@DVBoot(entries: {DVEntryKind.server})
void _signInWith360(DVBoot boot) {
  final Map<String, String> env = Platform.environment;
  DVExternalSignIn.register(DVExternalProvider(
    id: '360',
    label: 'Sign in with 360',
    config: DVOAuth2Config(
      clientId: env['W360_CLIENT_ID'] ?? '',
      clientSecret: env['W360_CLIENT_SECRET'],
      authorizationEndpoint: Uri.parse('https://360.example/w360-auth/authorize'),
      tokenEndpoint: Uri.parse('https://360.example/wp-json/w360-auth/v1/token'),
      userInfoEndpoint: Uri.parse('https://360.example/wp-json/w360-auth/v1/userinfo'),
      redirectUri: Uri.parse('https://app.example/auth/external/360/callback'),
      scopes: const <String>['profile', 'email'],
    ),
    // Until this answers 2xx, the button sends people back with a note
    // instead of to a page that does not exist yet.
    availabilityUrl: Uri.parse('https://360.example/wp-json/w360-auth/v1/discovery'),
  ));
  DVExternalSignIn.onSignedIn((DVExternalSignInResult signedIn) async {
    // Make the app's own row for a new person, and pick their role.
    if (signedIn.accountCreated) DV.log('new member ${signedIn.profile.name}');
  });
}
// docs:end

// docs:start auth-external-presets
@DVBoot(entries: {DVEntryKind.server})
void _socialSignIn(DVBoot boot) {
  final Uri site = Uri.parse('https://app.example');
  DVExternalSignIn.register(DVExternalProvider.google(site: site));
  DVExternalSignIn.register(DVExternalProvider.github(site: site));
  DVExternalSignIn.register(DVExternalProvider.microsoft(site: site, tenant: 'common'));
}
// docs:end
