/// Studio's data, served under the admin mount.
///
/// The dashboard a web-server binary carried was a static manifest: it could
/// name a model and show none of its records, because the backend offered it
/// nothing to read. These are the endpoints the full Studio reads and writes
/// through -- a model's records, the page builder's documents, the grants --
/// and they are the admin's, so [DVAdminServer] answers them only for a
/// caller it would serve the dashboard to. Everybody else gets the same
/// nothing an unknown route gets.
///
/// A record goes through [DVRecordTable], the one write path the rest of the
/// runtime reads, so an edit in Studio is checked against the version it was
/// read at, lands in history and capture, and is scoped to the request's
/// tenant exactly as a model's own save is. A sensitive field is write-only
/// here, like a password field: its value is never sent, a value typed for
/// it is stored (sealed first when the field is encrypted), and an empty one
/// leaves what is stored alone.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:yaml/yaml.dart' show loadYaml;

import '../../dartvel.dart'
    show
        DVAuthAuthorization,
        DVCacheTags,
        DVJobEnvelope,
        DVJobPayload,
        DVLocalBillingProvider,
        DVBillingProvider,
        DVMemoryMailProvider,
        DVMemoryNotificationProvider,
        DVNotificationProvider,
        DVNotificationsService,
        DVQueues;
import '../annotations/model_access.dart';
import '../auth/auth.dart'
    show AuthUser, DVAccountDirectory, DVAccountLookup;
import '../auth/auth_endpoints.dart' show DVAuthEndpoints;
import '../auth/session_authentication.dart';
import '../crypto/field_cipher.dart' show DVFieldEncryption;
import '../data/change_capture.dart' show DVCapture;
import '../data/record_history.dart';
import '../database/adapter.dart';
import '../analytics/interactions_store.dart' show DVInteractionStore;
import '../database/records.dart';
import '../http/wintercg.dart';
import '../i18n/interface_text.dart';
import '../content/content_workflow.dart';
import 'model_workflow.dart';
import '../data/record_preview.dart';
import '../data/workflow_writes.dart';
import '../validation/validator.dart' show DVModelRules, dvModelRulesFor;
import '../validation/error_bag.dart' show DVErrorBag;
import '../modules/module_state.dart'
    show DVModuleDependencyException, DVModuleRequiredException, DVModuleSetting;
import '../modules/modules.dart'
    show DVModule, DVModuleData, DVModuleDataMode, DVModuleRegistry, dvModuleRegistry;
import '../schema/generated_schema.dart' show dvTenantColumn;
import '../sync/model_sync.dart' show DVModelSync;
import '../analytics/analytics.dart'
    show Analytics, AnalyticsEvent, AnalyticsProvider, LocalAnalyticsProvider;
import '../billing/dv_billing.dart' show DVBilling;
import '../tenancy/tenants.dart';
import '../backup/backup_runtime.dart';
import '../backup/backups.dart';
import 'studio_backups.dart';
import 'data_api_access.dart' show dvDataApiStudio;
import 'studio_forms.dart' show dvStudioFormsEndpoint;
import 'studio_access.dart';
import 'studio_document.dart' show dvStudioPolicyNames;
import 'studio_activity.dart';
import '../observability/observability.dart' show DVObservability;
import 'studio_model_schema.dart';
import 'studio_repository.dart';
import 'studio_platforms.dart';
import 'studio_redirects.dart';
import '../web/page_data.dart' show DVConfiguredRedirect, dvConfiguredRedirects;
import '../data/csv.dart' show dvParseCsv, dvSplitCsvRecords;
import 'studio_modules.dart';
import 'studio_media.dart';
import '../storage/adapters.dart' show DVFileStorageAdapter;
import '../dv.dart' show DVServerFileStorage;
import '../auth/first_run_owner.dart' show DVFirstRunOwner;
import '../config/platforms.dart' show dvWithPlatforms;
import '../web/document_slots.dart' show DVDocumentSlot;
import 'studio_source_files.dart';
import 'studio_site.dart';
import '../web/asset_source.dart';
import '../web/rendered_page_cache.dart';

/// One field of a model, as Studio edits it.
///
/// The same description whether the model was compiled from a `@DVModel`
/// or designed in Studio: the generator writes one of these for every field
/// it reads, Studio stores one for every field somebody adds, and the
/// checks a write goes through are read from here either way.
class DVStudioFieldSpec {
  const DVStudioFieldSpec({
    required this.name,
    required this.type,
    this.sensitive = false,
    this.encrypted = false,
    this.options,
    this.relation,
    this.unique = false,
    this.min,
    this.max,
    this.minLength,
    this.maxLength,
    this.pattern,
    this.sortOrder = false,
    this.hasDefault = false,
  });

  /// A field from [toJson]'s output.
  factory DVStudioFieldSpec.fromJson(Map<Object?, Object?> json) {
    num? number(Object? value) =>
        value is num ? value : num.tryParse('${value ?? ''}');
    int? whole(Object? value) => number(value)?.toInt();
    return DVStudioFieldSpec(
      name: '${json['name']}',
      type: '${json['type']}',
      sensitive: json['sensitive'] == true,
      encrypted: json['encrypted'] == true,
      options: json['options'] is List
          ? <String>[
              for (final Object? option in json['options']! as List) '$option',
            ]
          : null,
      relation: json['relation'] is String ? json['relation']! as String : null,
      unique: json['unique'] == true,
      min: number(json['min']),
      max: number(json['max']),
      minLength: whole(json['minLength']),
      maxLength: whole(json['maxLength']),
      pattern: json['pattern'] is String && '${json['pattern']}'.isNotEmpty
          ? json['pattern']! as String
          : null,
      sortOrder: json['sortOrder'] == true,
      hasDefault: json['hasDefault'] == true,
    );
  }

  /// Declared `@DVModel.sortOrder()`: the number the model's records are
  /// ordered by, lowest first. Studio's Data table lets a person drag the
  /// rows, or move one with the keyboard, to set it.
  final bool sortOrder;

  /// The model declares a default for this field, which a record without
  /// it reads back as. The generator says so for a compiled model; a
  /// field designed in Studio has none.
  final bool hasDefault;

  /// Neither nullable nor given a default: the model cannot read a record
  /// back without it, so no write may leave it out.
  bool get mandatory => !nullable && !hasDefault;

  final String name;

  /// The values an enum field can take, stored by name.
  final List<String>? options;

  /// The model, by the name Studio lists it under, that this field holds the
  /// key of: `userSlug` holding a `User`'s slug.
  final String? relation;

  /// No two records hold the same value here.
  final bool unique;

  /// The smallest and largest number the field takes.
  final num? min;
  final num? max;

  /// The shortest and longest text the field takes.
  final int? minLength;
  final int? maxLength;

  /// A regular expression the whole text has to match.
  final String? pattern;

  /// Whether the value is a list, set or map, kept as JSON.
  bool get isCollection {
    final String base = type.replaceAll('?', '').trim();
    return base.startsWith('List<') ||
        base.startsWith('Set<') ||
        base.startsWith('Map<') ||
        base == 'List' ||
        base == 'Map' ||
        base == 'Set';
  }

  /// The declared Dart type, with `?` when nullable.
  final String type;

  /// Whether the field may be left empty.
  bool get nullable => type.trim().endsWith('?');

  /// Write-only in Studio: never sent to it, and set from it only when a
  /// value is typed. An empty value leaves what is stored alone.
  final bool sensitive;

  /// Declared `@DVModel.sensitiveField(encrypted: true)`: sealed with
  /// [DVFieldEncryption] before it is stored, as the model's own save seals
  /// it, so a value written here reads back through the model.
  final bool encrypted;

  /// Whether the field carries a rule beyond its type.
  bool get hasRules =>
      unique ||
      min != null ||
      max != null ||
      minLength != null ||
      maxLength != null ||
      pattern != null;

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'type': type,
    if (sensitive) 'sensitive': true,
    if (encrypted) 'encrypted': true,
    'options': ?options,
    'relation': ?relation,
    if (unique) 'unique': true,
    'min': ?min,
    'max': ?max,
    'minLength': ?minLength,
    'maxLength': ?maxLength,
    'pattern': ?pattern,
    if (sortOrder) 'sortOrder': true,
    if (hasDefault) 'hasDefault': true,
  };
}

/// The fields [values] leaves empty that [spec]'s model cannot do without,
/// each with the words that say so.
///
/// Those are the [DVStudioFieldSpec.mandatory] ones: not nullable and given
/// no default, so the generated model cannot read a record without them
/// (the generator marks each field a compiled model gives a default; a
/// field designed in Studio has none). A sensitive
/// field is never sent to Studio and is not asked for. Empty text counts as
/// empty for every type but text itself: a blank date is no date.
///
/// With [fill], a missing boolean is set to false instead, as a new record's
/// unticked box.
Map<String, String> dvStudioMissingFields(
  DVStudioModelSpec spec,
  Map<String, Object?> values, {
  bool fill = false,
}) {
  final Map<String, String> missing = <String, String>{};
  for (final DVStudioFieldSpec field in spec.fields) {
    if (field.sensitive || !field.mandatory) continue;
    final String base = field.type.replaceAll('?', '').trim();
    final Object? value = values[field.name];
    final bool empty = value == null ||
        (base != 'String' && value is String && value.trim().isEmpty);
    if (!empty) continue;
    if (base == 'bool' && fill) {
      values[field.name] = 0;
      continue;
    }
    missing[field.name] = '${dvStudioFieldLabel(field.name)} cannot be empty.';
  }
  return missing;
}

/// Everything that keeps [document] from being a [spec] record that can be
/// read back and shown: the fields it lacks ([dvStudioMissingFields]) and
/// what the model's `@DVModel.validate` rules refuse, field by field.
Future<Map<String, String>> dvStudioProblemsOf(
  DVStudioModelSpec spec,
  String key,
  Map<String, Object?> document, {
  bool fill = false,
}) async {
  final Map<String, String> problems =
      dvStudioMissingFields(spec, document, fill: fill);
  final DVModelRules? rules = dvModelRulesFor(spec.id);
  if (rules != null) {
    final DVErrorBag errors =
        await rules.validate(<String, Object?>{...document, spec.key: key});
    for (final String field in errors.fields) {
      problems.putIfAbsent(field, () => errors.first(field)!);
    }
  }
  return problems;
}

/// An index a model asks its database for: one field or several, and
/// whether no two records may share the combination.
class DVStudioIndexSpec {
  const DVStudioIndexSpec({required this.fields, this.unique = false});

  factory DVStudioIndexSpec.fromJson(Map<Object?, Object?> json) =>
      DVStudioIndexSpec(
        fields: <String>[
          for (final Object? field in (json['fields'] as List?) ?? const <Object?>[])
            '$field',
        ],
        unique: json['unique'] == true,
      );

  final List<String> fields;
  final bool unique;

  Map<String, Object?> toJson() => <String, Object?>{
    'fields': fields,
    if (unique) 'unique': true,
  };
}

/// Where one model's records are, generated beside the model.
class DVStudioModelSpec {
  const DVStudioModelSpec({
    required this.model,
    required this.table,
    required this.key,
    required this.fields,
    this.tenantScoped = false,
    this.versioned = true,
    this.softDelete = false,
    this.offline,
    this.capture = false,
    this.workflow = false,
    this.page,
    this.status,
    this.module,
    this.data,
    this.indexes = const <DVStudioIndexSpec>[],
    this.access,
    this.origin = DVStudioModelOrigin.code,
    this.titleField,
  });

  /// The model's class name.
  final String model;

  /// The field a record of this model is called by where a person picks or
  /// hears one -- a relation's picker, a row read aloud: the model's
  /// `@DVModel.pageTitle()`, or else the field its page takes its title
  /// from. Null when it has no text field, and the record's key stands in.
  final String? titleField;

  /// The indexes the model asks its database for, beyond its key.
  final List<DVStudioIndexSpec> indexes;

  /// Who may do what to the model's records through its data API, or null
  /// for a model whose policies are written in code.
  final DVModelAccess? access;

  /// Where the model is defined: compiled from a `@DVModel`, or designed in
  /// Studio and stored beside the records it describes.
  final DVStudioModelOrigin origin;

  /// The mounted module the model belongs to, or null for the application's
  /// own. Studio names it `<module>.<Model>`, so a module's `Order` and the
  /// application's are two models rather than one.
  final String? module;

  /// Where a module's model resolves its table and database, which depends
  /// on how the module was mounted. Null for the application's own models.
  final DVModuleData? data;

  /// The name Studio lists and addresses the model by.
  String get id => module == null ? model : '$module.$model';

  /// The plain table name; the tenant's schema is resolved per request.
  final String table;

  /// The table this model's rows are actually in, for this request.
  ///
  /// Two different resolutions, and a caller that skips either writes rows
  /// where nobody reads them: a tenant whose separation is a schema keeps
  /// its rows in that schema, and a module's tables are named by the mount
  /// rather than by the model. Every server-side reader and writer of a
  /// spec's table goes through here so the two cannot drift apart -- Studio
  /// and the route that replays a device's offline writes read and write
  /// the same rows or one of them is silently alone.
  ///
  /// Throws [StateError] for a module mounted remotely: its deployment owns
  /// its data and this process has no table to name.
  String get resolvedTable =>
      data == null ? dvTenantTable(table) : data!.table(table);

  /// The database this model's rows are in, or [fallback] for the
  /// application's own models and for a module sharing the parent's data.
  ///
  /// Throws [StateError] for a module mounted remotely, and for one mounted
  /// with its own database before anything gave it one.
  DVDatabaseAdapter resolvedDatabase(DVDatabaseAdapter fallback) {
    final String? id = module;
    if (data == null || id == null) return fallback;
    return switch (dvModuleRegistry.maybeGet(id)?.dataMode) {
      DVModuleDataMode.databaseIsolated ||
      DVModuleDataMode.remote =>
        data!.database,
      _ => fallback,
    };
  }

  /// The field records are found by.
  final String key;
  final List<DVStudioFieldSpec> fields;
  final bool tenantScoped;
  final bool versioned;
  final bool softDelete;

  /// How a write this model made offline is resolved when it is replayed, or
  /// null when it declared no `offline:` at all.
  ///
  /// Null is what keeps the route that applies replayed writes from being an
  /// arbitrary-table write primitive: only the models that said so are in
  /// its registry, and a spec that defaulted to a strategy would put every
  /// model in it.
  ///
  /// Here rather than in a registry of its own because the backend cannot
  /// import models.g.dart -- that file imports Flutter -- and this spec
  /// already carries everything else a remote needs to resolve the table.
  final DVConflict? offline;

  /// Whether the data model declared `@DVModel(capture: true)`, so every
  /// write the server makes to it -- through Studio, through a device's
  /// replayed offline writes -- is recorded in the change capture log, as
  /// the model's own saves are.
  final bool capture;

  /// Whether the data model declared `@DVModel(workflow: true)`: its records
  /// are drafted, reviewed, scheduled and published through the content
  /// workflow, under the kind [id], and a create, change or delete that skips
  /// it -- Studio's plain record save, the model data API -- is refused.
  final bool workflow;

  /// The route of the page that shows one record, such as `/posts/:slug`,
  /// under the module's mount for a module's model: a generated model page,
  /// or the page whose `@DVPage(record: ...)` names this model. Each `:param`
  /// is one of the model's fields. A draft is previewed there. Null when no
  /// page shows the model's records.
  final String? page;

  /// The field that says where a record is in a review, what it holds while
  /// it waits, and the one-click actions that move it on
  /// (`@DVModel.statusField`), or null.
  final DVStudioStatusSpec? status;

  /// Everything a development server needs to serve this model's records
  /// without the generated code: [fromManifest] reads it back. The build
  /// writes the application's own models this way; a module's resolve their
  /// tables through a mount only a running backend has.
  Map<String, Object?> toManifest() => <String, Object?>{
    'model': model,
    'table': table,
    'key': key,
    'fields': <Object?>[
      for (final DVStudioFieldSpec field in fields) field.toJson(),
    ],
    'tenantScoped': tenantScoped,
    'versioned': versioned,
    'softDelete': softDelete,
    if (offline != null) 'offline': offline!.name,
    if (capture) 'capture': true,
    if (workflow) 'workflow': true,
    'page': ?page,
    if (status != null) 'status': status!.toJson(),
    if (indexes.isNotEmpty)
      'indexes': <Object?>[
        for (final DVStudioIndexSpec index in indexes) index.toJson(),
      ],
    if (access != null) 'access': access!.toJson(),
    if (origin != DVStudioModelOrigin.code) 'origin': origin.name,
    'titleField': ?titleField,
  };

  /// A spec from [toManifest]'s output.
  factory DVStudioModelSpec.fromManifest(Map<String, Object?> json) =>
      DVStudioModelSpec(
        model: '${json['model']}',
        table: '${json['table']}',
        key: '${json['key']}',
        tenantScoped: json['tenantScoped'] == true,
        versioned: json['versioned'] != false,
        softDelete: json['softDelete'] == true,
        capture: json['capture'] == true,
        workflow: json['workflow'] == true,
        page: json['page'] is String ? json['page']! as String : null,
        status: DVStudioStatusSpec.tryFromJson(json['status']),
        offline: json['offline'] == null
            ? null
            : DVConflict.byName('${json['offline']}'),
        fields: <DVStudioFieldSpec>[
          for (final Object? field in (json['fields'] as List?) ?? const <Object?>[])
            if (field is Map) DVStudioFieldSpec.fromJson(field),
        ],
        indexes: <DVStudioIndexSpec>[
          for (final Object? index in (json['indexes'] as List?) ?? const <Object?>[])
            if (index is Map) DVStudioIndexSpec.fromJson(index),
        ],
        access: json['access'] is Map
            ? DVModelAccess.fromJson(json['access']! as Map)
            : null,
        origin: json['origin'] == DVStudioModelOrigin.studio.name
            ? DVStudioModelOrigin.studio
            : DVStudioModelOrigin.code,
        titleField: json['titleField'] is String
            ? json['titleField']! as String
            : null,
      );

  /// This spec, with [origin] said.
  DVStudioModelSpec withOrigin(DVStudioModelOrigin origin) =>
      DVStudioModelSpec.fromManifest(<String, Object?>{
        ...toManifest(),
        'origin': origin.name,
      });

  Map<String, Object?> toJson() => <String, Object?>{
    'model': id,
    'module': ?module,
    'key': key,
    'table': table,
    'fields': <Object?>[
      for (final DVStudioFieldSpec field in fields) field.toJson(),
    ],
    'versioned': versioned,
    'softDelete': softDelete,
    'origin': origin.name,
    if (workflow) 'workflow': true,
    'page': ?page,
    if (status != null) 'status': status!.toJson(),
    if (indexes.isNotEmpty)
      'indexes': <Object?>[
        for (final DVStudioIndexSpec index in indexes) index.toJson(),
      ],
    if (access != null) 'access': access!.toJson(),
    'titleField': ?titleField,
  };
}

/// A data model's status field, as `@DVModel.statusField` declares it: the
/// [field], the value a record holds while it [waiting]s for someone, and the
/// one-click [actions], each a label and the value it sets, in order.
class DVStudioStatusSpec {
  const DVStudioStatusSpec({
    required this.field,
    required this.waiting,
    this.actions = const <String, String>{},
  });

  /// The spec from [toJson]'s output, or null for anything that is not one.
  static DVStudioStatusSpec? tryFromJson(Object? json) {
    if (json is! Map || json['field'] is! String || json['waiting'] is! String) {
      return null;
    }
    final Object? actions = json['actions'];
    return DVStudioStatusSpec(
      field: json['field']! as String,
      waiting: json['waiting']! as String,
      actions: <String, String>{
        if (actions is List)
          for (final Object? action in actions)
            if (action is Map && action['label'] is String && action['value'] is String)
              action['label']! as String: action['value']! as String,
      },
    );
  }

  final String field;
  final String waiting;
  final Map<String, String> actions;

  /// The actions as a list, so their order survives every JSON reader.
  Map<String, Object?> toJson() => <String, Object?>{
    'field': field,
    'waiting': waiting,
    'actions': <Object?>[
      for (final MapEntry<String, String> action in actions.entries)
        <String, Object?>{'label': action.key, 'value': action.value},
    ],
  };
}

/// Where a data model is defined.
enum DVStudioModelOrigin {
  /// A `@DVModel` in the project's source, compiled into this build.
  code,

  /// Designed in Studio and stored in the application's database, served
  /// without a rebuild.
  studio,
}

/// A refusal with a status and a code Studio can show.
class _StudioRefusal implements Exception {
  _StudioRefusal(this.status, this.code, this.message, {this.fields});

  final int status;
  final String code;
  final String message;

  /// What is wrong with each refused field, one sentence each, when the
  /// refusal is about values.
  final Map<String, String>? fields;
}

/// A new record key: twenty characters of secure random, lower case and
/// digits, so it reads in an address and sorts nowhere in particular.
String dvStudioNewKey() {
  final math.Random random = math.Random.secure();
  const String alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return String.fromCharCodes(<int>[
    for (int i = 0; i < 20; i++)
      alphabet.codeUnitAt(random.nextInt(alphabet.length)),
  ]);
}

/// The account id of the live session [request] carries, or null.
Future<String?> dvStudioSessionUserId(Request request) async {
  final DVSessionAuthenticationResult result =
      await DVSessionAuthentication.ofRequest(request);
  return result.refused ? null : result.principal?.userId;
}

/// The table page documents are kept in: the one `DVPageStore` writes.
const String dvStudioPagesTable = 'dartvel_pages';

/// A page as a record, keyed by its route: one shape for `DVPageStore`, the
/// Studio API and the published-pages reader, so the three cannot disagree
/// about the fields.
const DVRecordShape dvStudioPagesShape = DVRecordShape(
  collection: dvStudioPagesTable,
  key: 'route',
  fields: <String, DVFieldType>{
    'route': DVFieldType.text,
    'title': DVFieldType.text,
    'document': DVFieldType.text,
  },
);

