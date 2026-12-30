/// Data models published through the content workflow:
/// `@DVModel(workflow: true)`.
///
/// Pages, scenes and interface text are stored, versioned documents with one
/// workflow -- draft, review, schedule, publish -- and a data model's records
/// can be too. A model that says `workflow: true` keeps its versions in the
/// same table every kind does, `dartvel_content_versions`, under its own kind
/// (the model's name, `<module>.<Model>` for a module's), and its table holds
/// what the workflow published and nothing else: [DVContentWorkflow]'s
/// `onPublished` writes the record there, `onWithdrawn` takes it out (marked
/// deleted where the model deletes softly), exactly as a scene's publish
/// writes the scene store.
///
/// That is why a create, change or delete that skips the workflow is refused
/// (Studio's plain record save, the model data API): it would put content
/// live that nobody reviewed, and the next publish would overwrite it.
///
/// Who may do what is the workflow's own rule set. An application that
/// registered a policy for `<Model>.<action>` -- `Article.publish`,
/// `Article.review`, any [DVContentAction] -- is asked; otherwise anybody who
/// may open Studio may edit, review, schedule and publish, and nobody approves
/// a version they edited ([DVContentAction.reviewOwn] is granted only by a
/// policy), so a review is always a second pair of eyes.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;

import '../../dartvel.dart' show DVAuthAuthorization, DVQueues;
import '../auth/api_scopes.dart' show DVApiScopes;
import '../content/content_workflow.dart';
import '../data/record_history.dart';
import '../database/adapter.dart';
import '../database/records.dart';
import '../observability/observability.dart';
import '../schema/generated_schema.dart' show dvTenantColumn;
import 'studio_access.dart' show DVStudioGrants;
import 'studio_api.dart' show DVStudioModelSpec, dvStudioProblemsOf;

/// Whoever is moving a record through its workflow: a Studio team member,
/// by account id, with the application's user for its policies.
final class DVModelWorkflowActor {
  const DVModelWorkflowActor(this.id, {this.user, this.team = false});

  /// The account id the workflow records as author, approver, publisher.
  final String id;

  /// The application's user (or the session principal), handed to a policy
  /// the application registered for `<Model>.<action>`.
  final Object? user;

  /// Whether the actor may open Studio, which is the default rule's answer.
  final bool team;

  @override
  String toString() => id;
}

/// The workflow's rules for one model: the application's `<Model>.<action>`
/// policy where it registered one, the Studio team otherwise, and
/// `reviewOwn` for nobody unless a policy grants it.
final class _DVModelWorkflowRules extends DVAuthAuthorization {
  const _DVModelWorkflowRules(this.model);

  final String model;

  @override
  Future<bool> can<TUser, TResource>(
    TUser user,
    String action,
    TResource resource,
  ) async {
    final DVModelWorkflowActor? actor =
        user is DVModelWorkflowActor ? user : null;
    final String named = '$model.$action';
    const DVAuthAuthorization authorization = DVAuthAuthorization();
    if (authorization.registeredPolicies
        .contains(DVApiScopes.policyKeyOf(named))) {
      return authorization.canAction(actor?.user ?? actor?.id, named,
          resource: resource);
    }
    if (action == DVContentAction.reviewOwn) return false;
    return actor?.team ?? false;
  }
}

/// One action a person can take on a record, and why not when they cannot.
typedef DVModelWorkflowChoice = ({bool allowed, String? reason});

/// The workflows of every `workflow: true` data model a server serves.
class DVModelWorkflows {
  DVModelWorkflows({
    required this.database,
    required DVRecordTable Function(DVStudioModelSpec spec) table,
    DateTime Function()? clock,
  })  : _table = table,
        _clock = clock;

  /// Where the versions are kept: the application's database.
  final DVDatabaseAdapter database;

  /// The model's own table, resolved for the request (tenant, module mount).
  final DVRecordTable Function(DVStudioModelSpec spec) _table;
  final DateTime Function()? _clock;

