/// The one answer to "may this caller do that to this data model's records".
///
/// Three surfaces ask it: the GraphQL fields a model generates
/// (`DVGraphQL.authorizeModel`), the data API (`/_dartvel/data/<Model>`) and
/// the model's pages (`DVModelPageAccess`). They used to answer it three
/// ways, so a model declaring `@DVModel(access: DVModelAccess(view:
/// DVAccess.anyone))` read over the data API and was refused over GraphQL,
/// and a team-only model was published on its page. Every one of them now
/// asks this.
library;

import '../../dartvel.dart' show DVAuthAuthorization;
import '../admin/studio_access.dart' show dvStudioAccessAction;
import '../annotations/model_access.dart';
import 'api_scopes.dart' show DVApiScopes;
import 'session_authentication.dart' show DVSessionPrincipal;

/// Whether [caller] may [action] [model]'s records, [resource] being the
/// record in question where there is one.
///
/// In order:
///
/// 1. A policy registered for `<model>.<action>` decides. One that throws,
///    or that cannot be asked with this caller, refuses.
/// 2. Otherwise the model's declared [access] decides: `viewAny` and `view`
///    are its `view` rule, `create`, `update` and `delete` their own, and
///    any other action (`viewSensitive`, say) is nobody's. `signedIn` is any
///    caller; `team` is whoever the application's `Studio.access` policy
///    admits, or what [team] says where the surface has its own check.
/// 3. With neither, [undeclared]: GraphQL refuses, a page is public unless
///    its record is personal.
///
/// The caller is resolved by the surface -- the request's session on the
/// data API, the authenticated caller or `DV.Auth.currentUser` on GraphQL,
/// the viewer handed to a page -- because what counts as "who is asking"
/// differs between a request and a static build; the answer for a given
/// caller does not.
Future<bool> dvModelActionAllowed(
  String model,
  String action, {
  Object? caller,
  Object? resource,
  DVModelAccess? access,
  Future<bool> Function()? team,
  bool undeclared = false,
}) async {
  const DVAuthAuthorization authorization = DVAuthAuthorization();
  final String named = '$model.$action';
  if (authorization.registeredPolicies.contains(DVApiScopes.policyKeyOf(named))) {
    return _ask(named, caller, resource);
  }
  if (access == null) return undeclared;
  final DVAccess rule = access.of(action == 'viewAny' ? 'view' : action);
  return switch (rule) {
    DVAccess.anyone => true,
    DVAccess.signedIn => caller != null,
    DVAccess.team => team == null ? _onTheTeam(caller) : _guarded(team),
    DVAccess.nobody => false,
  };
}

Future<bool> _ask(String action, Object? caller, Object? resource) async {
  try {
    return await const DVAuthAuthorization()
        .canAction(caller, action, resource: resource);
  } on Object {
    return false;
  }
}

Future<bool> _guarded(Future<bool> Function() check) async {
  try {
    return await check();
  } on Object {
    return false;
  }
}

/// Whether [caller] is somebody who may open Studio: the `Studio.access`
/// policy, asked with the caller where it was written for that type and the
/// request's session otherwise, the choice Studio's own guard makes.
Future<bool> _onTheTeam(Object? caller) async {
  const DVAuthAuthorization authorization = DVAuthAuthorization();
  Object? asking = caller;
  if (asking == null || !authorization.acceptsCaller(dvStudioAccessAction, asking)) {
    asking = DVSessionPrincipal.current ?? caller;
  }
  if (asking == null) return false;
  return _ask(dvStudioAccessAction, asking, null);
}