/// The collection Studio's frontend and backend functions are kept in.
const String dvStudioFunctionsTable = 'dartvel_functions';

/// A stored function: its name, and the document the builder saved.
const DVRecordShape dvStudioFunctionsShape = DVRecordShape(
  collection: dvStudioFunctionsTable,
  key: 'name',
  fields: <String, DVFieldType>{
    'name': DVFieldType.text,
    'document': DVFieldType.text,
  },
);

/// The Studio API, for requests already decided to be the admin's and
/// allowed.
class DVStudioApi {
  DVStudioApi({
    this.models = const <DVStudioModelSpec>[],
    this.database,
    Future<String?> Function(Request request)? caller,
    DVAccountDirectory? accounts,
    List<String> Function()? queues,
    this.root,
    this.sourceRoot,
    List<Map<String, Object?>> Function()? compiledRoutes,
    String? structureRoot,
    DVGitHubTransport? gitHub,
    String? gitHubToken,
    DVModuleRegistry? modules,
    this.mount,
    this.apiBasePath = '/api',
    Object? Function()? compiledRedirects,
    DVInterfaceText? interfaceText,
    DVFileStorageAdapter? files,
    this.media = const DVStudioMediaLimits(),
    DateTime Function()? clock,
    Map<String, String>? environment,
  })  : _gitHub = gitHub,
        environment = environment ?? Platform.environment,
        _compiledRedirects = compiledRedirects ?? (() => null),
        _clock = clock,
        interfaceText = interfaceText ??
            DVInterfaceText(
              database: () => database,
              compiled: () => DVCompiledCatalogues.fromGraph(root),
            ),
        _files = files,
        _modules = modules ?? dvModuleRegistry,
        _gitHubToken = gitHubToken ?? Platform.environment[dvGitHubTokenVariable],
        _caller = caller ?? dvStudioSessionUserId,
        _compiledRoutes = compiledRoutes ?? (() => dvStudioGraphRoutes(root)),
        _structureRoot = structureRoot ??
            (root == null
                ? null
                : '$root${Platform.pathSeparator}$dvStudioStructureDirectory'),
        _accounts = accounts,
        _queues = queues ?? (() => const <String>['default']) {
    // A draft of a workflow model is previewed on its own page: the server's
    // request wrapper asks this API what a preview link names.
    if (database != null &&
        models.any((DVStudioModelSpec spec) => spec.workflow && spec.page != null)) {
      DVRecordPreview.install(_previewOf);
    }
  }

  final DVGitHubTransport? _gitHub;

  /// Studio's own mount, which no stored redirect may answer. Null where
  /// Studio has none (inside an application).
  final String? mount;

  /// Where the application's API answers, which no stored redirect may
  /// answer either.
  final String apiBasePath;

  /// The manifest's `redirects`: what `dartvel.redirects` compiled into
  /// the build, shown read-only beside the stored ones.
  final Object? Function() _compiledRedirects;

  /// The workflow's clock: when a schedule is due. The wall clock unless a
  /// test hands in another.
  final DateTime Function()? _clock;

  /// The interface text the Translations screen changes: the compiled
  /// catalogues in the graph under [root], and the changes in [database].
  final DVInterfaceText interfaceText;
  /// The store the Media screen lists and uploads into: `DV.FileStorage`'s
  /// unless a caller hands in another.
  final DVFileStorageAdapter? _files;

  /// What an upload to the Media screen may be.
  final DVStudioMediaLimits media;

  DVStudioMediaLibrary get _media => DVStudioMediaLibrary(
        records: DVRecordAdapter.over(_database),
        files: _files ?? const DVServerFileStorage().adapter,
        limits: media,
      );

  /// The modules the Modules screen lists and changes: the process-wide
  /// registry unless a caller hands in another.
  final DVModuleRegistry _modules;

  /// The server's GitHub token, never answered to anybody.
  final String? _gitHubToken;

  /// The queues the build declares, which Studio lists. Jobs are stored per
  /// queue, so there is nothing to enumerate them from but the build.
  final List<String> Function() _queues;

  /// The models compiled into this build.
  final List<DVStudioModelSpec> models;

  /// The directory Studio is served from, where the build writes the
  /// project graph and each page's captured structure. Null lists no
  /// compiled page.
  final String? root;

  /// The routes the application compiled: the project graph's by default.
  final List<Map<String, Object?>> Function() _compiledRoutes;

  /// Where each compiled page's captured structure is, one JSON file per
  /// route: the admin root's `structure` directory by default.
  final String? _structureRoot;

  /// The project's source tree, on a development server: a model designed in
  /// Studio can be written out to `lib/models` there. Null on a deployed
  /// server, which has no source to keep in step.
  final String? sourceRoot;

  /// The signed-in account making [Request], for the grants a caller may
  /// not revoke from under themselves without saying so.
  final Future<String?> Function(Request request) _caller;

  /// Where an account's address is found, so a grant can be made by address
  /// and listed by one. Null asks the auth endpoints' installed provider.
  final DVAccountDirectory? _accounts;

  /// The application's database. Null answers every data endpoint 503: a
  /// process with no database has no records, pages or grants to show.
  final DVDatabaseAdapter? database;

  static const Map<String, String> _headers = <String, String>{
    'content-type': 'application/json; charset=utf-8',
    // A proxy that kept one operator's records would serve them to the next
    // person who asked.
    'cache-control': 'no-store',
  };

  /// The answer to [request], whose path below the API is [rest] (no
  /// leading slash).
  Future<Response> respond(Request request, String rest) =>
      _noting(
        request,
        () => _respond(request, rest),
        path: _segmentsOf(rest),
      );

  Future<Response> _respond(Request request, String rest) =>
      _guard(() async {
        final String method = request.method.toUpperCase();
        if (method != 'GET' && method != 'HEAD') _requireCsrf(request);
        final List<String> segments = rest
            .split('/')
            .where((String s) => s.isNotEmpty)
            .map(Uri.decodeComponent)
            .toList(growable: false);
        if (segments.isEmpty) {
          throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
        }
        switch (segments.first) {
          case 'models':
            return await _models(request, method, segments.sublist(1));
          case 'pages':
            return await _pages(request, method);
          case 'site':
            return await _site(request, method, segments.sublist(1));
          case 'functions':
            return await _functions(request, method);
          case 'grants':
            if (segments.length == 1) return await _grantsAt(request, method);
          case 'queues':
            return await _queuesAt(method, segments.sublist(1));
          case 'cache':
            return await _cacheAt(method, segments.sublist(1));
          case 'outbox':
            if (segments.length == 1) return _outbox(method);
          case 'policies':
            if (segments.length == 1) return _policies(method);
          case 'entitlements':
            if (segments.length == 1) return _entitlements(method);
          case 'backups':
            return await _backupsAt(request, method, segments.sublist(1));
          case 'analytics':
            return await _analyticsAt(request, method, segments.sublist(1));
          case 'graph':
            if (segments.length == 1) return _graph(method);
          case 'me':
            if (segments.length == 1) return await _me(request, method);
          case 'preferences':
            if (segments.length == 2) {
              return await _preference(request, method, segments[1]);
            }
          case 'repository':
            return await _repositoryAt(request, method, segments.sublist(1));
          case 'platforms':
            return await _platformsAt(request, method, segments.sublist(1));
          case 'modules':
            return await _modulesAt(request, method, segments.sublist(1));
          case 'redirects':
            return await _redirectsAt(request, method, segments.sublist(1));
          case 'activity':
            return await _activityAt(request, method, segments.sublist(1));
          case 'translations':
            return await _translationsAt(request, method, segments.sublist(1));
          case 'media':
            return await _mediaAt(request, method, segments.sublist(1));
          case 'data-api':
            return await dvDataApiStudio(this, request, method, segments.sublist(1));
          case 'forms':
            final DVDatabaseAdapter? forms = database;
            if (segments.length == 1 && forms != null) {
              return await dvStudioFormsEndpoint(request, forms,
                  environment: environment);
            }
        }
        throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
      });

  /// The server's environment, where a captcha's secret is read from by the
  /// name the Forms screen saves.
  final Map<String, String> environment;

  /// The records of [spec], for a caller something else has already
  /// decided may reach them: the data API of the models designed in Studio.
  Future<Response> respondRecords(
    Request request,
    DVStudioModelSpec spec,
    List<String> rest, {
    String? method,
  }) =>
      _noting(
        request,
        () => _guard(
          () => _recordsOf(
            request,
            method ?? request.method.toUpperCase(),
            spec,
            rest,
          ),
        ),
        method: method,
        path: <String>['models', spec.id, 'records', ...rest],
      );