  /// The queue a scheduled publish or withdrawal runs on.
  static const String queue = 'dartvel-model-workflow';

  final Map<String, Future<DVContentWorkflow<Map<String, Object?>>>> _workflows =
      <String, Future<DVContentWorkflow<Map<String, Object?>>>>{};
  final Map<String, Future<void>> _schemas = <String, Future<void>>{};

  /// [spec]'s workflow, its versions table made sure of.
  Future<DVContentWorkflow<Map<String, Object?>>> of(
      DVStudioModelSpec spec) async {
    if (!spec.workflow) {
      throw ArgumentError.value(spec.id, 'spec', 'has no workflow');
    }
    final DVContentWorkflow<Map<String, Object?>> workflow =
        await (_workflows[spec.id] ??= previewKey().then(
            (List<int> key) => _build(spec, key)));
    await (_schemas[spec.id] ??= workflow.ensureSchema());
    return workflow;
  }

  /// Where the key preview links are signed with is kept, when
  /// [previewKeyVariable] does not name one.
  static const String previewKeyTable = 'dartvel_preview_keys';

  /// The environment variable that may hold the preview key, at least 32
  /// characters. Without it a random key is made once and kept in the
  /// application's database, so every process that shares the database
  /// verifies the links any of them issued.
  static const String previewKeyVariable = 'DARTVEL_PREVIEW_KEY';

  Future<List<int>>? _previewKey;

  /// The key preview links are signed with.
  Future<List<int>> previewKey() => _previewKey ??= _readPreviewKey();

  Future<List<int>> _readPreviewKey() async {
    final String? configured = Platform.environment[previewKeyVariable];
    if (configured != null && configured.length >= 32) {
      return utf8.encode(configured);
    }
    final DVRecordAdapter records = DVRecordAdapter.over(database);
    await records.ensure(const DVRecordShape(
      collection: previewKeyTable,
      key: 'name',
      fields: <String, DVFieldType>{
        'name': DVFieldType.text,
        'value': DVFieldType.text,
      },
    ));
    Future<String?> stored() async => (await records.find(
          previewKeyTable,
          where: DVFilter.equals('name', 'model-workflow'),
        ))
            .firstOrNull?['value'] as String?;
    final String? kept = await stored();
    if (kept != null) return base64Url.decode(kept);
    final math.Random random = math.Random.secure();
    final List<int> made = <int>[
      for (int i = 0; i < 32; i++) random.nextInt(256),
    ];
    try {
      await records.insert(previewKeyTable, <String, Object?>{
        'name': 'model-workflow',
        'value': base64Url.encode(made),
      });
    } on Object {
      // Another process made one first: theirs is the key.
    }
    final String? settled = await stored();
    return settled == null ? made : base64Url.decode(settled);
  }

  DVContentWorkflow<Map<String, Object?>> _build(
          DVStudioModelSpec spec, List<int> previewKey) =>
      DVContentWorkflow<Map<String, Object?>>(
        kind: spec.id,
        encode: (Map<String, Object?> record) => record,
        decode: (Map<String, Object?> json) => Map<String, Object?>.of(json),
        documentId: (Map<String, Object?> record) => '${record[spec.key]}',
        actorId: (Object? user) => user is DVModelWorkflowActor
            ? user.id
            : '${user ?? 'studio'}',
        database: database,
        previewKey: previewKey,
        authorization: _DVModelWorkflowRules(spec.model),
        // At a scheduled slot the scheduler's authority is asked again: still
        // on the team, or the publish is refused and reported.
        findActor: (String id) async => DVModelWorkflowActor(
          id,
          team: id == 'studio' || await DVStudioGrants(database).isGranted(id),
        ),
        queue: queue,
        clock: _clock,
        // After commit, as a scene's: nothing reads a record the workflow
        // has not published.
        onPublished: (DVContentVersion<Map<String, Object?>> version) =>
            _putLive(spec, version),
        onWithdrawn: (DVContentVersion<Map<String, Object?>> version) =>
            _takeDown(spec, version),
        // A version lacking a field the model cannot do without could not
        // be read back as the model: its page would fail. It does not go
        // live, by a person or at its slot.
        publishable: (Map<String, Object?> document) async {
          final Map<String, String> problems = await dvStudioProblemsOf(
              spec, '${document[spec.key]}', <String, Object?>{...document});
          return problems.isEmpty ? null : problems.values.join(' ');
        },
      );