  /// One page of [spec]'s records, as Studio shows a record (sensitive
  /// fields left out), with how many [where] picks in all: the data API's paged
  /// list. The filter, order and paging are the database's.
  Future<({List<Map<String, Object?>> records, int total})> recordPage(
    DVStudioModelSpec spec, {
    DVFilter? where,
    DVFilter? after,
    List<DVSort> orderBy = const <DVSort>[],
    int? limit,
    int? offset,
  }) async {
    final DVRecordTable table = _table(spec);
    await prepare(spec, table);
    // [after] narrows the page to the records after a cursor; the total is
    // still the whole list's.
    final List<DVRecord> records = await table.select(
      where: after == null
          ? where
          : DVFilter.all(<DVFilter>[?where, after]),
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
    return (
      records: <Map<String, Object?>>[
        for (final DVRecord record in records) _recordJson(spec, record),
      ],
      total: await table.countWhere(where: where),
    );
  }

  /// [run]'s answer, with a refusal or a conflict answered as Studio shows
  /// one.
  Future<Response> _guard(Future<Response> Function() run) async {
    try {
      return await run();
    } on _StudioRefusal catch (refusal) {
      return _reply(<String, Object?>{
        'error': refusal.code,
        'message': refusal.message,
        'fields': ?refusal.fields,
      }, status: refusal.status);
    } on DVConflictError catch (conflict) {
      return _reply(<String, Object?>{
        'error': 'conflict',
        'message':
            'The record changed after it was read. Reload it and '
            'make the edit again.',
        'version': conflict.actualVersion,
      }, status: 409);
    }
  }

  Response _reply(Object? body, {int status = 200}) => Response(
    status,
    headers: Headers(_headers),
    body: Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
  );

  /// A write has to carry the CSRF header. A cross-site form cannot set a
  /// header, and the session cookie is what would otherwise authenticate it.
  void _requireCsrf(Request request) {
    final String? token = request.headers.get('x-dartvel-csrf-token');
    if (token == null || token.trim().length < 16) {
      throw _StudioRefusal(
        403,
        'csrf',
        'A Studio write has to carry the x-dartvel-csrf-token header.',
      );
    }
  }

  DVDatabaseAdapter get _database {
    final DVDatabaseAdapter? adapter = database;
    if (adapter == null) {
      throw _StudioRefusal(
        503,
        'no_database',
        'This process has no database, so there is nothing to show.',
      );
    }
    return adapter;
  }

  Future<Map<String, Object?>> _body(Request request) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(await request.body.text());
    } on FormatException {
      throw _StudioRefusal(400, 'bad_body', 'The body is not JSON.');
    }
    if (decoded is! Map) {
      throw _StudioRefusal(400, 'bad_body', 'The body is not a JSON object.');
    }
    return decoded.cast<String, Object?>();
  }

  // ---- models ------------------------------------------------------------

  /// Every data model: the ones compiled into this build, then the ones
  /// designed in Studio.
  ///
  /// A stored definition under a compiled model's name is not served: the
  /// compiled one is what the application's own code reads and writes, and
  /// two descriptions of one table would disagree the first time either
  /// changed.
  Future<List<DVStudioModelSpec>> allModels() async {
    final Set<String> compiled = <String>{
      for (final DVStudioModelSpec model in models) model.id,
    };
    return <DVStudioModelSpec>[
      ...models,
      for (final DVStudioModelSpec model in await storedModels())
        if (!compiled.contains(model.id)) model,
    ];
  }

  /// The models designed in Studio, from the application's database.
  Future<List<DVStudioModelSpec>> storedModels() async {
    final DVDatabaseAdapter? adapter = database;
    if (adapter == null) return const <DVStudioModelSpec>[];
    final DVRecordAdapter records = DVRecordAdapter.over(adapter);
    await records.ensure(dvStudioModelsShape);
    final List<Map<String, Object?>> rows = await records.find(
      dvStudioModelsTable,
      fields: const <String>['name', 'document'],
      orderBy: const <DVSort>[DVSort('name')],
    );
    final List<DVStudioModelSpec> stored = <DVStudioModelSpec>[];
    for (final Map<String, Object?> row in rows) {
      try {
        final Object? decoded = jsonDecode('${row['document']}');
        if (decoded is! Map) continue;
        stored.add(DVStudioModelSpec.fromManifest(<String, Object?>{
          ...decoded.cast<String, Object?>(),
          'model': '${row['name']}',
          'table': dvStudioTableFor('${row['name']}'),
          'origin': DVStudioModelOrigin.studio.name,
        }));
      } on FormatException {
        // A definition that no longer parses is left out rather than taking
        // every other model down with it.
      }
    }
    return stored;
  }

  /// The model Studio lists as [name], or a 404.
  Future<DVStudioModelSpec> _spec(String name) async {
    for (final DVStudioModelSpec model in await allModels()) {
      if (model.id == name) return model;
    }
    throw _StudioRefusal(
      404,
      'not_found',
      'No model named $name is declared.',
    );
  }

  Future<Response> _models(
    Request request,
    String method,
    List<String> path,
  ) async {
    if (path.isEmpty) {
      if (method != 'GET') _notAllowed();
      return _reply(<String, Object?>{
        'models': <Object?>[
          for (final DVStudioModelSpec model in await allModels())
            model.toJson(),
        ],
        // Whether a model designed here can also be written to the
        // project's source: only a development server has any.
        'sourceWritable': sourceRoot != null,
      });
    }
    if (path.length == 1) {
      switch (method) {
        case 'GET':
          return _reply((await _spec(path.first)).toJson());
        case 'PUT':
          return _saveDefinition(request, path.first);
        case 'DELETE':
          return _deleteDefinition(path.first);
      }
      _notAllowed();
    }
    if (path.length == 2 && path[1] == 'source') {
      if (method != 'POST') _notAllowed();
      return _writeSource(await _spec(path.first));
    }
    if (path.length >= 2 && path[1] == 'workflow' && path.length <= 3) {
      return _workflowAt(
          request, method, await _spec(path.first), path.sublist(2));
    }
    final DVStudioModelSpec spec = await _spec(path.first);
    if (path.length < 2 || path[1] != 'records' || path.length > 3) {
      throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
    }
    return _recordsOf(request, method, spec, path.sublist(2));
  }

  /// The records of [spec]: all of them with an empty [rest], one with its
  /// key, created, changed and deleted -- through the checks every write
  /// here goes through, whoever is making it.
  Future<Response> _recordsOf(
    Request request,
    String method,
    DVStudioModelSpec spec,
    List<String> rest,
  ) async {
    if (spec.workflow && method != 'GET' && method != 'HEAD') _refuseDirect(spec);
    final DVRecordTable table = _table(spec);
    await prepare(spec, table);
    if (rest.isEmpty) {
      if (method == 'GET') return _list(request, spec, table);
      if (method == 'POST') return _create(spec, table, await _body(request));
      _notAllowed();
    }
    if (rest.length == 1 && rest.first == 'delete' && method == 'POST') {
      return _deleteMany(spec, table, await _body(request));
    }
    if (rest.length == 1 && rest.first == 'update' && method == 'POST') {
      return _updateMany(spec, table, await _body(request));
    }
    if (rest.length == 1 && rest.first == 'export' && method == 'GET') {
      return _list(request, spec, table, export: true);
    }
    final String key = rest.first;
    switch (method) {
      case 'GET':
        final DVRecord? record = await table.read(key);
        if (record == null) _missing(spec, key);
        return _reply(_recordJson(spec, record));
      case 'PUT':
        return _update(spec, table, key, await _body(request));
      case 'DELETE':
        final DVRecord? current = await table.read(key);
        if (current == null) _missing(spec, key);
        final int? version = int.tryParse(
          request.url.queryParameters['version'] ?? '',
        );
        if (spec.versioned && version != current.version) {
          throw DVConflictError(
            table: spec.table,
            key: key,
            mine: const <String, Object?>{},
            theirs: current.values,
            base: null,
            expectedVersion: version,
            actualVersion: current.version,
          );
        }
        await table.delete(key, base: current);
        return _reply(<String, Object?>{'deleted': key});
    }
    _notAllowed();
  }


  /// The most records one page of a list carries.
  static const int maxRecordsPerPage = 500;

  /// A page of [spec]'s records, as a person works through a list of them:
  /// `q` searched for in every field that may be seen, `filter=field:value`
  /// or `filter=field.op:value` with op `ne`, `lt`, `gt`, `contains` or
  /// `in` (repeatable, all of them apply), `sort` and `order`, then
  /// `offset` and `limit`. The reply carries `total`, the count before
  /// paging.
  ///
  /// With none of them asked, every record, as Studio has always answered.
  ///
  /// Asked of the database as one query for the page and one for the count,
  /// through the record layer every engine answers: a list never reads the
  /// whole table to show fifty records. A number field compares and orders
  /// by its value, though a designed field is kept as text. A sensitive
  /// field is never matched, sorted or filtered by, so a list cannot be used
  /// to guess what one holds a letter at a time.
  ///
  /// With [export], the same list as a spreadsheet (CSV) to download: every
  /// page of it, or only the records named by `key` (repeatable), with the
  /// columns a person may see.
  Future<Response> _list(
    Request request,
    DVStudioModelSpec spec,
    DVRecordTable table, {
    bool export = false,
  }) async {
    final Map<String, List<String>> query = request.url.queryParametersAll;
    String? one(String name) => query[name]?.firstOrNull;
    final Map<String, DVStudioFieldSpec> visible = <String, DVStudioFieldSpec>{
      for (final DVStudioFieldSpec field in spec.fields)
        if (!field.sensitive) field.name: field,
    };
    DVStudioFieldSpec field(String name, String asked) {
      final DVStudioFieldSpec? found = visible[name];
      if (found != null) return found;
      throw _StudioRefusal(
        400,
        'bad_list',
        spec.fields.any((DVStudioFieldSpec f) => f.name == name)
            ? 'The field $name is kept private, so the list cannot be '
                  '$asked by it.'
            : '${spec.model} has no field named $name to be $asked by.',
      );
    }

    final String? sortName = one('sort');
    final DVStudioFieldSpec? sortField =
        sortName == null || sortName.isEmpty ? null : field(sortName, 'sorted');
    final String order = one('order') ?? 'asc';
    if (order != 'asc' && order != 'desc') {
      throw _StudioRefusal(
        400,
        'bad_list',
        'A list is sorted asc (A to Z) or desc (Z to A), not $order.',
      );
    }
    final List<DVFilter> filters = <DVFilter>[];
    for (final String raw in query['filter'] ?? const <String>[]) {
      final int colon = raw.indexOf(':');
      if (colon <= 0) {
        throw _StudioRefusal(
          400,
          'bad_list',
          'A filter is a field and a value, as field:value. "$raw" is not.',
        );
      }
      // `field:value` is "is"; `field.op:value` names another operator.
      final String left = raw.substring(0, colon);
      final int dot = left.indexOf('.');
      final String name = dot < 0 ? left : left.substring(0, dot);
      final String op = dot < 0 ? 'eq' : left.substring(dot + 1);
      filters.add(_listFilter(
        field(name, 'filtered'),
        op,
        raw.substring(colon + 1),
      ));
    }
    final int offset = math.max(0, int.tryParse(one('offset') ?? '') ?? 0);
    final int? askedLimit = int.tryParse(one('limit') ?? '');
    final int? limit = askedLimit == null
        ? null
        : askedLimit.clamp(1, maxRecordsPerPage);
    final String search = (one('q') ?? '').trim();
    if (search.isNotEmpty) {
      // Every field a person may see that holds words, and the key; a
      // number field when what was typed is a number.
      final num? number = num.tryParse(search);
      filters.add(DVFilter.any(<DVFilter>[
        if (!visible.containsKey(spec.key))
          DVFilter.text(spec.key, DVTextMatch.contains, search),
        for (final DVStudioFieldSpec f in visible.values)
          if (_holdsWords(f))
            DVFilter.text(f.name, DVTextMatch.contains, search)
          else if (number != null && _isNumber(f))
            DVFilter.compare(f.name, DVCompare.equal, number, numeric: true),
      ]));
    }
    final Set<String>? chosen = export && query['key'] != null
        ? query['key']!.toSet()
        : null;
    if (chosen != null) {
      filters.add(DVFilter.inList(spec.key, chosen.toList()));
    }
    final DVFilter? where = filters.isEmpty
        ? null
        : filters.length == 1
            ? filters.single
            : DVFilter.all(filters);
    final List<DVSort> orderBy = <DVSort>[
      if (sortField != null)
        // Empty last whichever way the list runs.
        DVSort(
          sortField.name,
          descending: order == 'desc',
          nullsFirst: false,
          numeric: _isNumber(sortField),
        ),
      // Then by key, so a page is the same page each time it is read.
      if (sortField?.name != spec.key) DVSort(spec.key),
    ];

    // One query for the page and one for the count, both answered by the
    // database: a list never reads the whole table to show fifty records.
    final List<DVRecord> matching = await table.select(
      where: where,
      orderBy: orderBy,
      limit: export ? null : limit,
      offset: export || offset == 0 ? null : offset,
    );

    // A value as a person reads it, for the spreadsheet.
    String text(DVStudioFieldSpec field, Object? value) {
      final Object? out = _out(field, value);
      if (out == null) return '';
      return out is String ? out : jsonEncode(out);
    }

    if (export) return _csv(spec, visible.values, matching, text);
    final int total = limit == null && offset == 0
        ? matching.length
        : await table.countWhere(where: where);
    return _reply(<String, Object?>{
      'records': <Object?>[
        for (final DVRecord record in matching) _recordJson(spec, record),
      ],
      'total': total,
      'offset': offset,
      'limit': limit ?? total,
    });
  }

  /// Whether [field] holds words a search can look inside: text, a date, a
  /// choice or a list. A number or a flag is matched another way, and a
  /// column the database types as a number has no text to search.
  static bool _holdsWords(DVStudioFieldSpec field) =>
      field.options != null ||
      field.isCollection ||
      const <String>{'String', 'DateTime'}.contains(_base(field.type));

  /// Whether [field] is a number, compared and ordered by its value.
  static bool _isNumber(DVStudioFieldSpec field) =>
      field.options == null &&
      !field.isCollection &&
      const <String>{'int', 'double', 'num'}.contains(_base(field.type));

  /// The condition a list filter on [field] asks for: [op] is `eq` (is),
  /// `ne` (is not), `lt` (less than), `gt` (more than), `contains` or
  /// `in` (is one of, comma separated). A number compares by its value; a
  /// flag takes yes or no; "is not" includes a record with no value.
  DVFilter _listFilter(DVStudioFieldSpec field, String op, String value) {
    Never refuse(String why) =>
        throw _StudioRefusal(400, 'bad_list', why);
    const Set<String> known = <String>{'eq', 'ne', 'lt', 'gt', 'contains', 'in'};
    if (!known.contains(op)) {
      refuse('$op is not a way to filter. Use is (field:value), ne, lt, gt, '
          'contains or in, as field.ne:value.');
    }
    final String name = field.name;
    DVFilter orEmpty(DVFilter filter) =>
        DVFilter.any(<DVFilter>[filter, DVFilter.isNull(name)]);
    if (_base(field.type) == 'bool' && field.options == null) {
      final bool? yes = switch (value.trim().toLowerCase()) {
        'true' || 'yes' || '1' => true,
        'false' || 'no' || '0' => false,
        _ => null,
      };
      if (yes == null || (op != 'eq' && op != 'ne')) {
        refuse('$name is yes or no: filter it as $name:true or $name:false.');
      }
      final bool wanted = op == 'eq' ? yes : !yes;
      // Kept as 1 or 0; a record from before the field was added has none,
      // which reads as no.
      return wanted
          ? DVFilter.inList(name, const <Object?>['1', 'true'])
          : orEmpty(DVFilter.inList(name, const <Object?>['0', 'false']));
    }
    if (_isNumber(field)) {
      num number(String text) =>
          num.tryParse(text.trim()) ??
          refuse('$name is a number; "$text" is not one.');
      return switch (op) {
        'eq' => DVFilter.compare(name, DVCompare.equal, number(value),
            numeric: true),
        'ne' => orEmpty(DVFilter.compare(name, DVCompare.notEqual,
            number(value), numeric: true)),
        'lt' => DVFilter.compare(name, DVCompare.less, number(value),
            numeric: true),
        'gt' => DVFilter.compare(name, DVCompare.greater, number(value),
            numeric: true),
        'in' => DVFilter.any(<DVFilter>[
            for (final String one in value.split(','))
              DVFilter.compare(name, DVCompare.equal, number(one),
                  numeric: true),
          ]),
        _ => refuse('$name is a number: use is, ne, lt, gt or in, not $op.'),
      };
    }
    return switch (op) {
      'eq' => DVFilter.equals(name, value),
      'ne' => orEmpty(DVFilter.compare(name, DVCompare.notEqual, value)),
      'lt' => DVFilter.compare(name, DVCompare.less, value),
      'gt' => DVFilter.compare(name, DVCompare.greater, value),
      'contains' => DVFilter.text(name, DVTextMatch.contains, value),
      _ => DVFilter.inList(name, <Object?>[
          for (final String one in value.split(',')) one.trim(),
        ]),
    };
  }

  /// [records] as a CSV file named after [spec]'s model, one column per
  /// field in [fields] in the model's order.
  ///
  /// A cell that a spreadsheet would read as a formula (it starts with `=`,
  /// `+`, `-`, `@`, a tab or a carriage return) is written with a `'` in
  /// front, so opening the file never runs what somebody typed into a
  /// record.
  Response _csv(
    DVStudioModelSpec spec,
    Iterable<DVStudioFieldSpec> fields,
    List<DVRecord> records,
    String Function(DVStudioFieldSpec field, Object? value) text,
  ) {
    String cell(String value) {
      String safe = value;
      if (safe.isNotEmpty && '=+-@\t\r'.contains(safe[0])) safe = "'$safe";
      final bool quote = safe.contains(RegExp(r'[",\r\n]'));
      return quote ? '"${safe.replaceAll('"', '""')}"' : safe;
    }

    final List<DVStudioFieldSpec> columns = fields.toList(growable: false);
    final StringBuffer out = StringBuffer()
      ..write(columns.map((DVStudioFieldSpec f) => cell(f.name)).join(','))
      ..write('\r\n');
    for (final DVRecord record in records) {
      out
        ..write(<String>[
          for (final DVStudioFieldSpec field in columns)
            cell(text(field, record.values[field.name])),
        ].join(','))
        ..write('\r\n');
    }
    final String name = spec.model.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return Response(
      200,
      headers: Headers(<String, String>{
        'content-type': 'text/csv; charset=utf-8',
        'content-disposition': 'attachment; filename="$name.csv"',
        'cache-control': 'no-store',
      }),
      body: Stream<List<int>>.value(utf8.encode(out.toString())),
    );
  }

  /// Sets the same values on several records of [spec] -- publish, move to
  /// another tier -- each through the checks one edit goes through: the
  /// version a person read it at, the field's own rules, a unique field
  /// still unique. A record that is gone or changed is reported for itself
  /// and the rest are written all the same.
  ///
  /// The key is never set in bulk (every record would get the same one),
  /// and neither is a private field (one password for fifty accounts is
  /// never what was meant). A value a field cannot hold is refused before
  /// any record is written.
  Future<Response> _updateMany(
    DVStudioModelSpec spec,
    DVRecordTable table,
    Map<String, Object?> body,
  ) async {
    final Object? asked = body['records'];
    final Object? rawValues = body['values'];
    if (asked is! List || asked.isEmpty || rawValues is! Map ||
        rawValues.isEmpty) {
      throw _StudioRefusal(
        400,
        'bad_body',
        'Name the records and the values to set, as '
            'records: [{key, version}] and values: {field: value}.',
      );
    }
    for (final Object? name in rawValues.keys) {
      final DVStudioFieldSpec? field = spec.fields
          .where((DVStudioFieldSpec f) => f.name == '$name')
          .firstOrNull;
      if ('$name' == spec.key) {
        throw _StudioRefusal(400, 'bad_values',
            'The ${spec.key} of a record is its own; it is not set on several at once.');
      }
      if (field != null && field.sensitive) {
        throw _StudioRefusal(400, 'bad_values',
            'The field $name is kept private, so it is not set on several records at once.');
      }
    }
    final Map<String, Object?> values = await _in(spec, rawValues);
    final List<String> updated = <String>[];
    final Map<String, String> failed = <String, String>{};
    for (final Object? entry in asked) {
      if (entry is! Map || entry['key'] == null) continue;
      final String key = '${entry['key']}';
      final int? version = entry['version'] is int
          ? entry['version']! as int
          : int.tryParse('${entry['version']}');
      final DVRecord? current = await table.read(key);
      if (current == null) {
        failed[key] = 'No ${spec.model} with ${spec.key} $key.';
        continue;
      }
      if (spec.versioned && version != current.version) {
        failed[key] =
            'It changed after the list was read. Reload and try again.';
        continue;
      }
      final Map<String, Object?> next = <String, Object?>{
        for (final MapEntry<String, Object?> value in current.values.entries)
          if (value.key != dvTenantColumn) value.key: value.value,
        ...values,
      };
      try {
        await _checkUnique(spec, table, key, next);
        await table.write(next, base: current);
        updated.add(key);
      } on DVConflictError {
        failed[key] =
            'It changed after the list was read. Reload and try again.';
      } on _StudioRefusal catch (refusal) {
        failed[key] = refusal.message;
      }
    }
    return _reply(<String, Object?>{'updated': updated, 'failed': failed});
  }

  /// Deletes several records of [spec], each checked as one delete is: the
  /// version a person read it at, on a versioned model. One that is gone or
  /// has changed is reported for itself, and the rest are deleted all the
  /// same, so a stale row among fifty does not keep forty-nine.
  Future<Response> _deleteMany(
    DVStudioModelSpec spec,
    DVRecordTable table,
    Map<String, Object?> body,
  ) async {
    final Object? asked = body['records'];
    if (asked is! List || asked.isEmpty) {
      throw _StudioRefusal(
        400,
        'bad_body',
        'Name the records to delete, as records: [{key, version}].',
      );
    }
    final List<String> deleted = <String>[];
    final Map<String, String> failed = <String, String>{};
    for (final Object? entry in asked) {
      if (entry is! Map || entry['key'] == null) continue;
      final String key = '${entry['key']}';
      final int? version = entry['version'] is int
          ? entry['version']! as int
          : int.tryParse('${entry['version']}');
      final DVRecord? current = await table.read(key);
      if (current == null) {
        failed[key] = 'No ${spec.model} with ${spec.key} $key.';
        continue;
      }
      if (spec.versioned && version != current.version) {
        failed[key] =
            'It changed after the list was read. Reload and try again.';
        continue;
      }
      try {
        await table.delete(key, base: current);
        deleted.add(key);
      } on DVConflictError {
        failed[key] =
            'It changed after the list was read. Reload and try again.';
      }
    }
    return _reply(<String, Object?>{'deleted': deleted, 'failed': failed});
  }

  // --- @DVModel(workflow: true) ---------------------------------------------

  /// A create, change or delete of a `workflow: true` model that skips the
  /// workflow, refused whoever sends it: Studio's plain save and the model
  /// data API both write through [_recordsOf].
  Never _refuseDirect(DVStudioModelSpec spec) => throw _StudioRefusal(
        403,
        'workflow',
        DVWorkflowWriteRefused.messageFor(spec.id),
      );

  DVModelWorkflows? _workflowsHeld;

  /// The workflows of this API's `workflow: true` models.
  DVModelWorkflows get _workflows => _workflowsHeld ??= DVModelWorkflows(
        database: _database,
        table: _table,
        clock: _clock,
      );

  /// Publishes or withdraws every scheduled record whose slot has come, and
  /// answers how many it dispatched. The server runs it on a timer
  /// ([startWorkflowSchedules]).
  Future<int> runWorkflowSchedules() async {
    if (database == null) return 0;
    return _workflows.runDue(await allModels());
  }

  /// Runs [runWorkflowSchedules] every [every] when a served model has the
  /// workflow; null otherwise.
  Timer? startWorkflowSchedules({Duration every = const Duration(seconds: 30)}) =>
      DVModelWorkflows.start(
        runWorkflowSchedules,
        any: database != null &&
            models.any((DVStudioModelSpec spec) => spec.workflow),
        every: every,
      );

  /// The signed-in team member, as the workflow records and asks about them.
  Future<DVModelWorkflowActor> _actor(Request request) async {
    final String? id = await _caller(request);
    final DVSessionAuthenticationResult session =
        await DVSessionAuthentication.ofRequest(request);
    final Object? user = session.refused
        ? null
        : (session.principal?.user ?? session.principal);
    // Only somebody Studio admitted reaches its API at all.
    return DVModelWorkflowActor(id ?? 'studio', user: user, team: true);
  }

  Map<String, Object?> _shown(
          DVStudioModelSpec spec, Map<String, Object?> values) =>
      <String, Object?>{
        for (final DVStudioFieldSpec field in spec.fields)
          if (!field.sensitive) field.name: _out(field, values[field.name]),
      };

  /// What a record holds for the workflow: its model's fields, as stored.
  static Map<String, Object?> _fieldsOf(
          DVStudioModelSpec spec, Map<String, Object?> values) =>
      <String, Object?>{
        for (final DVStudioFieldSpec field in spec.fields)
          if (values.containsKey(field.name)) field.name: values[field.name],
      };

  static List<DVContentVersion<Map<String, Object?>>> _newestFirst(
          List<DVContentVersion<Map<String, Object?>>> versions) =>
      <DVContentVersion<Map<String, Object?>>>[...versions]..sort(
          (DVContentVersion<Map<String, Object?>> a,
                  DVContentVersion<Map<String, Object?>> b) =>
              b.number.compareTo(a.number));

  /// Where a record is: the open version's state, else published, else
  /// `live` for a record published before its model had the workflow, else
  /// the last version's.
  static String _stateOf(
      List<DVContentVersion<Map<String, Object?>>> versions, bool live) {
    final DVContentVersion<Map<String, Object?>>? at =
        DVModelWorkflows.openOf(versions) ??
            DVModelWorkflows.publishedOf(versions);
    if (at != null) return at.state.name;
    if (live) return 'live';
    return versions.isEmpty ? 'live' : versions.first.state.name;
  }

  static String? _stamp(DateTime? at) => at?.toUtc().toIso8601String();

  Future<Response> _workflowAt(
    Request request,
    String method,
    DVStudioModelSpec spec,
    List<String> rest,
  ) async {
    if (!spec.workflow) {
      throw _StudioRefusal(404, 'not_found',
          '${spec.id} records are not published through a workflow.');
    }
    final DVRecordTable table = _table(spec);
    await prepare(spec, table);
    final DVContentWorkflow<Map<String, Object?>> workflow =
        await _workflows.of(spec);
    if (rest.isEmpty) {
      if (method == 'GET') {
        return _reply(<String, Object?>{
          'documents': await _workflowDocuments(spec, table, workflow),
        });
      }
      if (method == 'POST') {
        return _workflowAct(request, spec, table, workflow, null);
      }
      _notAllowed();
    }
    final String key = rest.single;
    if (method == 'GET') {
      final Map<String, Object?>? detail = await _workflowDetail(
          spec, table, workflow, key, await _actor(request));
      if (detail == null) _missing(spec, key);
      return _reply(detail);
    }
    if (method == 'POST') {
      return _workflowAct(request, spec, table, workflow, key);
    }
    _notAllowed();
  }

  /// Every record the workflow knows of, live or not yet: one row each.
  Future<List<Map<String, Object?>>> _workflowDocuments(
    DVStudioModelSpec spec,
    DVRecordTable table,
    DVContentWorkflow<Map<String, Object?>> workflow,
  ) async {
    final Map<String, DVRecord> live = <String, DVRecord>{
      for (final DVRecord record in await table.all()) '${record.key}': record,
    };
    final List<Map<String, Object?>> rows = await _workflowTable(workflow);
    final Set<String> keys = <String>{
      ...live.keys,
      for (final Map<String, Object?> row in rows) '${row['document_id']}',
    };
    final List<Map<String, Object?>> documents = <Map<String, Object?>>[];
    for (final String key in keys.toList()..sort()) {
      final List<DVContentVersion<Map<String, Object?>>> versions =
          _newestFirst(await workflow.versions(key));
      final DVRecord? record = live[key];
      final DVContentVersion<Map<String, Object?>>? latest =
          DVModelWorkflows.openOf(versions) ?? versions.firstOrNull;
      documents.add(<String, Object?>{
        'key': key,
        'state': _stateOf(versions, record != null),
        'live': record != null,
        'values': _shown(spec, latest?.document ?? record?.values ?? const <String, Object?>{}),
      });
    }
    return documents;
  }

  /// The document ids [workflow] has versions of.
  Future<List<Map<String, Object?>>> _workflowTable(
      DVContentWorkflow<Map<String, Object?>> workflow) async {
    final DVRecordAdapter records = DVRecordAdapter.over(_database);
    return records.find(
      DVContentWorkflow.table,
      fields: const <String>['document_id'],
      where: DVFilter.equals('kind', workflow.kind),
    );
  }

  Future<Map<String, Object?>?> _workflowDetail(
    DVStudioModelSpec spec,
    DVRecordTable table,
    DVContentWorkflow<Map<String, Object?>> workflow,
    String key,
    DVModelWorkflowActor actor,
  ) async {
    final List<DVContentVersion<Map<String, Object?>>> versions =
        _newestFirst(await workflow.versions(key));
    final DVRecord? record = await table.read(key);
    if (versions.isEmpty && record == null) return null;
    final DVContentVersion<Map<String, Object?>>? latest =
        DVModelWorkflows.openOf(versions) ?? versions.firstOrNull;
    final Map<String, DVModelWorkflowChoice> choices = await _workflows
        .choices(spec, actor, versions, record: record?.values ?? const <String, Object?>{});
    final List<DVContentTransition> moves = await workflow.history(key);
    // Who did what, by the address the accounts give each id, so the
    // history reads as people rather than account ids.
    final Set<String> ids = <String>{
      for (final DVContentVersion<Map<String, Object?>> v in versions) ...<String?>[
        v.author, ...v.editors, v.reviewer, v.approval?.approvedBy, v.scheduledBy, v.publishedBy,
      ].nonNulls,
      for (final DVContentTransition move in moves) ?move.actor,
    };
    final Map<String, String> people = <String, String>{
      for (final String id in ids)
        if (await _emailOf(_directory, id) case final String email) id: email,
    };
    return <String, Object?>{
      'key': key,
      'state': _stateOf(versions, record != null),
      'live': record != null,
      'liveVersion': record?.version,
      'values': _shown(
          spec, latest?.document ?? record?.values ?? const <String, Object?>{}),
      'versions': <Object?>[
        for (final DVContentVersion<Map<String, Object?>> v in versions)
          <String, Object?>{
            'id': v.id,
            'number': v.number,
            'revision': v.revision,
            'state': v.state.name,
            'author': v.author,
            'editors': v.editors.toList()..sort(),
            'reviewer': ?v.reviewer,
            'approvedBy': ?v.approval?.approvedBy,
            'approvedAt': ?_stamp(v.approval?.approvedAt),
            'changedSinceApproval': v.changedSinceApproval,
            'scheduledAt': ?_stamp(v.scheduledAt),
            'scheduledBy': ?v.scheduledBy,
            'publishedAt': ?_stamp(v.publishedAt),
            'publishedBy': ?v.publishedBy,
            'note': ?v.note,
            'values': _shown(spec, v.document),
          },
      ],
      'history': <Object?>[
        for (final DVContentTransition move in moves)
          <String, Object?>{
            'version': move.version,
            'from': ?move.from?.name,
            'to': move.to.name,
            'actor': ?move.actor,
            'at': _stamp(move.at),
          },
      ],
      'people': people,
      ...await _reviewOf(spec, versions, record, moves, actor),
      'actions': <String, Object?>{
        for (final MapEntry<String, DVModelWorkflowChoice> choice
            in choices.entries)
          choice.key: <String, Object?>{
            'allowed': choice.value.allowed,
            'reason': ?choice.value.reason,
          },
      },
    };
  }

  /// What a reviewer and an author read beside a record: the fields the open
  /// version changes from the published record, the note a reviewer left
  /// when they sent it back, and the team a review can be asked of.
  Future<Map<String, Object?>> _reviewOf(
    DVStudioModelSpec spec,
    List<DVContentVersion<Map<String, Object?>>> versions,
    DVRecord? record,
    List<DVContentTransition> moves,
    DVModelWorkflowActor actor,
  ) async {
    final DVContentVersion<Map<String, Object?>>? open =
        DVModelWorkflows.openOf(versions);
    final DVContentVersion<Map<String, Object?>>? published =
        DVModelWorkflows.publishedOf(versions);
    final Map<String, Object?>? base = published?.document ?? record?.values;
    final List<Object?> changes = <Object?>[];
    if (open != null) {
      final Map<String, Object?> before =
          _shown(spec, base ?? const <String, Object?>{});
      final Map<String, Object?> after = _shown(spec, open.document);
      for (final DVStudioFieldSpec field in spec.fields) {
        if (field.sensitive) continue;
        final Object? was = base == null ? null : before[field.name];
        final Object? now = after[field.name];
        if (base == null && now == null) continue;
        if (jsonEncode(was) == jsonEncode(now)) continue;
        changes.add(<String, Object?>{
          'field': field.name,
          'before': was,
          'after': now,
        });
      }
    }
    // The note stays on the version until it is submitted again; who left
    // it is the last person who sent the version back to draft.
    Map<String, Object?>? note;
    final String? text = open?.note;
    if (open != null && text != null && text.trim().isNotEmpty) {
      final String? by = moves
          .where((DVContentTransition m) =>
              m.versionId == open.id &&
              m.from == DVContentState.review &&
              m.to == DVContentState.draft)
          .lastOrNull
          ?.actor;
      note = <String, Object?>{
        'text': text,
        'by': ?by,
        if (by != null) 'byName': await _emailOf(_directory, by) ?? by,
      };
    }
    return <String, Object?>{
      'diff': changes,
      'diffAgainst': base == null ? 'nothing' : 'published',
      'note': note,
      'reviewers': <Object?>[
        for (final String id in await _team())
          if (id != actor.id)
            <String, Object?>{
              'id': id,
              if (await _emailOf(_directory, id) case final String email)
                'email': email,
            },
      ],
    };
  }

  /// The account ids of the Studio team on the current tenant, in the order
  /// they were let in.
  Future<List<String>> _team() async {
    if (database == null) return const <String>[];
    final String tenant = const DVTenants().currentTenant;
    final List<String> ids = <String>[];
    for (final DVStudioGrant grant in await DVStudioGrants(_database).list()) {
      if (grant.tenant == tenant && !ids.contains(grant.userId)) {
        ids.add(grant.userId);
      }
    }
    return ids;
  }

  /// The address [spec]'s page has for the record [document], or null when
  /// no page shows the model's records or a value its route needs is empty.
  String? _pageOf(DVStudioModelSpec spec, Map<String, Object?> document) {
    final String? route = spec.page;
    if (route == null) return null;
    final List<String> parts = <String>[];
    for (final String segment in route.split('/')) {
      if (segment.startsWith(':')) {
        final Object? value = document[segment.substring(1)];
        if (value == null || '$value'.isEmpty) return null;
        parts.add(Uri.encodeComponent('$value'));
      } else {
        parts.add(segment);
      }
    }
    final String own = parts.join('/');
    final String? module = spec.module;
    final String mount = module == null
        ? ''
        : (_modules.maybeGet(module)?.mountPath ?? '/');
    final String trimmed =
        mount.endsWith('/') ? mount.substring(0, mount.length - 1) : mount;
    final String path = '$trimmed${own.startsWith('/') ? own : '/$own'}';
    return path.isEmpty ? '/' : path;
  }

  /// The preview a link [token] names: the record its version is of, read
  /// as that version holds it. Null when the link does not verify, has
  /// expired, or names a version that is not open any more.
  Future<DVRecordPreview?> _previewOf(String token) async {
    if (database == null) return null;
    final int dot = token.indexOf('.');
    if (dot <= 0) return null;
    final Map<String, Object?> payload;
    try {
      payload = (jsonDecode(utf8.decode(base64Url
              .decode(base64Url.normalize(token.substring(0, dot))))) as Map)
          .cast<String, Object?>();
    } on Object {
      return null;
    }
    final DVStudioModelSpec? spec = (await allModels())
        .where((DVStudioModelSpec s) =>
            s.workflow && s.page != null && s.id == payload['k'])
        .firstOrNull;
    if (spec == null) return null;
    final DVContentWorkflow<Map<String, Object?>> workflow =
        await _workflows.of(spec);
    final String key = '${payload['d']}';
    final DVContentServed<Map<String, Object?>>? served =
        await workflow.resolve(key, preview: token);
    if (served == null || !served.isPreview) return null;
    final DateTime expires = DateTime.fromMillisecondsSinceEpoch(
        (payload['e'] as num?)?.toInt() ?? 0,
        isUtc: true);
    return DVRecordPreview(
      table: _table(spec).table,
      key: key,
      values: <String, Object?>{
        for (final MapEntry<String, Object?> entry in served.document.entries)
          if (entry.key != dvTenantColumn) entry.key: entry.value,
      },
      lifetime: expires.difference((_clock ?? DateTime.now)().toUtc()),
    );
  }

  /// One step of a record's workflow: `draft` (save a draft, opening one
  /// when none is open), `submit`, `approve`, `schedule` (with `at`),
  /// `publish`, `withdraw`. The workflow decides each, and its refusal is
  /// the answer.
  Future<Response> _workflowAct(
    Request request,
    DVStudioModelSpec spec,
    DVRecordTable table,
    DVContentWorkflow<Map<String, Object?>> workflow,
    String? named,
  ) async {
    final Map<String, Object?> body = await _body(request);
    final String action = '${body['action'] ?? ''}';
    final DVModelWorkflowActor actor = await _actor(request);
    String? key = named;
    bool created = false;
    try {
      if (action == 'draft') {
        final Map<String, Object?> values =
            await _in(spec, body['values'] ?? const <String, Object?>{});
        if (key == null) {
          final Object? typed = values[spec.key];
          if (typed == null || '$typed'.isEmpty) {
            final DVStudioFieldSpec? keyField = spec.fields
                .where((DVStudioFieldSpec f) => f.name == spec.key)
                .firstOrNull;
            if (keyField == null || _base(keyField.type) != 'String') {
              throw _StudioRefusal(
                  400, 'bad_values', 'A new ${spec.model} needs a ${spec.key}.');
            }
            values[spec.key] = dvStudioNewKey();
          }
          key = '${values[spec.key]}';
          if (await table.read(key, withDeleted: true) != null ||
              (await workflow.versions(key)).isNotEmpty) {
            throw _StudioRefusal(409, 'exists',
                'A ${spec.model} with ${spec.key} $key already exists.');
          }
        } else if (values.containsKey(spec.key) && '${values[spec.key]}' != key) {
          throw _StudioRefusal(400, 'bad_values',
              'The ${spec.key} of a record is not changed by an edit.');
        }
        final List<DVContentVersion<Map<String, Object?>>> versions =
            _newestFirst(await workflow.versions(key));
        final DVContentVersion<Map<String, Object?>>? open =
            DVModelWorkflows.openOf(versions);
        if (open != null) {
          final Map<String, Object?> edited = <String, Object?>{...open.document, ...values};
          await _checkComplete(spec, key, edited);
          await workflow.edit(open, edited, as: actor);
        } else {
          final DVRecord? record = await table.read(key, withDeleted: true);
          created = record == null && versions.isEmpty;
          final Map<String, Object?> document = <String, Object?>{
            ..._fieldsOf(spec, record?.values ?? versions.firstOrNull?.document ?? const <String, Object?>{}),
            ...values,
            spec.key: record?.values[spec.key] ?? values[spec.key] ?? key,
          };
          await _checkComplete(spec, key, document, fill: created);
          await workflow.draft(document, as: actor);
        }
      } else {
        if (key == null) {
          throw _StudioRefusal(400, 'bad_body',
              'Only a draft opens a new record; name the record to $action.');
        }
        final List<DVContentVersion<Map<String, Object?>>> versions =
            _newestFirst(await workflow.versions(key));
        final DVContentVersion<Map<String, Object?>>? open =
            DVModelWorkflows.openOf(versions);
        final DVContentVersion<Map<String, Object?>>? live =
            DVModelWorkflows.publishedOf(versions);
        Never nothing(String what) => throw _StudioRefusal(
            409, 'workflow_state', 'There is no version of $key to $what.');
        // Every step toward live holds the version to what its model cannot
        // do without, so one stored before that was asked cannot move on.
        Future<void> complete(DVContentVersion<Map<String, Object?>> version) =>
            _checkComplete(spec, key!, <String, Object?>{...version.document});
        switch (action) {
          case 'submit':
            final DVContentVersion<Map<String, Object?>> version =
                open ?? nothing('submit');
            await complete(version);
            final String reviewer = '${body['reviewer'] ?? ''}'.trim();
            if (reviewer.isNotEmpty) {
              if (reviewer == actor.id) {
                throw _StudioRefusal(400, 'bad_values',
                    'Ask somebody else on the team: nobody reviews their own work.');
              }
              if (!(await _team()).contains(reviewer)) {
                throw _StudioRefusal(400, 'bad_values',
                    '$reviewer is not on the Studio team, so they cannot review it.');
              }
            }
            await workflow.submit(version,
                to: reviewer.isEmpty ? 'studio' : reviewer, as: actor);
          case 'approve':
            final DVContentVersion<Map<String, Object?>> version =
                open ?? nothing('approve');
            await complete(version);
            await workflow.approve(version, as: actor);
          case 'requestChanges':
            final DVContentVersion<Map<String, Object?>> version =
                open ?? nothing('send back');
            final String note = '${body['note'] ?? ''}'.trim();
            if (note.isEmpty) {
              throw _StudioRefusal(400, 'bad_values',
                  'Say what should change, so the author knows what to do.');
            }
            final DVModelWorkflowChoice allowed = (await _workflows
                .choices(spec, actor, versions))['requestChanges']!;
            if (!allowed.allowed && version.state == DVContentState.review) {
              throw _StudioRefusal(403, 'refused', '${allowed.reason}');
            }
            await workflow.requestChanges(version, note: note, as: actor);
          case 'cancelSchedule':
            await workflow.cancelSchedule(open ?? nothing('cancel the schedule of'),
                as: actor);
          case 'preview':
            final DVContentVersion<Map<String, Object?>> version =
                open ?? nothing('preview');
            final String? page = _pageOf(spec, version.document);
            if (page == null) {
              throw _StudioRefusal(409, 'no_page',
                  'No page shows this ${spec.model} record, so there is nothing to preview it on.');
            }
            const Duration lasts = Duration(hours: 1);
            final String token =
                await workflow.previewToken(version, as: actor, expiresIn: lasts);
            _note?.object = '${spec.id}/$key';
            return _reply(<String, Object?>{
              ...(await _workflowDetail(spec, table, workflow, key, actor))!,
              'preview': <String, Object?>{
                'url': Uri(
                  path: page,
                  queryParameters: <String, String>{DVRecordPreview.parameter: token},
                ).toString(),
                'expiresAt': _stamp((_clock ?? DateTime.now)().toUtc().add(lasts)),
              },
            });
          case 'schedule':
            final DateTime? at = DateTime.tryParse('${body['at'] ?? ''}');
            if (at == null) {
              throw _StudioRefusal(400, 'bad_values',
                  'Schedule needs a date and time to publish at.');
            }
            final DVContentVersion<Map<String, Object?>> version =
                open ?? nothing('schedule');
            await complete(version);
            await workflow.schedule(version, at: at.toUtc(), as: actor);
          case 'publish':
            final DVContentVersion<Map<String, Object?>> version =
                open ?? nothing('publish');
            if (version.state == DVContentState.approved ||
                version.state == DVContentState.scheduled) {
              // The checks every write makes, before the workflow writes
              // the record live after it commits.
              await _checkComplete(spec, key, version.document);
              await _checkUnique(spec, table, key, version.document);
            }
            await workflow.publish(version, as: actor);
          case 'withdraw':
            await workflow.withdraw(open ?? live ?? nothing('withdraw'),
                as: actor);
          default:
            throw _StudioRefusal(400, 'bad_body',
                'action is one of draft, submit, approve, requestChanges, schedule, '
                'cancelSchedule, publish, withdraw, preview.');
        }
      }
    } on DVContentRefused catch (refused) {
      throw _StudioRefusal(403, 'refused',
          'You may not ${refused.action} this ${spec.model}: $refused');
    } on DVContentIncomplete catch (incomplete) {
      throw _StudioRefusal(400, 'bad_values', incomplete.reason);
    } on DVContentError catch (error) {
      throw _StudioRefusal(409, 'workflow_state', '$error');
    } on ArgumentError catch (error) {
      throw _StudioRefusal(400, 'bad_values', '${error.message}');
    }
    _note?.object = '${spec.id}/$key';
    return _reply(
      (await _workflowDetail(spec, table, workflow, key, actor))!,
      status: created ? 201 : 200,
    );
  }

  /// The tables, columns and indexes [spec] has been made sure of, per
  /// database, so a model is prepared once per process and again when its
  /// definition changes.
  static final Expando<Set<String>> _prepared = Expando<Set<String>>();

  /// Makes sure [spec]'s table has every column its fields name and every
  /// index it asks for.
  ///
  /// A model designed in Studio grows a field without a migration: the
  /// column is added the first time its records are touched. An index the
  /// database cannot make -- a unique one over values that already repeat,
  /// or an engine with no indexes to ask for -- is left to the check every
  /// write makes, so the rule holds either way.
  Future<void> prepare(DVStudioModelSpec spec, DVRecordTable table) async {
    final DVDatabaseAdapter adapter = _databaseFor(spec);
    final Set<String> done = _prepared[adapter] ??= <String>{};
    final String signature = jsonEncode(<Object?>[
      table.table,
      <String>[for (final DVStudioFieldSpec f in spec.fields) f.name],
      <Object?>[
        for (final ({String name, List<String> fields, bool unique}) index
            in dvStudioIndexesOf(spec))
          index.name,
      ],
    ]);
    await table.ensureSchema();
    if (done.contains(signature)) return;
    // Through the record layer, which knows how each engine adds a column
    // and asks for an index: a field added to a designed model gets its
    // column the first time its records are touched, with no migration.
    await DVRecordAdapter.over(adapter).ensure(
      DVRecordShape(
        collection: table.table,
        key: spec.key,
        fields: <String, DVFieldType>{
          for (final DVStudioFieldSpec field in spec.fields)
            field.name: DVFieldType.text,
        },
        indexes: <DVRecordIndex>[
          for (final ({String name, List<String> fields, bool unique}) index
              in dvStudioIndexesOf(spec))
            DVRecordIndex(index.fields, unique: index.unique),
        ],
      ),
    );
    done.add(signature);
  }

  /// Stores [name]'s definition, designed in Studio.
  Future<Response> _saveDefinition(Request request, String name) async {
    final Object? definition = (await _body(request))['definition'];
    if (definition is! Map) {
      throw _StudioRefusal(
        400,
        'bad_definition',
        'Send the model as {"definition": {...}}.',
      );
    }
    final DVStudioModelSpec spec = DVStudioModelSpec.fromManifest(
      <String, Object?>{
        ...definition.cast<String, Object?>(),
        'model': name,
        'table': dvStudioTableFor(name),
        'origin': DVStudioModelOrigin.studio.name,
      },
    );
    final List<DVStudioModelSpec> every = await allModels();
    final Map<String, DVStudioModelSpec> others = <String, DVStudioModelSpec>{
      for (final DVStudioModelSpec model in every)
        if (model.id != name) model.id: model,
    };
    final List<String> problems =
        dvStudioDefinitionProblems(spec, others: others);
    if (problems.isNotEmpty) {
      return _reply(<String, Object?>{
        'error': 'bad_definition',
        'message': problems.first,
        'problems': problems,
      }, status: 400);
    }
    final DVStudioModelSpec? compiled = models
        .where((DVStudioModelSpec m) => m.id == name)
        .firstOrNull;
    if (compiled != null) {
      // A compiled model is changed where it is written. On a development
      // server whose model file Studio wrote, that is here: the file is
      // written again and the next build compiles it.
      final File? file = _sourceFile(name);
      if (file == null || !_studioWritten(file)) {
        throw _StudioRefusal(
          409,
          'in_code',
          '$name is written in code, so it is changed there.',
        );
      }
      file.writeAsStringSync(dvStudioModelDartSource(spec));
      return _reply(<String, Object?>{
        ...spec.withOrigin(DVStudioModelOrigin.code).toJson(),
        'source': _relativeSource(name),
        'rebuild': true,
      });
    }
    final DVStudioModelSpec? existing = (await storedModels())
        .where((DVStudioModelSpec m) => m.id == name)
        .firstOrNull;
    if (existing != null && existing.key != spec.key) {
      final DVRecordTable table = _table(existing);
      await table.ensureSchema();
      if ((await table.all(withDeleted: true)).isNotEmpty) {
        throw _StudioRefusal(
          409,
          'key_change',
          '$name already has records found by ${existing.key}, so its key '
              'stays ${existing.key}.',
        );
      }
    }
    final DVRecordAdapter records = DVRecordAdapter.over(_database);
    await records.ensure(dvStudioModelsShape);
    await records.delete(
      dvStudioModelsTable,
      where: DVFilter.equals('name', name),
    );
    await records.insert(dvStudioModelsTable, <String, Object?>{
      'name': name,
      'document': jsonEncode(spec.toManifest()),
    });
    // Its table now, so the first record written through any path finds it.
    await prepare(spec, _table(spec));
    return _reply(spec.toJson(), status: existing == null ? 201 : 200);
  }

  /// Removes [name]'s definition. Its records stay where they are: defining
  /// the model again under the same name finds them.
  Future<Response> _deleteDefinition(String name) async {
    if (models.any((DVStudioModelSpec m) => m.id == name)) {
      throw _StudioRefusal(
        409,
        'in_code',
        '$name is written in code, so it is removed there.',
      );
    }
    final DVRecordAdapter records = DVRecordAdapter.over(_database);
    await records.ensure(dvStudioModelsShape);
    final int removed = await records.delete(
      dvStudioModelsTable,
      where: DVFilter.equals('name', name),
    );
    if (removed == 0) {
      throw _StudioRefusal(404, 'not_found', 'No model named $name is stored.');
    }
    return _reply(<String, Object?>{'deleted': name, 'recordsKept': true});
  }

  /// `lib/models/<name>.dart` in the source tree, or null without one.
  File? _sourceFile(String name) {
    final String? root = sourceRoot;
    if (root == null || name.contains('.')) return null;
    final String separator = Platform.pathSeparator;
    return File(
      '$root${separator}lib${separator}models$separator'
      '${dvStudioSnakeCase(name)}.dart',
    );
  }

  static String _relativeSource(String name) =>
      'lib/models/${dvStudioSnakeCase(name)}.dart';

  static bool _studioWritten(File file) {
    if (!file.existsSync()) return false;
    return file.readAsStringSync().startsWith(dvStudioModelSourceMarker);
  }

  /// Writes [spec] to the project's source as the `@DVModel` it compiles
  /// back from, so code and Studio describe one model.
  Future<Response> _writeSource(DVStudioModelSpec spec) async {
    final File? file = _sourceFile(spec.model);
    if (file == null || spec.module != null) {
      throw _StudioRefusal(
        404,
        'no_source',
        'This server has no source tree to write the model to. Run it with '
            'dartvel dev to keep a model in code as well.',
      );
    }
    if (file.existsSync() && !_studioWritten(file)) {
      throw _StudioRefusal(
        409,
        'hand_written',
        '${_relativeSource(spec.model)} was written by hand, so Studio '
            'leaves it alone.',
      );
    }
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(dvStudioModelDartSource(spec));
    return _reply(<String, Object?>{
      'model': spec.id,
      'source': _relativeSource(spec.model),
    });
  }

  // ---- site --------------------------------------------------------------

  /// Every route of the site, compiled and stored, and the structure the
  /// build captured for a compiled one.
  Future<Response> _site(
    Request request,
    String method,
    List<String> path,
  ) async {
    if (method != 'GET') _notAllowed();
    if (path.isEmpty) {
      return _reply(<String, Object?>{
        'pages': <Object?>[
          for (final DVStudioSitePage page
              in await sitePages(compiled: _compiledRoutes()))
            page.toJson(),
        ],
      });
    }
    if (path.length == 1 && path.first == 'structure') {
      final String route = request.url.queryParameters['route'] ?? '';
      final Object? tree = dvStudioPageContentIn(_structureRoot, route);
      if (tree == null) {
        throw _StudioRefusal(
          404,
          'no_structure',
          'The build captured no structure for $route.',
        );
      }
      return _reply(<String, Object?>{'route': route, 'structure': tree});
    }
    throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
  }

  Never _notAllowed() =>
      throw _StudioRefusal(405, 'method', 'That method is not answered here.');

  /// Every page this application answers: the routes a build compiled
  /// alongside the documents stored here, each marked for what it is.
  ///
  /// Public because a server needs it for something Studio's own API is not:
  /// writing the document a Studio page is served with, so that a printer, a
  /// reader with scripting off and the browser's find all name the site's
  /// pages without the app having booted. The same list, composed the same
  /// way, so the document and the API cannot disagree about what exists.
  Future<List<DVStudioSitePage>> sitePages({
    List<Map<String, Object?>>? compiled,
  }) async {
    final Map<String, String?> stored = <String, String?>{};
    final DVDatabaseAdapter? adapter = database;
    if (adapter != null) {
      final DVRecordAdapter records = DVRecordAdapter.over(adapter);
      await records.ensure(dvStudioPagesShape);
      for (final Map<String, Object?> row in await records.find(
        dvStudioPagesTable,
        fields: const <String>['route', 'title'],
      )) {
        stored['${row['route']}'] =
            row['title'] == null ? null : '${row['title']}';
      }
    }
    return dvStudioSitePages(
      compiled: compiled ?? _compiledRoutes(),
      stored: stored,
      hasStructure: (String path) => dvStudioHasStructure(_structureRoot, path),
    );
  }

  Never _missing(DVStudioModelSpec spec, String key) => throw _StudioRefusal(
    404,
    'not_found',
    'No ${spec.model} with ${spec.key} $key.',
  );

  DVRecordTable _table(DVStudioModelSpec spec) => DVRecordTable(
    // A module's table is the one its mount gave it: the model's own name
    // under a shared mount, the module's id before it under a
    // schema-isolated one.
    table: spec.resolvedTable,
    key: spec.key,
    columns: <String>[
      if (spec.tenantScoped) dvTenantColumn,
      for (final DVStudioFieldSpec field in spec.fields) field.name,
    ],
    sensitive: <String>{
      for (final DVStudioFieldSpec field in spec.fields)
        if (field.sensitive) field.name,
    },
    // A generated model declares every field column TEXT (its createTableSql),
    // and Studio reads and writes that same table.
    types: <String, String>{
      if (spec.tenantScoped) dvTenantColumn: 'TEXT',
      for (final DVStudioFieldSpec field in spec.fields) field.name: 'TEXT',
    },
    versioned: spec.versioned,
    softDelete: spec.softDelete,
    // An edit made here is a write to the data model, and a captured one is
    // recorded as its own saves are.
    capture: spec.capture ? DVCapture.configured : null,
    scope: spec.tenantScoped
        ? DVRecordScope(dvTenantColumn, const DVTenants().currentTenant)
        : null,
    database: _databaseFor(spec),
  );

  /// The application's database, or the module's own for a module mounted
  /// with one. A remote module has none here: its deployment owns its data.
  DVDatabaseAdapter _databaseFor(DVStudioModelSpec spec) {
    try {
      return spec.resolvedDatabase(_database);
    } on StateError catch (error) {
      throw _StudioRefusal(503, 'module_data', error.message);
    }
  }

  Map<String, Object?> _recordJson(DVStudioModelSpec spec, DVRecord record) =>
      <String, Object?>{
        'key': '${record.key}',
        'version': record.version,
        'values': <String, Object?>{
          for (final DVStudioFieldSpec field in spec.fields)
            if (!field.sensitive)
              field.name: _out(field, record.values[field.name]),
        },
      };

  Future<Response> _create(
    DVStudioModelSpec spec,
    DVRecordTable table,
    Map<String, Object?> body,
  ) async {
    final Map<String, Object?> values = await _in(spec, body['values']);
    Object? key = values[spec.key];
    if (key == null || '$key'.isEmpty) {
      final DVStudioFieldSpec? keyField = spec.fields
          .where((DVStudioFieldSpec f) => f.name == spec.key)
          .firstOrNull;
      // A text key nobody typed is made up, as a record in any content
      // system gets an id without being asked for one. Any other key is
      // the record's to say.
      if (keyField == null || _base(keyField.type) != 'String') {
        throw _StudioRefusal(
          400,
          'bad_values',
          'A new ${spec.model} needs a ${spec.key}.',
        );
      }
      key = values[spec.key] = dvStudioNewKey();
    }
    if (await table.read(key, withDeleted: true) != null) {
      throw _StudioRefusal(
        409,
        'exists',
        'A ${spec.model} with ${spec.key} $key already exists.',
      );
    }
    await _checkRequired(spec, values);
    await _checkUnique(spec, table, '$key', values);
    final DVWriteResult written = await table.write(values);
    _note?.object = '${spec.id}/$key';
    return _reply(_recordJson(spec, written.record), status: 201);
  }

  Future<Response> _update(
    DVStudioModelSpec spec,
    DVRecordTable table,
    String key,
    Map<String, Object?> body,
  ) async {
    final Map<String, Object?> values = await _in(spec, body['values']);
    if (values.containsKey(spec.key) && '${values[spec.key]}' != key) {
      throw _StudioRefusal(
        400,
        'bad_values',
        'The ${spec.key} of a stored record is not changed by an edit.',
      );
    }
    final DVRecord? current = await table.read(key);
    if (current == null) _missing(spec, key);
    final Object? version = body['version'];
    if (spec.versioned && version != current.version) {
      throw DVConflictError(
        table: spec.table,
        key: key,
        mine: values,
        theirs: current.values,
        base: null,
        expectedVersion: version is int ? version : null,
        actualVersion: current.version,
      );
    }
    final Map<String, Object?> next = <String, Object?>{
      for (final MapEntry<String, Object?> entry in current.values.entries)
        if (entry.key != dvTenantColumn) entry.key: entry.value,
      ...values,
    };
    await _checkUnique(spec, table, key, next);
    final DVWriteResult written = await table.write(next, base: current);
    _note?.changes = _changesBetween(spec, current.values, written.record.values);
    return _reply(_recordJson(spec, written.record));
  }

  /// What Studio sent, checked against the model and stored the way the
  /// generated model stores it.
  Future<Map<String, Object?>> _in(DVStudioModelSpec spec, Object? values) async {
    if (values is! Map) {
      throw _StudioRefusal(400, 'bad_values', 'values has to be an object.');
    }
    final Map<String, Object?> stored = <String, Object?>{};
    for (final MapEntry<Object?, Object?> entry in values.entries) {
      final String name = '${entry.key}';
      final DVStudioFieldSpec? field = spec.fields
          .where((DVStudioFieldSpec f) => f.name == name)
          .firstOrNull;
      if (field == null) {
        throw _StudioRefusal(
          400,
          'bad_values',
          '${spec.model} has no field named $name.',
        );
      }
      if (field.sensitive) {
        // Write-only, like a password field: Studio never had the value, so
        // an empty one is "leave it as it is", not "clear it".
        final Object? value = entry.value;
        if (value == null || (value is String && value.isEmpty)) continue;
      }
      stored[name] = _stored(field, entry.value);
      final String? broken = dvStudioValueProblem(field, stored[name]);
      if (broken != null) throw _StudioRefusal(400, 'bad_values', broken);
      if (field.encrypted && stored[name] != null) {
        stored[name] =
            DVFieldEncryption.encrypt(spec.model, name, '${stored[name]}');
      }
      if (field.relation != null && stored[name] != null) {
        await _checkRelation(spec, field, stored[name]!);
      }
    }
    return stored;
  }

  /// Refuses [document] when it lacks a field the model cannot do without
  /// or breaks a rule the model declares with `@DVModel.validate(...)`, in
  /// the model's own words, every field at once ([dvStudioProblemsOf]). A
  /// workflow model's records reach the table only through the workflow, so
  /// every version is held to this at each step, and a record that could
  /// never be read back -- whose public page would fail -- is never kept or
  /// put live.
  Future<void> _checkComplete(
    DVStudioModelSpec spec,
    String key,
    Map<String, Object?> document, {
    bool fill = false,
  }) async {
    final Map<String, String> problems =
        await dvStudioProblemsOf(spec, key, document, fill: fill);
    if (problems.isEmpty) return;
    throw _StudioRefusal(
      400,
      'bad_values',
      problems.values.join(' '),
      fields: problems,
    );
  }

  /// Refuses a new record that leaves out a field its model cannot do
  /// without ([dvStudioMissingFields]); a missing boolean is stored false.
  Future<void> _checkRequired(
    DVStudioModelSpec spec,
    Map<String, Object?> values,
  ) async {
    final Map<String, String> missing =
        dvStudioMissingFields(spec, values, fill: true);
    if (missing.isEmpty) return;
    throw _StudioRefusal(
      400,
      'bad_values',
      missing.values.join(' '),
      fields: missing,
    );
  }

  /// Refuses a write that would give two records the same value in a field,
  /// or combination of fields, [spec] says no two may share.
  Future<void> _checkUnique(
    DVStudioModelSpec spec,
    DVRecordTable table,
    String key,
    Map<String, Object?> values,
  ) async {
    final List<List<String>> groups = <List<String>>[
      for (final ({String name, List<String> fields, bool unique}) index
          in dvStudioIndexesOf(spec))
        if (index.unique) index.fields,
    ];
    if (groups.isEmpty) return;
    final List<DVRecord> records = await table.all(withDeleted: true);
    for (final List<String> fields in groups) {
      if (fields.any((String f) => values[f] == null)) continue;
      String of(Map<String, Object?> v) =>
          jsonEncode(<String>[for (final String f in fields) '${v[f]}']);
      final String mine = of(values);
      for (final DVRecord record in records) {
        if ('${record.key}' == key) continue;
        if (of(record.values) == mine) {
          throw _StudioRefusal(
            409,
            'not_unique',
            'Another ${spec.model} already has '
                '${fields.map((String f) => '$f ${values[f]}').join(' and ')}.',
          );
        }
      }
    }
  }

  /// Refuses a key no record of the related model has: a reference to
  /// nothing saves, and then every page that follows it breaks.
  Future<void> _checkRelation(
    DVStudioModelSpec spec,
    DVStudioFieldSpec field,
    Object key,
  ) async {
    final String relation = field.relation!;
    final List<DVStudioModelSpec> models = await allModels();
    final DVStudioModelSpec? related = models
            .where((DVStudioModelSpec m) =>
                spec.module != null && m.id == '${spec.module}.$relation')
            .firstOrNull ??
        models.where((DVStudioModelSpec m) => m.id == relation).firstOrNull;
    // A relation to a model Studio does not know is shown and not checked.
    if (related == null) return;
    final DVRecordTable table = _table(related);
    await table.ensureSchema();
    if (await table.read(key) == null) {
      throw _StudioRefusal(
        400,
        'bad_relation',
        '${dvStudioFieldLabel(field.name)} has to be the ${related.key} of a ${related.model}, '
            'and no ${related.model} has ${related.key} $key.',
      );
    }
  }

  static String _base(String type) => type.replaceAll('?', '').trim();

  Object? _stored(DVStudioFieldSpec field, Object? value) {
    // A refusal of one value says so under that field too.
    Never refuse(String message) => throw _StudioRefusal(
      400,
      'bad_values',
      message,
      fields: <String, String>{field.name: message},
    );
    // A blank date or number is no value, not a wrong one.
    if (value is String &&
        value.trim().isEmpty &&
        _base(field.type) != 'String' &&
        !field.isCollection) {
      value = null;
    }
    if (value == null) {
      if (!field.type.endsWith('?')) refuse('${dvStudioFieldLabel(field.name)} cannot be empty.');
      return null;
    }
    Never wrong() => refuse('${dvStudioFieldLabel(field.name)} has to be a ${_base(field.type)}.');
    final List<String>? options = field.options;
    if (options != null) {
      if (options.contains('$value')) return '$value';
      refuse('${dvStudioFieldLabel(field.name)} has to be one of ${options.join(', ')}.');
    }
    if (field.isCollection) {
      Object? decoded = value;
      if (value is String) {
        try {
          decoded = jsonDecode(value);
        } on FormatException {
          refuse('${dvStudioFieldLabel(field.name)} is not valid JSON.');
        }
      }
      final bool map = _base(field.type).startsWith('Map');
      if (map ? decoded is! Map : decoded is! List) wrong();
      return jsonEncode(decoded);
    }
    switch (_base(field.type)) {
      case 'String':
        return '$value';
      case 'int':
        if (value is num && value == value.toInt()) return value.toInt();
        return int.tryParse('$value') ?? wrong();
      case 'double':
      case 'num':
        if (value is num) return value;
        return num.tryParse('$value') ?? wrong();
      case 'bool':
        if (value is bool) return value ? 1 : 0;
        wrong();
      case 'DateTime':
        final DateTime? parsed = DateTime.tryParse('$value');
        return parsed?.toIso8601String() ?? wrong();
    }
    return value;
  }

  /// A stored value, as the field's type. Columns have TEXT affinity, so a
  /// number or a flag can come back as a string.
  Object? _out(DVStudioFieldSpec field, Object? value) {
    if (value == null) return null;
    if (field.isCollection) {
      if (value is List || value is Map) return value;
      try {
        return jsonDecode('$value');
      } on FormatException {
        return '$value';
      }
    }
    switch (_base(field.type)) {
      case 'int':
        return value is num ? value.toInt() : int.tryParse('$value') ?? value;
      case 'double':
      case 'num':
        return value is num ? value : num.tryParse('$value') ?? value;
      case 'bool':
        return value == true || value == 1 || value == '1' || value == 'true';
      case 'String':
      case 'DateTime':
        return '$value';
    }
    return value is num || value is bool || value is String ? value : '$value';
  }

  // ---- pages -------------------------------------------------------------

  /// The project's GitHub repository: `GET repository` names it and lists
  /// what would change, `PUT repository` names it, `POST repository/sync`
  /// sends the changes as a pull request or a push. See studio_repository.
  Future<Response> _repositoryAt(
    Request request,
    String method,
    List<String> rest,
  ) async {
    final DVDatabaseAdapter? adapter = database;
    if (adapter == null) {
      throw _StudioRefusal(409, 'no_database',
          'This server has no database to keep the repository\'s name in.');
    }
    final DVStudioRepository repository = DVStudioRepository(
      database: adapter,
      storedModels: storedModels,
      token: _gitHubToken,
      transport: _gitHub,
    );
    try {
      if (rest.isEmpty && method == 'GET') {
        final ({String repository, String base})? settings =
            await repository.settings();
        final bool token = (_gitHubToken ?? '').isNotEmpty;
        List<DVStudioFileChange> changes = const <DVStudioFileChange>[];
        String? problem;
        if (settings != null && token) {
          try {
            changes = await repository.changes();
          } on DVStudioRepositoryRefusal catch (refusal) {
            problem = refusal.message;
          } on Object {
            problem = 'GitHub could not be reached.';
          }
        }
        return _reply(<String, Object?>{
          'connected': settings != null,
          'repository': settings?.repository,
          'base': settings?.base,
          'token': token,
          'tokenHelp': 'Studio sends with the server\'s GitHub token, from '
              '$dvGitHubTokenVariable in its environment, and never stores one.',
          'changes': <Object?>[for (final DVStudioFileChange c in changes) c.toJson()],
          'problem': ?problem,
        });
      }
      if (rest.isEmpty && method == 'PUT') {
        final Map<String, Object?> body = await _body(request);
        await repository.connect(
          '${body['repository'] ?? ''}'.trim(),
          '${body['base'] ?? 'main'}'.trim(),
        );
        return _reply(<String, Object?>{'connected': true});
      }
      if (rest.length == 1 && rest.first == 'sync' && method == 'POST') {
        final Map<String, Object?> body = await _body(request);
        return _reply(await repository.sync(
          pullRequest: body['mode'] != 'push',
          message: body['message'] is String ? body['message']! as String : null,
        ));
      }
    } on DVStudioRepositoryRefusal catch (refusal) {
      throw _StudioRefusal(refusal.status, refusal.code, refusal.message);
    }
    _notAllowed();
  }

  /// The project's studio/ files, on a development server; none on a
  /// deployed one.
  DVStudioSourceFiles? get _sourceFiles {
    final String? root = sourceRoot;
    return root == null
        ? null
        : DVStudioSourceFiles(root, DVRecordAdapter.over(_database));
  }

  /// A write refused because code changed the file: what is in the file,
  /// for Studio to show beside its own.
  Response _conflict(DVStudioSourceConflict conflict) => _reply(
        <String, Object?>{
          'error': 'changed_in_code',
          'message': '${conflict.path} was changed in code since Studio '
              'last saved it. Keep the version in code, or save Studio\'s '
              'over it.',
          'path': conflict.path,
          'inCode': conflict.inCode,
        },
        status: 409,
      );

  Future<Response> _pages(Request request, String method) async {
    // Records, not SQL: the same collection DVPageStore writes, on whatever
    // engine the server was given.
    final DVRecordAdapter records = DVRecordAdapter.over(_database);
    await records.ensure(dvStudioPagesShape);
    final DVStudioSourceFiles? sources = _sourceFiles;
    switch (method) {
      case 'GET':
        // What code changed in the project's studio/ files comes into
        // Studio first, so both show the same pages.
        if (sources != null) {
          for (final MapEntry<String, Map<String, Object?>?> changed
              in (await sources.changedInCode()).entries) {
            dvPurgeRenderedPages();
            await records.delete(dvStudioPagesTable,
                where: DVFilter.equals('route', changed.key));
            final Map<String, Object?>? document = changed.value;
            if (document == null) continue;
            await records.insert(dvStudioPagesTable, <String, Object?>{
              'route': changed.key,
              'title': document['title'],
              'document': jsonEncode(document),
            });
          }
        }
        final List<Map<String, Object?>> rows = await records.find(
          dvStudioPagesTable,
          fields: const <String>['route', 'title', 'document'],
        );
        final List<Map<String, Object?>> pages =
            <Map<String, Object?>>[
              for (final Map<String, Object?> row in rows)
                <String, Object?>{
                  'route': '${row['route']}',
                  'title': row['title'] == null ? null : '${row['title']}',
                  'document': jsonDecode('${row['document']}'),
                },
            ]..sort(
              (Map<String, Object?> a, Map<String, Object?> b) =>
                  '${a['route']}'.compareTo('${b['route']}'),
            );
        return _reply(<String, Object?>{'pages': pages});
      case 'PUT':
        final Map<String, Object?> body = await _body(request);
        final Object? document = body['document'];
        if (document is! Map || document['route'] is! String) {
          throw _StudioRefusal(
            400,
            'bad_document',
            'document has to name its route.',
          );
        }
        final String route = document['route']! as String;
        if (!route.startsWith('/')) {
          throw _StudioRefusal(
            400,
            'bad_document',
            'A page route begins with "/".',
          );
        }
        // The project's file first: when code changed it, nothing is
        // stored, and Studio shows both.
        try {
          await sources?.write(route, document, force: body['force'] == true);
        } on DVStudioSourceConflict catch (conflict) {
          return _conflict(conflict);
        }
        await records.delete(dvStudioPagesTable,
            where: DVFilter.equals('route', route));
        await records.insert(dvStudioPagesTable, <String, Object?>{
          'route': route,
          'title': document['title'],
          'document': jsonEncode(document),
        });
        _note?.object = route;
        dvPurgeRenderedPages();
        return _reply(<String, Object?>{'route': route});
      case 'DELETE':
        final String? route = request.url.queryParameters['route'];
        if (route == null || route.isEmpty) {
          throw _StudioRefusal(400, 'bad_route', 'Name the route to remove.');
        }
        try {
          await sources?.remove(route,
              force: request.url.queryParameters['force'] == 'true');
        } on DVStudioSourceConflict catch (conflict) {
          return _conflict(conflict);
        }
        await records.delete(dvStudioPagesTable,
            where: DVFilter.equals('route', route));
        dvPurgeRenderedPages();
        return _reply(<String, Object?>{'deleted': route});
    }
    _notAllowed();
  }

  // ---- functions ---------------------------------------------------------

  /// The frontend and backend functions built in Studio.
  ///
  /// Kept beside the pages rather than in the browser: the builder runs in a
  /// browser, which has no database, and a function is the project's, not
  /// that browser's.
  Future<Response> _functions(Request request, String method) async {
    final DVRecordAdapter records = DVRecordAdapter.over(_database);
    await records.ensure(dvStudioFunctionsShape);
    switch (method) {
      case 'GET':
        final List<Map<String, Object?>> rows =
            await records.find(dvStudioFunctionsTable);
        final List<Map<String, Object?>> functions = <Map<String, Object?>>[
          for (final Map<String, Object?> row in rows)
            <String, Object?>{
              'name': '${row['name']}',
              'document': jsonDecode('${row['document']}'),
            },
        ]..sort((Map<String, Object?> a, Map<String, Object?> b) =>
            '${a['name']}'.compareTo('${b['name']}'));
        return _reply(<String, Object?>{'functions': functions});
      case 'PUT':
        final Object? document = (await _body(request))['document'];
        if (document is! Map || document['name'] is! String) {
          throw _StudioRefusal(
              400, 'bad_function', 'A function has to have a name.');
        }
        final String name = document['name']! as String;
        if (name.isEmpty) {
          throw _StudioRefusal(
              400, 'bad_function', 'A function has to have a name.');
        }
        await records.delete(dvStudioFunctionsTable,
            where: DVFilter.equals('name', name));
        await records.insert(dvStudioFunctionsTable, <String, Object?>{
          'name': name,
          'document': jsonEncode(document),
        });
        _note?.object = name;
        return _reply(<String, Object?>{'name': name});
      case 'DELETE':
        final String? name = request.url.queryParameters['name'];
        if (name == null || name.isEmpty) {
          throw _StudioRefusal(
              400, 'bad_function', 'Name the function to remove.');
        }
        await records.delete(dvStudioFunctionsTable,
            where: DVFilter.equals('name', name));
        return _reply(<String, Object?>{'deleted': name});
    }
    _notAllowed();
  }

  // ---- queues ------------------------------------------------------------

  static const DVQueues _jobs = DVQueues();

  Future<Response> _queuesAt(String method, List<String> path) async {
    if (path.isEmpty) {
      if (method != 'GET') _notAllowed();
      final List<String> names =
          <String>{'default', ..._queues()}.toList()..sort();
      return _reply(<String, Object?>{
        'queues': <Object?>[
          for (final String name in names) await _queue(name),
        ],
      });
    }
    // jobs/<id>/retry, jobs/<id>/discard
    if (path.length == 3 && path.first == 'jobs') {
      if (method != 'POST') _notAllowed();
      final String id = path[1];
      final bool applied;
      switch (path[2]) {
        case 'retry':
          applied = await _jobs.retry(id);
        case 'discard':
          applied = await _jobs.discard(id);
        default:
          throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
      }
      if (!applied) {
        // Reporting success for a job the adapter did not find would leave
        // an operator believing a dead letter was dealt with.
        throw _StudioRefusal(
            404, 'not_found', 'No dead-lettered job has the id $id.');
      }
      return _reply(<String, Object?>{path[2]: id});
    }
    throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
  }

  Future<Map<String, Object?>> _queue(String name) async {
    List<DVJobEnvelope<DVJobPayload>> pending;
    List<DVJobEnvelope<DVJobPayload>> dead;
    String? unreadable;
    try {
      pending = await _jobs.pending(name);
      dead = await _jobs.deadLetters(name);
    } on Object catch (error) {
      // A broker that cannot list (Kafka, Pub/Sub) still has the queue; it
      // says why nothing is shown rather than showing an empty one.
      pending = const <DVJobEnvelope<DVJobPayload>>[];
      dead = const <DVJobEnvelope<DVJobPayload>>[];
      unreadable = '$error';
    }
    return <String, Object?>{
      'name': name,
      'pending': <Object?>[for (final job in pending) _jobJson(job)],
      'deadLetters': <Object?>[for (final job in dead) _jobJson(job)],
      'unreadable': ?unreadable,
    };
  }

  static Map<String, Object?> _jobJson(DVJobEnvelope<DVJobPayload> job) =>
      <String, Object?>{
        'id': job.id,
        'type': '${job.payloadType}',
        'state': job.state.name,
        'attempts': job.attempts,
        'maxAttempts': job.maxAttempts,
        'priority': job.priority,
        'createdAt': job.createdAt.toUtc().toIso8601String(),
        'lastError': ?job.lastError,
        'tenant': ?job.tenant,
      };

  // ---- the signed-in person ----------------------------------------------

  /// Who this Studio is open to: the signed-in account and its address, so
  /// Studio can say whose it is beside the control that signs out.
  Future<Response> _me(Request request, String method) async {
    if (method != 'GET' && method != 'HEAD') _notAllowed();
    final String? userId = await _caller(request);
    return _reply(<String, Object?>{
      'userId': userId,
      if (userId != null)
        if (await _emailOf(_directory, userId) case final String email)
          'email': email,
    });
  }

  /// What one signed-in person chose to keep about a Studio screen -- the
  /// columns a list shows -- under [name], for them alone. Somebody hiding a
  /// column hides it for nobody else, and it follows them to another
  /// device because it is kept here rather than in the browser.
  ///
  /// `GET` answers `{value}` (null when nothing is kept), `PUT {value}`
  /// keeps a JSON object of at most 16 KB, `DELETE` forgets it. A caller
  /// nobody is signed in as has nothing to keep: 403.
  Future<Response> _preference(
    Request request,
    String method,
    String name,
  ) async {
    final String? userId = await _caller(request);
    if (userId == null || userId.isEmpty) {
      throw _StudioRefusal(
        403,
        'not_signed_in',
        'Sign in to keep your choices on this screen.',
      );
    }
    if (name.isEmpty || name.length > 200) {
      throw _StudioRefusal(400, 'bad_name', 'A preference needs a short name.');
    }
    // One keyed Studio setting, not a table of its own:
    // `preferences.<user>.<name>`, both parts encoded so no user id can
    // reach into another person's keys.
    final String key =
        'preferences.${Uri.encodeComponent(userId)}.${Uri.encodeComponent(name)}';
    switch (method) {
      case 'GET':
      case 'HEAD':
        return _reply(<String, Object?>{
          'value': await dvStudioSetting(_database, key),
        });
      case 'PUT':
        final Object? value = (await _body(request))['value'];
        if (value is! Map) {
          throw _StudioRefusal(
              400, 'bad_body', 'A preference is kept as {value: {...}}.');
        }
        if (jsonEncode(value).length > 16 * 1024) {
          throw _StudioRefusal(
              413, 'too_large', 'A preference is kept up to 16 KB.');
        }
        await dvStudioSaveSetting(_database, key, value);
        return _reply(<String, Object?>{'value': value});
      case 'DELETE':
        await dvStudioSaveSetting(_database, key, null);
        return _reply(<String, Object?>{'value': null});
    }
    _notAllowed();
  }

  // ---- project graph -----------------------------------------------------

  /// The project graph the build wrote beside the server: what Studio's
  /// Routes, Functions, Tasks and Modules sections list. Read through the API,
  /// behind the grant, like everything else Studio shows; it is the shape of
  /// the whole project and never a file served under the mount. An empty
  /// object when the build wrote none.
  Response _graph(String method) {
    if (method != 'GET' && method != 'HEAD') _notAllowed();
    final String? directory = root;
    Object? graph;
    if (directory != null) {
      try {
        // Through the source for Studio's data: the pack a web-server binary
        // carries, or the directory a build wrote.
        final DVAssetFile? file = DVAssetSources.at(directory).file('graph.json');
        graph = file == null ? null : jsonDecode(utf8.decode(file.bytes()));
      } on FormatException {
        graph = null;
      }
    }
    return _reply(graph is Map
        ? graph.cast<String, Object?>()
        : const <String, Object?>{});
  }

  // ---- platforms ---------------------------------------------------------

  /// What the build wrote about `dartvel.platforms` into its graph: the
  /// settings, where they are written, the snippet files' text and every
  /// HTML file under html/. Empty when the build wrote none.
  Map<String, Object?> _builtPlatforms() {
    final String? directory = root;
    if (directory == null) return const <String, Object?>{};
    try {
      final DVAssetFile? file = DVAssetSources.at(directory).file('graph.json');
      final Object? graph = file == null ? null : jsonDecode(utf8.decode(file.bytes()));
      final Object? platforms = graph is Map ? graph['platforms'] : null;
      return platforms is Map ? platforms.cast<String, Object?>() : const <String, Object?>{};
    } on FormatException {
      return const <String, Object?>{};
    }
  }

  /// The App icon screen: the previews the build drew of the app icon on
  /// each platform, from its graph. `icon` answers them with their pictures
  /// as base64 and the settings they were drawn from; `icon/<id>.png` is one
  /// picture, for the document's `<img>`, same-origin so an application's
  /// own Content-Security-Policy cannot block it.
  Response _iconAt(String method, List<String> path) {
    if (method != 'GET' && method != 'HEAD') _notAllowed();
    final Object? icon = _builtPlatforms()['icon'];
    final Map<Object?, Object?> built = icon is Map ? icon : const <Object?, Object?>{};
    final List<Map<Object?, Object?>> previews = <Map<Object?, Object?>>[
      for (final Object? preview in (built['previews'] as List?) ?? const <Object?>[])
        if (preview is Map) preview,
    ];
    if (path.isEmpty) {
      return _reply(<String, Object?>{
        'previews': previews,
        'config': built['config'] ?? const <String, Object?>{},
      });
    }
    if (path.length == 1 && path.single.endsWith('.png')) {
      final String id = path.single.substring(0, path.single.length - '.png'.length);
      for (final Map<Object?, Object?> preview in previews) {
        if (preview['id'] != id || preview['png'] is! String) continue;
        return Response(
          200,
          headers: Headers(const <String, String>{
            'content-type': 'image/png',
            'cache-control': 'no-store',
          }),
          body: Stream<List<int>>.value(base64.decode(preview['png']! as String)),
        );
      }
    }
    throw _StudioRefusal(404, 'not_found', 'This build drew no such icon preview.');
  }

  /// The project's file at [path] on a development server, or null.
  String? _projectFile(String path) {
    final String? source = sourceRoot;
    if (source == null) return null;
    final File file = File('$source${Platform.pathSeparator}${path.replaceAll('/', Platform.pathSeparator)}');
    return file.existsSync() ? file.readAsStringSync() : null;
  }

  /// The settings as the development server's pubspec.yaml has them now,
  /// with each snippet file's text: what a rebuild would use.
  ({Map<String, Object?> document, Map<String, Object?> files, String source})? _sourcePlatforms() {
    final String? pubspec = _projectFile('pubspec.yaml');
    if (pubspec == null) return null;
    final Object? root = loadYaml(pubspec);
    final Object? dartvel = root is Map ? root['dartvel'] : null;
    if (dartvel is String) return (document: const <String, Object?>{}, files: const <String, Object?>{}, source: dartvel);
    final Map<Object?, Object?> section =
        dvWithPlatforms(dartvel is Map ? dartvel.cast<Object?, Object?>() : const <Object?, Object?>{});
    final Object? platforms = section['platforms'];
    final Object? web = platforms is Map ? platforms['web'] : null;
    final Object? document = web is Map ? web['document'] : null;
    final Map<String, Object?> plain = document is Map
        ? (jsonDecode(jsonEncode(document)) as Map).cast<String, Object?>()
        : const <String, Object?>{};
    final Map<String, Object?> files = <String, Object?>{};
    for (final Object? slot in plain.values) {
      for (final Object? entry in slot is List ? slot : const <Object?>[]) {
        final Object? path = entry is Map ? entry['file'] : null;
        if (path is String) files[path] = _projectFile(path);
      }
    }
    return (document: plain, files: files, source: 'pubspec');
  }

  /// Whether the caller may change the HTML every page carries.
  Future<bool> _mayEditPlatforms(Request request) async {
    final String? userId = await _caller(request);
    final DVDatabaseAdapter? db = database;
    const DVAuthAuthorization authorization = DVAuthAuthorization();
    // The framework's answer, asked only where the application gave none.
    authorization.registerDeclaredAction(
      dvStudioEditPlatformsAction,
      (Object? caller, Object? _) => DVFirstRunOwner.mayActAsOwner(caller is String ? caller : null, database: db),
    );
    return authorization.canAction(userId, dvStudioEditPlatformsAction);
  }

  Future<Response> _platformsAt(Request request, String method, List<String> path) async {
    if (path.isNotEmpty && path.first == 'icon') return _iconAt(method, path.sublist(1));
    if (path.isEmpty) {
      if (method != 'GET' && method != 'HEAD') _notAllowed();
      final Map<String, Object?> built = _builtPlatforms();
      final Object? builtWeb = built['web'];
      final Object? builtDocument = builtWeb is Map ? builtWeb['document'] : null;
      final ({Map<String, Object?> document, Map<String, Object?> files, String source})? local = _sourcePlatforms();
      final Map<String, Object?>? pending = local == null ? await dvStudioPendingPlatforms(_database) : null;
      final Map<String, Object?> files = <String, Object?>{
        if (built['files'] is Map) ...(built['files']! as Map).cast<String, Object?>(),
        ...?local?.files,
      };
      final Map<String, Object?> document = local?.document ??
          pending ??
          (builtDocument is Map ? builtDocument.cast<String, Object?>() : const <String, Object?>{});
      final String source = local?.source ?? '${built['source'] ?? 'pubspec'}';
      final Map<DVDocumentSlot, String> edges = dvStudioEffectiveEdges(document, files);
      return _reply(<String, Object?>{
        'web': <String, Object?>{'document': document},
        'pending': pending != null,
        'development': local != null,
        'source': source,
        'canEdit': source == 'pubspec' && await _mayEditPlatforms(request),
        'effective': <String, Object?>{for (final DVDocumentSlot slot in DVDocumentSlot.values) slot.key: edges[slot]},
        'files': files,
        'webFiles': built['webFiles'] ?? const <Object?>[],
      });
    }
    if (path.length == 2 && path[0] == 'web' && path[1] == 'document') {
      if (method != 'PUT') _notAllowed();
      if (!await _mayEditPlatforms(request)) {
        throw _StudioRefusal(403, 'forbidden',
            'Only the application\'s owner may change the HTML every page carries.');
      }
      final Map<String, Object?> body = await _body(request);
      final Object? document = body['document'];
      final Map<String, Object?> built = _builtPlatforms();
      final Set<String> known = <String>{
        for (final Object? file in (built['webFiles'] as List?) ?? const <Object?>[]) '$file',
      };
      final Map<Object?, Object?> builtFiles = built['files'] is Map ? built['files']! as Map : const <Object?, Object?>{};
      final List<String> problems = dvStudioPlatformsProblems(
        document,
        (String file) => sourceRoot != null
            ? _projectFile(file)
            : (builtFiles[file] as String?) ?? (known.contains(file) ? '' : null),
      );
      if (problems.isNotEmpty) {
        return _reply(<String, Object?>{
          'error': 'invalid',
          'message': 'This HTML would break the page.',
          'problems': problems,
        }, status: 422);
      }
      final Map<String, Object?> value = (document! as Map).cast<String, Object?>();
      final String? source = sourceRoot;
      if (source != null) {
        final File pubspec = File('$source${Platform.pathSeparator}pubspec.yaml');
        try {
          pubspec.writeAsStringSync(dvStudioPubspecWithPlatforms(pubspec.readAsStringSync(), value));
        } on DVStudioPlatformsRefusal catch (refusal) {
          throw _StudioRefusal(refusal.status, refusal.code, refusal.message);
        }
        return _reply(<String, Object?>{'saved': true, 'written': 'pubspec.yaml'});
      }
      await dvStudioSavePendingPlatforms(_database, value);
      return _reply(<String, Object?>{'saved': true});
    }
    throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
  }

  // ---- modules -----------------------------------------------------------

  /// Whether the caller may switch, remove and set up modules.
  Future<bool> _mayManageModules(Request request) async {
    final String? userId = await _caller(request);
    final DVDatabaseAdapter? db = database;
    const DVAuthAuthorization authorization = DVAuthAuthorization();
    // The framework's answer, asked only where the application gave none:
    // the owner, as for the HTML every page carries.
    authorization.registerDeclaredAction(
      dvStudioManageModulesAction,
      (Object? caller, Object? _) => DVFirstRunOwner.mayActAsOwner(
          caller is String ? caller : null,
          database: db),
    );
    return authorization.canAction(userId, dvStudioManageModulesAction);
  }

  /// `GET modules/state`: every module with its state and settings.
  /// `POST modules/<id>/enable|disable|uninstall`: asks the registry.
  /// `PUT modules/<id>/settings`: saves `{key: value}` for each key.
  ///
  /// The registry decides every transition; a refusal it gives is answered
  /// 409 with its own words and the modules in the way, so Studio shows the
  /// same reason code would see.
  Future<Response> _modulesAt(
      Request request, String method, List<String> path) async {
    if (path.length == 1 && path.first == 'state') {
      if (method != 'GET' && method != 'HEAD') _notAllowed();
      return _reply(<String, Object?>{
        'modules': dvStudioModulesState(_modules),
        'canEdit': await _mayManageModules(request),
      });
    }
    if (path.length != 2) {
      throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
    }
    final String action = path[1];
    const Set<String> transitions = <String>{'enable', 'disable', 'uninstall'};
    if (!transitions.contains(action) && action != 'settings') {
      throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
    }
    if (method != (action == 'settings' ? 'PUT' : 'POST')) _notAllowed();
    final DVModule? module = _modules.maybeGet(path.first);
    if (module == null) {
      throw _StudioRefusal(404, 'not_found',
          'This application has no module called "${path.first}".');
    }
    if (!await _mayManageModules(request)) {
      throw _StudioRefusal(403, 'forbidden',
          'Only the application\'s owner may switch, remove or set up modules.');
    }
    if (action == 'settings') {
      final Map<String, Object?> body = await _body(request);
      // Every value is checked before any is saved, so a form with one wrong
      // field changes nothing rather than half of what it showed.
      for (final MapEntry<String, Object?> entry in body.entries) {
        final DVModuleSetting? setting = module.settings.field(entry.key);
        if (setting == null || !setting.accepts(entry.value)) {
          try {
            await module.settings.set(entry.key, entry.value);
          } on ArgumentError catch (error) {
            return _refusedSetting(error);
          }
        }
      }
      try {
        for (final MapEntry<String, Object?> entry in body.entries) {
          await module.settings.set(entry.key, entry.value);
        }
      } on ArgumentError catch (error) {
        return _refusedSetting(error);
      }
    } else {
      try {
        switch (action) {
          case 'enable':
            await _modules.enable(module.id);
          case 'disable':
            await _modules.disable(module.id);
          case 'uninstall':
            await _modules.uninstall(module.id);
        }
      } on DVModuleDependencyException catch (refusal) {
        return _refusedModule('$refusal', refusal.blocking);
      } on DVModuleRequiredException catch (refusal) {
        return _refusedModule('$refusal', const <String>[]);
      } on StateError catch (failure) {
        // A hook threw: the module is left off and says why.
        return _refusedModule(failure.message, const <String>[]);
      }
    }
    return _reply(<String, Object?>{
      'module': dvStudioModuleJson(module, _modules),
    });
  }

  Response _refusedModule(String reason, List<String> blocking) {
    final String message = reason.replaceFirst(
        RegExp(r'^DVModule(Dependency|Required)Exception: '), '');
    return _reply(<String, Object?>{
      'error': message,
      'message': message,
      'blocking': blocking,
    }, status: 409);
  }

  Response _refusedSetting(ArgumentError error) {
    final String message =
        '${error.message} (got ${jsonEncode(error.invalidValue)})';
    return _reply(<String, Object?>{'error': message, 'message': message},
        status: 400);
  }

  // ---- translations ------------------------------------------------------

  /// The Translations screen.
  ///
  /// `GET translations`: every language with its counts. `POST translations`
  /// `{"locale": "pt-BR"}`: adds a language. `GET translations/<locale>`:
  /// every key as that language has it. `PUT translations/<locale>/<key>`
  /// `{"text": ...}`: stores a change (422 when it breaks a placeholder).
  /// `DELETE translations/<locale>/<key>`: back to the compiled text.
  /// `GET translations/<locale>/export`: the language as an ARB download.
  /// `POST translations/<locale>/import` `{"arb": "..."}`: stores what an
  /// ARB file changes and names what it refused.
  Future<Response> _translationsAt(
    Request request,
    String method,
    List<String> path,
  ) async {
    final DVInterfaceText text = interfaceText;
    try {
      if (path.isEmpty) {
        if (method == 'POST') {
          final Object? locale = (await _body(request))['locale'];
          if (locale is! String) {
            throw _StudioRefusal(400, 'bad_locale', 'Say which language to add.');
          }
          await text.addLocale(locale);
        } else if (method != 'GET' && method != 'HEAD') {
          _notAllowed();
        }
        return _reply(await dvStudioTranslationsSummary(text));
      }
      final String locale = path.first;
      if (!(await text.locales()).contains(locale)) {
        throw _StudioRefusal(404, 'no_locale',
            'This application has no language "$locale". Add it first.');
      }
      if (path.length == 1) {
        if (method != 'GET' && method != 'HEAD') _notAllowed();
        return _reply(<String, Object?>{
          'locale': locale,
          'defaultLocale': text.compiled.defaultLocale,
          'entries': <Object?>[
            for (final DVInterfaceTextEntry e in await text.entries(locale))
              e.toJson(),
          ],
        });
      }
      if (path.length == 2 && path[1] == 'export') {
        if (method != 'GET' && method != 'HEAD') _notAllowed();
        return Response(
          200,
          headers: Headers(<String, String>{
            ..._headers,
            'content-disposition': 'attachment; filename="app_$locale.arb"',
          }),
          body: Stream<List<int>>.value(utf8.encode(await text.exportArb(locale))),
        );
      }
      if (path.length == 2 && path[1] == 'import') {
        if (method != 'POST') _notAllowed();
        final Object? arb = (await _body(request))['arb'];
        if (arb is! String) {
          throw _StudioRefusal(400, 'bad_arb', 'Paste the ARB file as "arb".');
        }
        return _reply((await text.importArb(locale, arb)).toJson());
      }
      // A key may itself contain a slash: everything after the locale.
      final String key = path.sublist(1).join('/');
      switch (method) {
        case 'PUT':
          final Object? value = (await _body(request))['text'];
          if (value is! String) {
            throw _StudioRefusal(400, 'bad_text', 'Send the new text as "text".');
          }
          await text.save(locale, key, value);
        case 'DELETE':
          await text.remove(locale, key);
        case 'GET':
        case 'HEAD':
          break;
        default:
          _notAllowed();
      }
      final DVInterfaceTextEntry? entry = (await text.entries(locale))
          .where((DVInterfaceTextEntry e) => e.key == key)
          .firstOrNull;
      if (entry == null) {
        throw _StudioRefusal(404, 'no_key',
            'No language of this application has the text "$key".');
      }
      return _reply(entry.toJson());
    } on DVInterfaceTextRefusal catch (refusal) {
      throw _StudioRefusal(refusal.status, refusal.code, refusal.message);
    }
  }

  // ---- analytics ---------------------------------------------------------

  /// `GET analytics?days=30`: the interaction counts the Analytics screen
  /// shows. `GET analytics/export?days=395`: the daily counts as a JSON
  /// download. Rolled-up numbers only; nothing about any one visitor.
  Future<Response> _analyticsAt(
    Request request,
    String method,
    List<String> path,
  ) async {
    if (method != 'GET' && method != 'HEAD') _notAllowed();
    final int? asked = int.tryParse(request.url.queryParameters['days'] ?? '');
    final DVInteractionStore store =
        DVInteractionStore(records: DVRecordAdapter.over(_database));
    if (path.isEmpty) {
      return _reply(await store.report(days: (asked ?? 30).clamp(1, 395)));
    }
    if (path.length == 1 && path.first == 'export') {
      final Map<String, Object?> export =
          await store.export(days: (asked ?? 395).clamp(1, 3650));
      return Response(
        200,
        headers: Headers(<String, String>{
          ..._headers,
          'content-disposition':
              'attachment; filename="analytics-${export['generatedAt'].toString().substring(0, 10)}.json"',
        }),
        body: Stream<List<int>>.value(utf8.encode(jsonEncode(export))),
      );
    }
    throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
  }

  // ---- media -------------------------------------------------------------

  /// The Media screen's files (studio_media.dart).
  ///
  /// `GET media?search=&offset=&limit=` lists them, `POST media` uploads one
  /// (`{name, contentType?, data}` with the bytes in base64), and each file
  /// is `media/<key>` with its key as one encoded segment: `GET` it with the
  /// pages that use it, `PUT {alt}`, `DELETE` (refused while a page uses it
  /// unless `?force=true`), `GET .../data` for its bytes in base64 and
  /// `GET .../bytes` for the bytes themselves.
  Future<Response> _mediaAt(
    Request request,
    String method,
    List<String> path,
  ) async {
    final DVStudioMediaLibrary library = _media;
    try {
      if (path.isEmpty) {
        switch (method) {
          case 'GET':
          case 'HEAD':
            final Map<String, String> query = request.url.queryParameters;
            final ({List<DVStudioMediaFile> files, int total}) found =
                await library.list(
              search: query['search'] ?? '',
              offset: int.tryParse(query['offset'] ?? '') ?? 0,
              limit: int.tryParse(query['limit'] ?? '') ?? 60,
            );
            return _reply(<String, Object?>{
              'files': <Object?>[
                for (final DVStudioMediaFile file in found.files) await _mediaJson(file),
              ],
              'total': found.total,
              'maxBytes': media.maxBytes,
              'types': (media.types.keys.toList()..sort()),
            });
          case 'POST':
            final Map<String, Object?> body = await _body(request);
            final Object? name = body['name'];
            final Object? data = body['data'];
            if (name is! String || name.trim().isEmpty || data is! String) {
              throw _StudioRefusal(400, 'bad_body',
                  'An upload names the file and carries its bytes in base64.');
            }
            // Refused before decoding when the text alone is past the limit.
            if (data.length > (media.maxBytes * 4 ~/ 3) + 8) {
              throw _StudioRefusal(413, 'too_large',
                  'The largest file taken is ${dvBackupSize(media.maxBytes)}.');
            }
            final List<int> bytes;
            try {
              bytes = base64Decode(data);
            } on FormatException {
              throw _StudioRefusal(400, 'bad_body', 'data is not base64.');
            }
            final DVStudioMediaFile file = await library.upload(
              name: name,
              bytes: bytes,
              contentType: body['contentType'] as String?,
              // By address, as Redirects and Activity name people.
              uploadedBy: await _who(request),
            );
            return _reply(<String, Object?>{'file': await _mediaJson(file)});
        }
        _notAllowed();
      }
      final String key = path.first;
      if (path.length == 2 && (path[1] == 'data' || path[1] == 'bytes')) {
        if (method != 'GET' && method != 'HEAD') _notAllowed();
        final DVStudioMediaFile? file = await library.file(key);
        if (file == null) {
          throw _StudioRefusal(404, 'not_found', 'There is no file $key.');
        }
        final List<int> bytes = await library.bytes(key);
        final String type = file.contentType ?? 'application/octet-stream';
        if (path[1] == 'data') {
          return _reply(<String, Object?>{
            'key': key,
            'contentType': type,
            'data': base64Encode(bytes),
          });
        }
        return Response(
          200,
          headers: Headers(dvStudioMediaHeaders(type, private: true)),
          body: Stream<List<int>>.value(bytes),
        );
      }
      if (path.length != 1) {
        throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
      }
      switch (method) {
        case 'GET':
        case 'HEAD':
          final DVStudioMediaFile? file = await library.file(key);
          if (file == null) {
            throw _StudioRefusal(404, 'not_found', 'There is no file $key.');
          }
          return _reply(<String, Object?>{
            'file': await _mediaJson(file),
            'usedOn': await _mediaUsedOn(key),
          });
        case 'PUT':
          final Map<String, Object?> body = await _body(request);
          final Object? alt = body['alt'];
          if (alt != null && alt is! String) {
            throw _StudioRefusal(400, 'bad_body', 'alt is text.');
          }
          final DVStudioMediaFile file =
              await library.describe(key, alt as String?);
          return _reply(<String, Object?>{'file': await _mediaJson(file)});
        case 'DELETE':
          if (request.url.queryParameters['force'] != 'true') {
            final List<String> used = await _mediaUsedOn(key);
            if (used.isNotEmpty) {
              throw _StudioRefusal(
                409,
                'in_use',
                '$key is used on ${used.join(', ')}. Delete it anyway to '
                    'leave those pages with a missing picture.',
              );
            }
          }
          await library.delete(key);
          return _reply(<String, Object?>{'deleted': key});
      }
      _notAllowed();
    } on DVStudioMediaRefusal catch (refusal) {
      throw _StudioRefusal(refusal.status, refusal.code, refusal.message);
    }
  }

  /// [file] as Studio shows it: who uploaded it by the address the accounts
  /// give, also for a file catalogued under an account id before uploads
  /// were recorded by address.
  Future<Map<String, Object?>> _mediaJson(DVStudioMediaFile file) async {
    final Map<String, Object?> json = file.toJson();
    final String? by = file.uploadedBy;
    if (by != null) json['uploadedBy'] = await _emailOf(_directory, by) ?? by;
    return json;
  }

  /// The routes of the stored pages whose document names [key]: by its
  /// storage key or by its public address, which both contain it.
  Future<List<String>> _mediaUsedOn(String key) async {
    final DVRecordAdapter records = DVRecordAdapter.over(_database);
    await records.ensure(dvStudioPagesShape);
    final List<Map<String, Object?>> rows = await records.find(
      dvStudioPagesTable,
      where: DVFilter.text('document', DVTextMatch.contains, key,
          caseSensitive: true),
      fields: const <String>['route'],
    );
    return <String>[for (final Map<String, Object?> row in rows) '${row['route']}']
      ..sort();
  }

  /// The page of [model]'s records its screen's document carries: the list
  /// [query] names (`q`, `filter`, `sort`, `order`, `page`, as the
  /// address writes them), read through the same list the API answers, so
  /// the server-rendered page and the app's first frame are the same page.
  /// With [key], that record too, for the record's own document.
  ///
  /// `{records, total, offset, limit, open}`, sensitive fields left out as
  /// everywhere else; null for a model Studio does not have, a workflow
  /// model (its documents are not the table's records) or a list that
  /// cannot be read, so the page is shorter rather than an error.
  Future<Map<String, Object?>?> recordsForDocument(
    String model,
    Map<String, List<String>> query, {
    String? key,
  }) async {
    try {
      final DVStudioModelSpec spec = await _spec(model);
      if (spec.workflow) return null;
      final DVRecordTable table = _table(spec);
      await prepare(spec, table);
      const int perPage = 50;
      final int page =
          math.max(1, int.tryParse(query['page']?.firstOrNull ?? '') ?? 1);
      final Map<String, List<String>> asked = <String, List<String>>{
        for (final String name in const <String>['q', 'filter', 'sort', 'order'])
          if (query[name] != null) name: query[name]!,
        'offset': <String>['${(page - 1) * perPage}'],
        'limit': <String>['$perPage'],
      };
      final Response listed = await _list(
        Request(
          method: 'GET',
          url: Uri(path: '/', queryParameters: asked),
          headers: Headers(<String, String>{}),
          bodyStream: const Stream<List<int>>.empty(),
        ),
        spec,
        table,
      );
      final Object? body =
          jsonDecode(utf8.decode(await listed.body!.bytes()));
      if (body is! Map) return null;
      Map<String, Object?>? open;
      if (key != null && key.isNotEmpty) {
        final DVRecord? record = await table.read(key);
        if (record != null) open = _recordJson(spec, record);
      }
      return <String, Object?>{
        'records': body['records'],
        'total': body['total'],
        'offset': (page - 1) * perPage,
        'limit': perPage,
        'page': page,
        'address': <String, Object?>{
          for (final String name in const <String>['sort', 'order', 'filter', 'q'])
            if (query[name] != null) name: query[name],
        },
        'open': open,
      };
    } on Object {
      return null;
    }
  }

  /// The files the Media screen's document lists: the newest two hundred,
  /// or only the file under [key]. Null when they cannot be read, so the
  /// page is shorter rather than an error.
  Future<List<Map<String, Object?>>?> mediaForDocument({String? key}) async {
    try {
      if (key != null) {
        final DVStudioMediaFile? file = await _media.file(key);
        return <Map<String, Object?>>[if (file != null) await _mediaJson(file)];
      }
      return <Map<String, Object?>>[
        for (final DVStudioMediaFile file
            in (await _media.list(limit: 200)).files)
          await _mediaJson(file),
      ];
    } on Object {
      return null;
    }
  }

  /// The bytes of a file uploaded through the Media library, for anybody:
  /// what `/_dartvel/media/<key>` answers. Null for anything else -- a key
  /// outside the uploads folder, one the catalogue does not know, no
  /// database -- which the caller answers as a path nothing serves.
  Future<Response?> publicMedia(String key) async {
    final DVStudioMediaFile? file = await _publicFile(key);
    if (file == null) return null;
    final List<int>? bytes = await publicMediaBytes(key);
    if (bytes == null) return null;
    return Response(
      200,
      headers: Headers(dvStudioMediaHeaders(
        file.contentType ?? 'application/octet-stream',
        private: false,
      )),
      body: Stream<List<int>>.value(bytes),
    );
  }

  /// The catalogued public upload under [key], or null.
  Future<DVStudioMediaFile?> _publicFile(String key) async {
    if (database == null) return null;
    try {
      final DVStudioMediaFile? file = await _media.file(key);
      return file == null || file.link == null ? null : file;
    } on Object {
      return null;
    }
  }

  /// The bytes of a file uploaded through the Media library, for the image
  /// endpoint to resize; null for anything [publicMedia] would not serve.
  Future<List<int>?> publicMediaBytes(String key) async {
    if (await _publicFile(key) == null) return null;
    try {
      return await _media.bytes(key);
    } on Object {
      return null;
    }
  }

  // ---- redirects ---------------------------------------------------------

  /// The redirects stored here, the ones the build compiled, and the checks
  /// a new one goes through (see studio_redirects.dart).
  Future<Response> _redirectsAt(
    Request request,
    String method,
    List<String> path,
  ) async {
    final DVRecordAdapter records = DVRecordAdapter.over(_database);
    await records.ensure(dvStudioRedirectsShape);
    final Map<String, DVConfiguredRedirect> compiled =
        dvConfiguredRedirects(_compiledRedirects());
    if (path.isEmpty) {
      switch (method) {
        case 'GET':
        case 'HEAD':
          // Counted visits not yet written are written first, so the numbers
          // shown are the numbers so far.
          await DVStoredRedirects.current.flushHits();
          final Map<String, DVConfiguredRedirect> stored =
              await DVStoredRedirects.readAll(_database);
          return _reply(dvStudioRedirectsList(stored, compiled));
        case 'POST':
          final DVConfiguredRedirect candidate = _redirectFrom(await _body(request));
          final Map<String, DVConfiguredRedirect> stored =
              await DVStoredRedirects.readAll(_database);
          if (stored.containsKey(candidate.from.trim())) {
            throw _StudioRefusal(409, 'exists',
                'There is already a redirect from ${candidate.from.trim()}. Open it to change it.');
          }
          final DVCheckedRedirect checked = _checkRedirect(candidate, stored, compiled);
          final String now = DateTime.now().toUtc().toIso8601String();
          final DVConfiguredRedirect saved = DVConfiguredRedirect.stored(
            from: checked.redirect.from,
            to: checked.redirect.to,
            status: checked.redirect.status,
            note: checked.redirect.note,
            createdBy: await _who(request),
            createdAt: now,
            updatedAt: now,
          );
          await records.insert(dvStudioRedirectsTable, dvRedirectRecord(saved));
          _redirectsChanged();
          return _reply(<String, Object?>{
            'redirect': dvRedirectJson(saved),
            'warnings': checked.warnings,
          }, status: 201);
      }
      _notAllowed();
    }
    if (path.length == 1 && path.first == 'test') {
      if (method != 'GET' && method != 'HEAD') _notAllowed();
      final String asked = request.url.queryParameters['path']?.trim() ?? '';
      if (asked.isEmpty) {
        throw _StudioRefusal(400, 'bad_path', 'Name the address to follow.');
      }
      final Uri parsed = Uri.parse(asked.startsWith('/') ? asked : '/$asked');
      return _reply(dvTraceRedirect(
        parsed.path,
        redirects: dvRedirectsWithStored(_compiledRedirects(), await DVStoredRedirects.readAll(_database)),
      ).toJson());
    }
    if (path.length == 1 && (path.first == 'csv' || path.first == 'export')) {
      if (method != 'GET' && method != 'HEAD') _notAllowed();
      final List<DVConfiguredRedirect> stored =
          (await DVStoredRedirects.readAll(_database)).values.toList()
            ..sort((DVConfiguredRedirect a, DVConfiguredRedirect b) => a.from.compareTo(b.from));
      final String csv = dvRedirectsCsv(stored);
      if (path.first == 'csv') return _reply(<String, Object?>{'csv': csv});
      return Response(
        200,
        headers: Headers(<String, String>{
          'content-type': 'text/csv; charset=utf-8',
          'cache-control': 'no-store',
          'content-disposition': 'attachment; filename="redirects.csv"',
        }),
        body: Stream<List<int>>.value(utf8.encode(csv)),
      );
    }
    if (path.length == 1 && path.first == 'import') {
      if (method != 'POST') _notAllowed();
      final Object? csv = (await _body(request))['csv'];
      if (csv is! String) {
        throw _StudioRefusal(400, 'bad_body', 'Send the CSV as "csv".');
      }
      return _reply(await _importRedirects(request, records, csv, compiled));
    }
    if (path.length == 1) {
      final String from = path.first.startsWith('/') ? path.first : '/${path.first}';
      final Map<String, DVConfiguredRedirect> stored =
          await DVStoredRedirects.readAll(_database);
      final DVConfiguredRedirect? existing = stored[from];
      switch (method) {
        case 'GET':
        case 'HEAD':
          if (existing == null) {
            throw _StudioRefusal(404, 'not_found', 'No redirect from $from is stored.');
          }
          return _reply(<String, Object?>{'redirect': dvRedirectJson(existing)});
        case 'PUT':
          if (existing == null) {
            throw _StudioRefusal(404, 'not_found', 'No redirect from $from is stored.');
          }
          final DVConfiguredRedirect candidate = _redirectFrom(<String, Object?>{
            'from': from,
            ...await _body(request),
          });
          final Map<String, DVConfiguredRedirect> others =
              <String, DVConfiguredRedirect>{...stored}..remove(from);
          if (candidate.from.trim() != from && others.containsKey(candidate.from.trim())) {
            throw _StudioRefusal(409, 'exists',
                'There is already a redirect from ${candidate.from.trim()}.');
          }
          final DVCheckedRedirect checked = _checkRedirect(candidate, others, compiled);
          final DVConfiguredRedirect saved = DVConfiguredRedirect.stored(
            from: checked.redirect.from,
            to: checked.redirect.to,
            status: checked.redirect.status,
            note: checked.redirect.note,
            // A renamed address starts counting again; the same one keeps
            // its visits.
            hits: checked.redirect.from == from ? existing.hits : 0,
            lastHitAt: checked.redirect.from == from ? existing.lastHitAt : null,
            createdBy: existing.createdBy,
            createdAt: existing.createdAt,
            updatedAt: DateTime.now().toUtc().toIso8601String(),
          );
          await records.delete(dvStudioRedirectsTable,
              where: DVFilter.equals('from', from));
          await records.insert(dvStudioRedirectsTable, dvRedirectRecord(saved));
          _redirectsChanged();
          return _reply(<String, Object?>{
            'redirect': dvRedirectJson(saved),
            'warnings': checked.warnings,
          });
        case 'DELETE':
          final int removed = await records.delete(dvStudioRedirectsTable,
              where: DVFilter.equals('from', from));
          if (removed == 0) {
            throw _StudioRefusal(404, 'not_found', 'No redirect from $from is stored.');
          }
          _redirectsChanged();
          return _reply(<String, Object?>{
            'deleted': from,
            if (compiled[from] case final DVConfiguredRedirect settings)
              'fromSettings': <String, Object?>{'to': settings.to, 'status': settings.status},
          });
      }
      _notAllowed();
    }
    throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
  }

  /// A redirect from a request body: `from`, `to`, `status`, `note`.
  static DVConfiguredRedirect _redirectFrom(Map<String, Object?> body) {
    final Object? status = body['status'];
    return DVConfiguredRedirect.stored(
      from: '${body['from'] ?? ''}',
      to: '${body['to'] ?? ''}',
      status: status is num ? status.toInt() : int.tryParse('${status ?? ''}') ?? 301,
      note: body['note'] == null ? null : '${body['note']}',
    );
  }

  DVCheckedRedirect _checkRedirect(
    DVConfiguredRedirect candidate,
    Map<String, DVConfiguredRedirect> stored,
    Map<String, DVConfiguredRedirect> compiled,
  ) {
    try {
      return dvCheckRedirect(candidate,
          stored: stored, compiled: compiled, mount: mount, apiBase: apiBasePath);
    } on DVRedirectRefusal catch (refusal) {
      throw _StudioRefusal(422, refusal.code, refusal.message);
    }
  }

  /// Every line of [csv] saved as a redirect, replacing one stored for the
  /// same address; a line that cannot be saved is reported by its number.
  Future<Map<String, Object?>> _importRedirects(
    Request request,
    DVRecordAdapter records,
    String csv,
    Map<String, DVConfiguredRedirect> compiled,
  ) async {
    final List<int> lines = <int>[];
    final List<List<String>> rows = <List<String>>[
      for (final String record in dvSplitCsvRecords(csv, startLines: lines))
        dvParseCsv(record).firstOrNull ?? const <String>[],
    ];
    final Map<String, DVConfiguredRedirect> stored = <String, DVConfiguredRedirect>{
      ...await DVStoredRedirects.readAll(_database),
    };
    final String who = await _who(request) ?? '';
    final String now = DateTime.now().toUtc().toIso8601String();
    int saved = 0;
    final List<Object?> refused = <Object?>[];
    final List<String> warnings = <String>[];
    for (int i = 0; i < rows.length; i++) {
      final List<String> row = rows[i];
      if (i == 0 && row.isNotEmpty && row.first.trim().toLowerCase() == 'from') continue;
      String at(int index) => index < row.length ? row[index].trim() : '';
      final DVConfiguredRedirect candidate = DVConfiguredRedirect.stored(
        from: at(0),
        to: at(1),
        status: int.tryParse(at(2)) ?? (at(2).isEmpty ? 301 : -1),
        note: at(3),
      );
      final DVConfiguredRedirect? existing = stored[candidate.from];
      try {
        final DVCheckedRedirect checked = dvCheckRedirect(candidate,
            stored: <String, DVConfiguredRedirect>{...stored}..remove(candidate.from),
            compiled: compiled,
            mount: mount,
            apiBase: apiBasePath);
        final DVConfiguredRedirect redirect = DVConfiguredRedirect.stored(
          from: checked.redirect.from,
          to: checked.redirect.to,
          status: checked.redirect.status,
          note: checked.redirect.note,
          hits: existing?.hits ?? 0,
          lastHitAt: existing?.lastHitAt,
          createdBy: existing?.createdBy ?? (who.isEmpty ? null : who),
          createdAt: existing?.createdAt ?? now,
          updatedAt: now,
        );
        await records.delete(dvStudioRedirectsTable,
            where: DVFilter.equals('from', redirect.from));
        await records.insert(dvStudioRedirectsTable, dvRedirectRecord(redirect));
        stored[redirect.from] = redirect;
        saved++;
        warnings.addAll(checked.warnings);
      } on DVRedirectRefusal catch (refusal) {
        refused.add(<String, Object?>{
          'line': lines[i],
          'from': candidate.from,
          'error': refusal.code,
          'message': refusal.message,
        });
      }
    }
    if (saved > 0) _redirectsChanged();
    return <String, Object?>{'saved': saved, 'refused': refused, 'warnings': warnings};
  }

  /// The person making [request], by address where the accounts say one.
  Future<String?> _who(Request request) async {
    final String? userId = await _caller(request);
    if (userId == null) return null;
    return await _emailOf(_directory, userId) ?? userId;
  }

  /// After a write: the server reads the redirects again on its next
  /// request, and no page kept from before is served for an address that
  /// now redirects.
  void _redirectsChanged() {
    DVStoredRedirects.current.invalidate();
    dvPurgeRenderedPages();
  }

  // ---- cache -------------------------------------------------------------

  Future<Response> _cacheAt(String method, List<String> path) async {
    const DVCacheTags tags = DVCacheTags();
    if (path.length == 1 && path.first == 'tags') {
      if (method != 'GET') _notAllowed();
      final List<String> names = tags.tags.toList()..sort();
      return _reply(<String, Object?>{
        'tags': <Object?>[
          for (final String tag in names)
            <String, Object?>{
              'tag': tag,
              'keys': tags.keysForTag(tag).toList()..sort(),
            },
        ],
      });
    }
    if (path.length == 3 && path.first == 'tags' && path[2] == 'revalidate') {
      if (method != 'POST') _notAllowed();
      final List<String> dropped = tags.revalidateTag(path[1]).toList()..sort();
      return _reply(<String, Object?>{'tag': path[1], 'dropped': dropped});
    }
    throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
  }

  // ---- outbox ------------------------------------------------------------

  /// What the in-memory mail and notification providers kept, newest first.
  ///
  /// Subjects, titles and recipients only: a message body can carry a
  /// sign-in code, and the outbox answers "did it send, and to whom", not
  /// "what did it say". `kept` is false for a provider that sends from
  /// someone else's infrastructure, which has no record here to read, so
  /// an empty list is never mistaken for nothing having been sent.
  Response _outbox(String method) {
    if (method != 'GET') _notAllowed();
    final Object? mail = const DVNotificationsService().mail.provider;
    final List<DVMemoryNotificationProvider> notifications =
        <DVMemoryNotificationProvider>[
      for (final DVNotificationProvider provider
          in const DVNotificationsService().providers.values)
        if (provider is DVMemoryNotificationProvider) provider,
    ];
    return _reply(<String, Object?>{
      'mail': <String, Object?>{
        'kept': mail is DVMemoryMailProvider,
        'sent': <Object?>[
          if (mail is DVMemoryMailProvider)
            for (final message in mail.sent.reversed)
              <String, Object?>{
                'subject': message.subject,
                'to': <String>[for (final to in message.to) to.email],
              },
        ],
      },
      'notifications': <String, Object?>{
        'kept': notifications.isNotEmpty,
        'sent': <Object?>[
          for (final DVMemoryNotificationProvider provider in notifications)
            for (final sent in provider.sent.reversed)
              <String, Object?>{
                'title': sent.message.title,
                'to': sent.recipient,
              },
        ],
      },
    });
  }

  // ---- entitlements ------------------------------------------------------

  /// Who holds which entitlement under the local billing provider, and the
  /// last 50 events the local analytics providers recorded, newest first.
  ///
  /// `kept` is false where the provider is a hosted one: Stripe, Paddle or a
  /// hosted analytics backend keeps its records on its own infrastructure,
  /// and an empty list here must not read as nobody having paid.
  Response _entitlements(String method) {
    if (method != 'GET') _notAllowed();
    final DVBillingProvider? billing = const DVBilling().provider;
    final Map<String, Set<String>> grants =
        billing is DVLocalBillingProvider ? billing.grants : const <String, Set<String>>{};
    final List<LocalAnalyticsProvider> local = <LocalAnalyticsProvider>[
      for (final AnalyticsProvider provider in Analytics.providers)
        if (provider is LocalAnalyticsProvider) provider,
    ];
    final List<AnalyticsEvent> events = <AnalyticsEvent>[
      for (final LocalAnalyticsProvider provider in local) ...provider.events,
    ]..sort((AnalyticsEvent a, AnalyticsEvent b) => b.timestamp.compareTo(a.timestamp));
    return _reply(<String, Object?>{
      'billing': <String, Object?>{
        'kept': billing is DVLocalBillingProvider,
        'customers': <Object?>[
          for (final String customer in grants.keys.toList()..sort())
            <String, Object?>{
              'customer': customer,
              'entitlements': grants[customer]!.toList()..sort(),
            },
        ],
      },
      'events': <String, Object?>{
        'kept': local.isNotEmpty,
        'total': events.length,
        'recorded': <Object?>[
          for (final AnalyticsEvent event in events.take(50))
            <String, Object?>{
              'name': event.name,
              'at': event.timestamp.toUtc().toIso8601String(),
              'parameters': <String, String>{
                for (final MapEntry<String, Object> entry in event.parameters.entries)
                  entry.key: '${entry.value}',
              },
            },
        ],
      },
    });
  }

  // ---- policies ----------------------------------------------------------

  /// Every registered policy, and the models with a sync channel and a codec.
  ///
  /// A policy that was never registered denies exactly like one that said
  /// no, and a model with no codec drops what arrives exactly like one whose
  /// updates have not come: the list is what tells them apart.
  Response _policies(String method) {
    if (method != 'GET') _notAllowed();
    return _reply(<String, Object?>{
      'policies': dvStudioPolicyNames(const DVAuthAuthorization().registeredPolicies),
      'synced': <String>[
        for (final Type type in DVModelSync.syncedTypes) '$type',
      ]..sort(),
      'decodable': DVModelSync.decodableNames.toList()..sort(),
    });
  }

  // ---- backups -----------------------------------------------------------

  /// The Backups screen: list, back up now, check one, stage a restore,
  /// change the schedule, and restart a supervised server to finish a
  /// restore.
  Future<Response> _backupsAt(
      Request request, String method, List<String> path) async {
    if (path.isEmpty) {
      if (method == 'GET' || method == 'HEAD') {
        return _reply(await dvStudioBackupsReport());
      }
      if (method != 'POST') _notAllowed();
      _requireBackups();
      final DVBackupSnapshot snapshot = await _backupStep(DVBackupRuntime.backUpNow);
      return _reply(<String, Object?>{'id': snapshot.id}, status: 201);
    }
    if (path.length == 1 && path.first == 'settings') {
      if (method != 'PUT' && method != 'POST') _notAllowed();
      _requireBackups();
      try {
        final DVBackupSettings settings =
            await DVBackupRuntime.saveSettings(await _body(request));
        return _reply(<String, Object?>{'settings': settings.toJson()});
      } on FormatException catch (error) {
        throw _StudioRefusal(400, 'bad_settings', error.message);
      }
    }
    if (path.length == 1 && path.first == 'restart') {
      if (method != 'POST') _notAllowed();
      if (!DVBackupRuntime.canRestart) {
        throw _StudioRefusal(409, 'no_supervisor',
            'This server is not run by a supervisor that would start it '
            'again, so it is not stopped from here. Restart it the way it '
            'was started.');
      }
      // After the answer is on its way: a supervisor starts the server
      // again, and the start switches the staged restore in.
      Timer(const Duration(milliseconds: 500), () => exit(75));
      return _reply(<String, Object?>{'restarting': true}, status: 202);
    }
    if (path.length == 2 && (path[1] == 'verify' || path[1] == 'restore')) {
      if (method != 'POST') _notAllowed();
      _requireBackups();
      if (path[1] == 'verify') {
        final DVBackupCheck check =
            await _backupStep(() => DVBackupRuntime.verify(path.first));
        return _reply(<String, Object?>{
          'id': check.id,
          'ok': check.ok,
          'problems': check.problems,
        });
      }
      final DVBackupRestore restore =
          await _backupStep(() => DVBackupRuntime.stageRestore(path.first));
      return _reply(<String, Object?>{
        'pendingRestore': restore.id,
        'canRestart': DVBackupRuntime.canRestart,
      });
    }
    throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
  }

  void _requireBackups() {
    if (!DVBackupRuntime.isInstalled) {
      throw _StudioRefusal(503, 'no_backups',
          'This server was built without backups.');
    }
  }

  Future<T> _backupStep<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on DVBackupException catch (error) {
      throw _StudioRefusal(409, 'backup', error.message);
    }
  }

  // ---- grants ------------------------------------------------------------

  DVAccountDirectory? get _directory =>
      _accounts ?? DVAuthEndpoints.accountDirectory;

  Future<Response> _grantsAt(Request request, String method) async {
    switch (method) {
      case 'GET':
        return _grants(request);
      case 'POST':
        return _grant(request);
      case 'DELETE':
        return _revoke(request);
    }
    _notAllowed();
  }

  Future<Response> _grants(Request request) async {
    final List<DVStudioGrant> grants = await DVStudioGrants(_database).list();
    final String? you = await _caller(request);
    final DVAccountDirectory? directory = _directory;
    return _reply(<String, Object?>{
      'grants': <Object?>[
        for (final DVStudioGrant grant in grants)
          <String, Object?>{
            'userId': grant.userId,
            if (await _emailOf(directory, grant.userId) case final String email)
              'email': email,
            'tenant': grant.tenant,
            'grantedAt': grant.grantedAt.toIso8601String(),
            if (grant.userId == you) 'you': true,
          },
      ],
    });
  }

  static Future<String?> _emailOf(
      DVAccountDirectory? directory, String userId) async {
    if (directory == null) return null;
    try {
      return (await directory.userById(userId))?.email;
    } on Object {
      // Listed by id when the provider cannot say.
      return null;
    }
  }

  /// Grants the account the body names, by address or by id.
  Future<Response> _grant(Request request) async {
    final Map<String, Object?> body = await _body(request);
    final String account = '${body['account'] ?? ''}'.trim();
    if (account.isEmpty) {
      throw _StudioRefusal(
          400, 'bad_account', 'Name the account by its address or its id.');
    }
    final String tenant = _tenantOf(body['tenant']);
    final DVAccountDirectory? directory = _directory;
    final String userId;
    String? email;
    if (account.contains('@')) {
      // By address only where somebody can say whose address it is: a grant
      // to a string that is no account's id opens Studio to nobody, and
      // looks as if it had worked.
      if (directory is! DVAccountLookup) {
        throw _StudioRefusal(
          400,
          'no_lookup',
          'This application\'s accounts cannot be found by address. Grant '
              'the account id instead.',
        );
      }
      final AuthUser? user =
          await (directory as DVAccountLookup).userByEmail(account);
      if (user == null) {
        throw _StudioRefusal(
          404,
          'no_account',
          'Nobody has signed up with $account. They sign up to the '
              'application first, then are granted.',
        );
      }
      userId = user.id;
      email = user.email;
    } else {
      if (directory != null) {
        final AuthUser? user = await directory.userById(account);
        if (user == null) {
          throw _StudioRefusal(
              404, 'no_account', 'No account has the id $account.');
        }
        email = user.email;
      }
      userId = account;
    }
    final DVStudioGrants grants = DVStudioGrants(_database);
    await grants.grant(userId, tenant: tenant);
    _note
      ?..object = userId
      ..summary = 'Gave ${email ?? userId} access to Studio on tenant $tenant.';
    return _reply(<String, Object?>{
      'userId': userId,
      'email': ?email,
      'tenant': tenant,
    }, status: 201);
  }

  /// Takes a grant away. Revoking your own, or the last one on a tenant, is
  /// refused until the request confirms it: either can leave the person
  /// doing it, or everybody, unable to open Studio again except from the
  /// command line.
  Future<Response> _revoke(Request request) async {
    final Map<String, String> query = request.url.queryParameters;
    final String userId = (query['userId'] ?? '').trim();
    if (userId.isEmpty) {
      throw _StudioRefusal(400, 'bad_account', 'Name the userId to revoke.');
    }
    final String tenant = _tenantOf(query['tenant']);
    final bool confirmed = query['confirm'] == 'true';
    final DVStudioGrants grants = DVStudioGrants(_database);
    if (!await grants.isGranted(userId, tenant: tenant)) {
      throw _StudioRefusal(
          404, 'not_found', '$userId holds no grant on tenant $tenant.');
    }
    if (!confirmed) {
      final int onTenant = (await grants.list())
          .where((DVStudioGrant g) => g.tenant == tenant)
          .length;
      if (onTenant <= 1) {
        throw _StudioRefusal(
          409,
          'confirm_last',
          'This is the last grant on tenant $tenant. Once it is revoked '
              'nobody can open Studio there until somebody runs dartvel '
              'admin grant.',
        );
      }
      if (userId == await _caller(request)) {
        throw _StudioRefusal(
          409,
          'confirm_self',
          'This is your own grant. Once it is revoked you cannot open '
              'Studio again unless somebody grants you.',
        );
      }
    }
    await grants.revoke(userId, tenant: tenant);
    return _reply(<String, Object?>{'revoked': userId, 'tenant': tenant});
  }

  // ---- activity ----------------------------------------------------------

  static const Symbol _noteKey = #dartvelStudioActivityNote;

  /// What the handler answering this request knows about it that the path
  /// does not say: the key a new record was given, what changed.
  _ActivityNote? get _note => Zone.current[_noteKey] as _ActivityNote?;

  /// [run], then an Activity entry for it when it was a write that was
  /// accepted. Recording is best effort: [DVStudioActivity.record] never
  /// throws, so the answer is [run]'s whatever the log does.
  Future<Response> _noting(
    Request request,
    Future<Response> Function() run, {
    String? method,
    required List<String> path,
  }) async {
    final _ActivityNote note = _ActivityNote();
    final Response response = await runZoned(
      run,
      zoneValues: <Object?, Object?>{_noteKey: note},
    );
    final String verb = (method ?? request.method).toUpperCase();
    final DVDatabaseAdapter? adapter = database;
    if (adapter == null ||
        verb == 'GET' ||
        verb == 'HEAD' ||
        response.status < 200 ||
        response.status >= 300) {
      return response;
    }
    try {
      final DVStudioActivityEntry? entry =
          await _activityEntry(request, verb, path, note);
      if (entry != null) await DVStudioActivity(adapter).record(entry);
    } on Object catch (error) {
      DVObservability.logger.warn(
          'An Activity entry could not be made (${error.runtimeType}); the '
          'request carried on.');
    }
    return response;
  }

  /// The entry for an accepted write: what kind it was, which screen and
  /// object it is about, and one sentence -- from what the handler noted
  /// and, where it noted nothing, from the path.
  Future<DVStudioActivityEntry?> _activityEntry(
    Request request,
    String method,
    List<String> path,
    _ActivityNote note,
  ) async {
    if (path.isEmpty) return null;
    final Map<String, String> query = request.url.queryParameters;
    String? id(int index) => path.length > index ? path[index] : null;
    DVStudioActivityKind kind = DVStudioActivityKind.studioEdit;
    String screen = path.first;
    String? object = note.object;
    String summary;
    switch (path.first) {
      case 'models':
        final String model = id(1) ?? '';
        if (id(2) == 'records') {
          final String key = id(3) ?? note.object?.split('/').skip(1).join('/') ?? '';
          object = '$model/$key';
          switch (method) {
            case 'POST':
              kind = DVStudioActivityKind.recordCreated;
              summary = 'Added the $model record $key.';
            case 'DELETE':
              kind = DVStudioActivityKind.recordDeleted;
              summary = 'Deleted the $model record $key.';
            default:
              kind = DVStudioActivityKind.recordUpdated;
              summary = note.changes.isEmpty
                  ? 'Changed the $model record $key.'
                  : 'Changed ${note.changes.keys.join(', ')} of the $model record $key.';
          }
        } else {
          object = model;
          summary = id(2) == 'source'
              ? "Wrote the data model $model into the project's source."
              : method == 'DELETE'
                  ? 'Removed the data model $model.'
                  : 'Saved the data model $model.';
        }
      case 'pages':
        object ??= query['route'];
        if (method == 'DELETE') {
          summary = 'Removed the page ${object ?? ''}.';
        } else {
          kind = DVStudioActivityKind.publish;
          summary = 'Published the page ${object ?? ''}.';
        }
      case 'functions':
        object ??= query['name'];
        summary = method == 'DELETE'
            ? 'Removed the function ${object ?? ''}.'
            : 'Saved the function ${object ?? ''}.';
      case 'grants':
        screen = 'access';
        if (method == 'DELETE') {
          final String who = query['userId'] ?? '';
          object = who;
          kind = DVStudioActivityKind.accessRevoked;
          final String? email = await _emailOf(_directory, who);
          summary = 'Took Studio access away from ${email ?? who}.';
        } else {
          kind = DVStudioActivityKind.accessGranted;
          summary = note.summary ?? 'Gave ${object ?? 'an account'} access to Studio.';
        }
      case 'queues':
        object = id(2);
        summary = id(3) == 'discard'
            ? 'Discarded the failed task ${id(2) ?? ''}.'
            : 'Ran the failed task ${id(2) ?? ''} again.';
      case 'cache':
        object = null;
        summary = 'Refreshed everything cached under "${id(2) ?? ''}".';
      case 'repository':
        object = null;
        if (id(1) == 'sync') {
          kind = DVStudioActivityKind.publish;
          summary = "Sent Studio's changes to GitHub.";
        } else {
          kind = DVStudioActivityKind.settingChanged;
          summary = 'Connected a GitHub repository.';
        }
      case 'platforms':
        kind = DVStudioActivityKind.settingChanged;
        object = id(1);
        summary = id(1) == 'web'
            ? 'Changed the HTML every web page carries.'
            : 'Changed the ${id(1) ?? ''} platform settings.';
      case 'modules':
        final String module = id(1) ?? '';
        object = module;
        switch (id(2)) {
          case 'enable':
            kind = DVStudioActivityKind.moduleSwitched;
            summary = 'Turned the module $module on.';
          case 'disable':
            kind = DVStudioActivityKind.moduleSwitched;
            summary = 'Turned the module $module off.';
          case 'uninstall':
            kind = DVStudioActivityKind.moduleSwitched;
            summary = 'Removed the module $module and its data.';
          default:
            kind = DVStudioActivityKind.settingChanged;
            summary = 'Changed the settings of the module $module.';
        }
      case 'activity':
        kind = DVStudioActivityKind.settingChanged;
        object = null;
        summary = note.summary ?? 'Changed the Activity log settings.';
      default:
        summary = note.summary ?? 'Changed ${path.join('/')} in Studio.';
    }
    final String? userId = await _caller(request);
    return DVStudioActivityEntry(
      at: DVStudioActivity.clock().toUtc(),
      userId: userId,
      email: userId == null ? null : await _emailOf(_directory, userId),
      kind: kind,
      screen: screen,
      object: object,
      summary: summary,
      source: dvStudioTruncateAddress(DVAuthEndpoints.sourceOf(request)),
      changes: note.changes,
    );
  }

  /// Each field of [spec] whose value differs between [before] and [after]:
  /// what it was and what it became, values cut to a readable length, and a
  /// sensitive field only named.
  static Map<String, DVFieldChange> _changesBetween(
    DVStudioModelSpec spec,
    Map<String, Object?> before,
    Map<String, Object?> after,
  ) {
    Object? short(Object? value) {
      if (value == null || value is num || value is bool) return value;
      final String text = '$value';
      return text.length <= 200 ? text : '${text.substring(0, 199)}…';
    }

    // The differ a record's history uses, so the two never disagree about
    // what changed; only the length kept for the log is this screen's own.
    return <String, DVFieldChange>{
      for (final MapEntry<String, DVFieldChange> change in dvFieldChanges(
        before,
        after,
        fields: <String>[for (final DVStudioFieldSpec field in spec.fields) field.name],
        sensitive: <String>{
          for (final DVStudioFieldSpec field in spec.fields)
            if (field.sensitive || field.encrypted) field.name,
        },
      ).entries)
        change.key: change.value.redacted
            ? change.value
            : DVFieldChange(from: short(change.value.from), to: short(change.value.to)),
    };
  }

  /// Whether the caller may change how long the Activity log is kept: the
  /// owner, unless the application answered otherwise.
  Future<bool> _mayChangeActivitySettings(Request request) async {
    final String? userId = await _caller(request);
    final DVDatabaseAdapter? db = database;
    const DVAuthAuthorization authorization = DVAuthAuthorization();
    authorization.registerDeclaredAction(
      dvStudioActivitySettingsAction,
      (Object? caller, Object? _) => DVFirstRunOwner.mayActAsOwner(
          caller is String ? caller : null,
          database: db),
    );
    return authorization.canAction(userId, dvStudioActivitySettingsAction);
  }

  /// `GET activity?who=&kind=&object=&from=&to=&q=&page=&per=`: a page of
  /// the log, newest first, with the total.
  /// `GET activity/<id>`: one entry.
  /// `GET activity/export?format=csv|json&<filters>`: the filtered view as a
  /// download.
  /// `GET|PUT activity/settings`: how many days entries are kept; changing it
  /// is the owner's.
  Future<Response> _activityAt(
    Request request,
    String method,
    List<String> path,
  ) async {
    final DVStudioActivity activity = DVStudioActivity(_database);
    final Map<String, String> query = request.url.queryParameters;
    final DVStudioActivityFilter filter = DVStudioActivityFilter.fromQuery(query);
    final String mount = _mountOf(request);
    if (path.length == 1 && path.first == 'settings') {
      if (method == 'PUT') {
        if (!await _mayChangeActivitySettings(request)) {
          throw _StudioRefusal(403, 'forbidden',
              "Only the application's owner may change how long activity is kept.");
        }
        final Object? days = (await _body(request))['retentionDays'];
        final int? parsed = days is int ? days : int.tryParse('${days ?? ''}');
        if (parsed == null ||
            parsed < 1 ||
            parsed > DVStudioActivity.maxRetentionDays) {
          throw _StudioRefusal(400, 'bad_days',
              'Keep activity for a whole number of days from 1 to '
              '${DVStudioActivity.maxRetentionDays}.');
        }
        await activity.setRetentionDays(parsed);
        _note?.summary = 'Set the Activity log to keep entries for $parsed days.';
      } else if (method != 'GET' && method != 'HEAD') {
        _notAllowed();
      }
      return _reply(<String, Object?>{
        'retentionDays': await activity.retentionDays(),
        'canEdit': await _mayChangeActivitySettings(request),
      });
    }
    if (method != 'GET' && method != 'HEAD') _notAllowed();
    if (path.isEmpty) {
      final DVStudioActivityPage page = await activity.list(
        filter,
        page: int.tryParse(query['page'] ?? '') ?? 1,
        per: int.tryParse(query['per'] ?? '') ?? 50,
      );
      return _reply(<String, Object?>{
        'entries': <Object?>[
          for (final DVStudioActivityEntry entry in page.entries)
            entry.toJson(mount: mount),
        ],
        'total': page.total,
        'page': page.page,
        'per': page.per,
        'pages': page.pages,
        'filters': filter.toQuery(),
        'kinds': <Object?>[
          for (final DVStudioActivityKind kind in DVStudioActivityKind.values)
            <String, Object?>{'id': kind.id, 'label': kind.label},
        ],
        'retentionDays': await activity.retentionDays(),
        'canEdit': await _mayChangeActivitySettings(request),
      });
    }
    if (path.length == 1 && path.first == 'export') {
      final List<DVStudioActivityEntry> entries = await activity.all(filter);
      final String day =
          DVStudioActivity.clock().toUtc().toIso8601String().substring(0, 10);
      final bool csv = query['format'] != 'json';
      return Response(
        200,
        headers: Headers(<String, String>{
          ..._headers,
          'content-type': csv
              ? 'text/csv; charset=utf-8'
              : 'application/json; charset=utf-8',
          'content-disposition':
              'attachment; filename="activity-$day.${csv ? 'csv' : 'json'}"',
        }),
        body: Stream<List<int>>.value(utf8.encode(csv
            ? DVStudioActivity.toCsv(entries)
            : jsonEncode(<String, Object?>{
                'generatedAt': DVStudioActivity.clock().toUtc().toIso8601String(),
                'filters': filter.toQuery(),
                'entries': <Object?>[
                  for (final DVStudioActivityEntry entry in entries)
                    entry.toJson(mount: mount),
                ],
              }))),
      );
    }
    if (path.length == 1) {
      final DVStudioActivityEntry? entry = await activity.entry(path.first);
      if (entry == null) {
        throw _StudioRefusal(404, 'not_found', 'No activity entry ${path.first}.');
      }
      return _reply(entry.toJson(mount: mount));
    }
    throw _StudioRefusal(404, 'not_found', 'No such Studio endpoint.');
  }

  /// [rest]'s segments, decoded; a segment that does not decode is kept as
  /// it was sent (the request itself is refused for it further on).
  static List<String> _segmentsOf(String rest) => <String>[
        for (final String segment in rest.split('/'))
          if (segment.isNotEmpty)
            () {
              try {
                return Uri.decodeComponent(segment);
              } on ArgumentError {
                return segment;
              }
            }(),
      ];

  /// The mount this API is answered under, from the request's path: the
  /// part before `/api/`. Empty for a caller with no mount (Studio inside
  /// the application).
  static String _mountOf(Request request) {
    final String path = request.url.path;
    final int api = path.indexOf('/api/');
    return api <= 0 ? '' : path.substring(0, api);
  }

  static String _tenantOf(Object? value) {
    final String named = '${value ?? ''}'.trim();
    return named.isEmpty ? const DVTenants().currentTenant : named;
  }
}