  Object _keyOf(DVStudioModelSpec spec,
          DVContentVersion<Map<String, Object?>> version) =>
      version.document[spec.key] ?? version.documentId;

  Future<void> _putLive(DVStudioModelSpec spec,
      DVContentVersion<Map<String, Object?>> version) async {
    final DVRecordTable table = _table(spec);
    final Object key = _keyOf(spec, version);
    final DVRecord? marked = await table.read(key, withDeleted: true);
    if (marked != null && marked.deletedAt != null) {
      await table.restore(key, actor: version.publishedBy);
    }
    await table.write(
      <String, Object?>{
        for (final MapEntry<String, Object?> entry in version.document.entries)
          if (entry.key != dvTenantColumn) entry.key: entry.value,
      },
      base: await table.read(key),
      actor: version.publishedBy,
    );
  }

  Future<void> _takeDown(DVStudioModelSpec spec,
      DVContentVersion<Map<String, Object?>> version) async {
    await _table(spec).delete(_keyOf(spec, version));
  }

  /// Whether [actor] may [action] on [record] under [spec]'s rules.
  Future<bool> may(DVStudioModelSpec spec, DVModelWorkflowActor actor,
          String action, Map<String, Object?> record) =>
      _DVModelWorkflowRules(spec.model).can(actor, action, record);

  /// What [actor] can do next with a record whose versions are [versions]
  /// (any order), by the workflow's states and its rules: `draft`,
  /// `submit`, `approve`, `schedule`, `publish`, `withdraw`.
  ///
  /// The workflow itself still decides every request; this is what the
  /// screen shows, so a refusal is explained before it is tried.
  Future<Map<String, DVModelWorkflowChoice>> choices(
    DVStudioModelSpec spec,
    DVModelWorkflowActor actor,
    List<DVContentVersion<Map<String, Object?>>> versions, {
    Map<String, Object?> record = const <String, Object?>{},
  }) async {
    final DVContentVersion<Map<String, Object?>>? open = openOf(versions);
    final DVContentVersion<Map<String, Object?>>? live = publishedOf(versions);
    final Map<String, Object?> document = open?.document ?? record;
    Future<DVModelWorkflowChoice> allowedIf(
      bool state,
      String notNow,
      String action,
    ) async {
      if (!state) return (allowed: false, reason: notNow);
      if (!await may(spec, actor, action, document)) {
        return (
          allowed: false,
          reason: 'You do not have the "$action" permission for '
              '${spec.model} records.',
        );
      }
      return (allowed: true, reason: null);
    }

    bool approvedNow(DVContentVersion<Map<String, Object?>> v) =>
        v.approval != null && !v.changedSinceApproval;
    final DVContentState? state = open?.state;
    Future<DVModelWorkflowChoice> reviewing(String verb) async {
      if (state != DVContentState.review) {
        return (
          allowed: false,
          reason: 'Only a version under review is $verb.',
        );
      }
      if (open!.editors.contains(actor.id) &&
          !await may(spec, actor, DVContentAction.reviewOwn, document)) {
        return (
          allowed: false,
          reason: 'You edited this version, and nobody reviews their own '
              'work: somebody else on the team reviews it.',
        );
      }
      return allowedIf(true, '', DVContentAction.review);
    }

    final DVModelWorkflowChoice approve = await reviewing('approved');
    final bool canEditOrReview = open != null &&
        (await may(spec, actor, DVContentAction.edit, document) ||
            await may(spec, actor, DVContentAction.review, document));
    return <String, DVModelWorkflowChoice>{
      'draft': await allowedIf(
        state != DVContentState.review,
        'Under review, so it is frozen: approve it or send it back first.',
        DVContentAction.edit,
      ),
      'submit': await allowedIf(
        state == DVContentState.draft || state == DVContentState.approved,
        state == DVContentState.review
            ? 'Already under review.'
            : state == DVContentState.scheduled
                ? 'Already approved and scheduled.'
                : 'Save a draft first; only a draft is submitted for review.',
        DVContentAction.edit,
      ),
      'approve': approve,
      'requestChanges': await reviewing('sent back'),
      'schedule': await allowedIf(
        state == DVContentState.approved && approvedNow(open!),
        state == DVContentState.scheduled
            ? 'Already scheduled. Publish now, or withdraw it.'
            : 'Only an approved version is scheduled.',
        DVContentAction.schedule,
      ),
      'publish': await allowedIf(
        (state == DVContentState.approved ||
                state == DVContentState.scheduled) &&
            approvedNow(open!),
        'Only an approved version is published: submit it for review first.',
        DVContentAction.publish,
      ),
      'cancelSchedule': await allowedIf(
        state == DVContentState.scheduled,
        'Only a scheduled version has a schedule to cancel.',
        DVContentAction.schedule,
      ),
      'withdraw': await allowedIf(
        open != null || live != null,
        'There is nothing open or published to withdraw.',
        open == null || state == DVContentState.scheduled
            ? DVContentAction.publish
            : DVContentAction.edit,
      ),
      'preview': spec.page == null
          ? (
              allowed: false,
              reason: 'No page shows a ${spec.model} record, so there is '
                  'nothing to preview it on.',
            )
          : open == null
              ? (
                  allowed: false,
                  reason: 'There is no draft to preview: what is published '
                      'is on the site.',
                )
              : canEditOrReview
                  ? (allowed: true, reason: null)
                  : (
                      allowed: false,
                      reason: 'Only somebody who may edit or review '
                          '${spec.model} records previews them.',
                    ),
    };
  }