/// The last [days] days of interaction counts in [database], for the
/// Analytics screen's server-rendered document; null when there is nothing
/// to read (no table yet, a database that refuses).
Future<Map<String, Object?>?> dvStudioAnalyticsReport(
  DVDatabaseAdapter database, {
  int days = 30,
}) async {
  try {
    return await DVInteractionStore(records: DVRecordAdapter.over(database))
        .report(days: days);
  } on Object {
    return null;
  }
}

/// What a handler noted about the write it answered, for its Activity entry.
class _ActivityNote {
  String? object;
  String? summary;
  Map<String, DVFieldChange> changes = const <String, DVFieldChange>{};
}

/// Every language of [text] with how much of it is written, for the
/// Translations screen's API and its server-rendered document.
Future<Map<String, Object?>> dvStudioTranslationsSummary(
  DVInterfaceText text,
) async {
  final DVCompiledCatalogues compiled = text.compiled;
  final List<String> added = await text.addedLocales();
  return <String, Object?>{
    'defaultLocale': compiled.defaultLocale,
    'locales': <Object?>[
      for (final String locale in await text.locales())
        await () async {
          final List<DVInterfaceTextEntry> entries = await text.entries(locale);
          return <String, Object?>{
            'locale': locale,
            'default': locale == compiled.defaultLocale,
            'compiled': compiled.messages.containsKey(locale),
            'added': added.contains(locale),
            'keys': entries.length,
            'missing': entries.where((DVInterfaceTextEntry e) => e.missing).length,
            'changed':
                entries.where((DVInterfaceTextEntry e) => e.change != null).length,
          };
        }(),
    ],
  };
}