  /// The version open for editing, review or scheduling, if any.
  static DVContentVersion<Map<String, Object?>>? openOf(
          List<DVContentVersion<Map<String, Object?>>> versions) =>
      versions
          .where((DVContentVersion<Map<String, Object?>> v) =>
              v.state == DVContentState.draft ||
              v.state == DVContentState.review ||
              v.state == DVContentState.approved ||
              v.state == DVContentState.scheduled)
          .firstOrNull;

  /// The published version, if any.
  static DVContentVersion<Map<String, Object?>>? publishedOf(
          List<DVContentVersion<Map<String, Object?>>> versions) =>
      versions
          .where((DVContentVersion<Map<String, Object?>> v) =>
              v.state == DVContentState.published)
          .firstOrNull;

  /// Dispatches every scheduled publish or withdrawal whose slot has come,
  /// among [specs], and runs it. Answers how many were dispatched.
  ///
  /// Safe to run from several processes: the workflow marks a schedule
  /// dispatched with a conditional write before its job is queued.
  Future<int> runDue(Iterable<DVStudioModelSpec> specs) async {
    int dispatched = 0;
    for (final DVStudioModelSpec spec in specs) {
      if (!spec.workflow) continue;
      final DVContentWorkflow<Map<String, Object?>> workflow = await of(spec);
      workflow.registerJobs(const DVQueues());
      dispatched += (await workflow.dispatchDue()).length;
    }
    if (dispatched > 0) {
      await const DVQueues().work(queue: queue, maxJobs: dispatched);
    }
    return dispatched;
  }

  /// Runs [runDue] every [every], for a server that serves a `workflow: true`
  /// model; null when none does.
  static Timer? start(
    Future<int> Function() runDue, {
    required bool any,
    Duration every = const Duration(seconds: 30),
  }) {
    if (!any) return null;
    bool busy = false;
    return Timer.periodic(every, (Timer _) async {
      if (busy) return;
      busy = true;
      try {
        await runDue();
      } catch (error) {
        DVObservability.logger.warn('Scheduled data model publish: $error');
      } finally {
        busy = false;
      }
    });
  }
}
