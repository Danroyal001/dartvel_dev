import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart'
    show
        DVModelAccess,
        DVStudioFieldSpec,
        DVStudioIndexSpec,
        DVStudioModelSpec,
        DVStudioStatusSpec;
import 'package:yaml/yaml.dart';
import 'package:file/local.dart';
import 'package:glob/glob.dart';
import 'package:path/path.dart' as p;
import '../adoption/adoption_build_checks.dart' show dvGeneratedPageRoutes;
import 'annotation_args.dart';
import 'device_model_generator.dart' show dvIsDeviceModelArgs;
import 'model_rule_constants.dart';
import 'model_rules.dart';
import 'model_field_defaults.dart';
import 'policy_classes.dart';
import 'primary_constructors.dart';
import 'server_models.dart';
import 'status_field.dart';
import 'public_pages.dart';
import 'record_columns.dart';
import 'tenant_column.dart';
import '../utils/helpers.dart';

/// Sort key for a field with no `@DVModel.pageOrder(n)`, so every ordered
/// field lands ahead of every unordered one regardless of the value used.
const int _unorderedPageField = 1 << 30;

/// A model's facts a relation needs from the model it points at.
class _ModelFacts {
  const _ModelFacts(this.key, this.tenantScoped, this.offline);

  final String key;
  final bool tenantScoped;
  final bool offline;
}

/// `Order.customerId` pointing at `Customer`: the relation Studio already
/// infers from the field's name, now carried through to queries, loading and
/// the database.
class _Relation {
  const _Relation({
    required this.source,
    required this.field,
    required this.property,
    required this.target,
    required this.targetKey,
    required this.nullable,
    required this.targetTenantScoped,
    required this.inverse,
    this.typed = false,
  });

  final String source;

  /// The field holding the key, such as `customerId`.
  final String field;

  /// What the source calls the related model, such as `customer`.
  final String property;

  final String target;
  final String targetKey;
  final bool nullable;
  final bool targetTenantScoped;

  /// True when the field's type is the related model itself (`final Customer
  /// customer`): the column holds its key and every read loads it. False for a
  /// key field (`customerId`), which the model reads through `order.customer`.
  final bool typed;

  /// What the target calls the models that point at it, such as `orders`, or
  /// null when that name would be ambiguous or clash with a field.
  final String? inverse;
}

class ModelGenerator {
  /// Generates every data model, and answers the class names of those
  /// declared `@DVModel(capture: true)`, which the build checks
  /// `dartvel.capture` against (`DV-CDC-008`).
  static Future<Set<String>> generate({
    required String root,
    required String pkgName,
    /// Accepted and not written anywhere. A build id in generated files
    /// rewrote every file on every build.
    String? buildId,
    Set<String> takenRoutes = const <String>{},
  }) async {
    final String searchTuningSrc = _searchTuningSource(root);
    // The models the application declares a view policy for, wherever the
    // class is -- including one only the client can load. The server's page
    // resolver is told, so it refuses rather than read a policy it cannot
    // load as no policy at all.
    final Set<String> viewPolicies = _viewPolicyResources(root);
    // Null for an ordinary application. Set only when this project is
    // itself a Dartvel module, in which case its models resolve their table
    // and their database through whatever mounted it.
    final String? ownModuleId = _ownModuleId(root);
    // The page each model's records are shown on, where a page says so with
    // `@DVPage(record: Model)`: where a workflow model's draft is previewed.
    final Map<String, String> recordPages = _recordPages(root);
    final modelsDir = Directory(p.join(root, 'lib', 'models'));
    final fs = const LocalFileSystem();
    // Always '/': a glob separator is not a host path separator, and a
    // backslash is glob's escape character. p.join here matched nothing on
    // Windows, so models.g.dart came out empty and every model type was
    // undefined hundreds of lines away.
    // Every table this project declares, with the statement that creates
    // it, for `dartvel db migrate`.
    //
    // Written by the generator rather than rebuilt by the command, because a
    // second parser deciding what a table's columns are is how the migration
    // comes to create one shape and the queries to read another, with
    // neither side noticing. The statement here is the same string the model
    // carries as createTableSql.
    final schemaTables = <Map<String, Object?>>[];
    // A module's own tables, written down for the application that mounts it
    // (whose server makes them); a module places none itself.
    final moduleTables = <Map<String, Object?>>[];

    // Which tables carry the tenant column, for the check that refuses
    // a raw query reading across every tenant. The database layer has no
    // idea what a model is, so the only place that knows has to say so.
    final scopedTables = <String>{};
    // Every model's sensitive field names, for DV.log's redaction: the
    // logger cannot redact a field nothing told it about.
    final sensitiveLogFields = <String>{};

    // The currency every declared nativePrice is in. Read once: a model
    // cannot have its own, because a catalogue priced in three currencies is
    // three numbers nobody can add together.
    final String? nativeCurrency = _nativeCurrency(root);
    final glob = Glob('lib/models/**.dart');
    final files = <File>[];
    if (modelsDir.existsSync()) {
      for (final entity in glob.listFileSystemSync(
        fs,
        root: root,
        followLinks: false,
      )) {
        if (entity is File) {
          files.add(File(entity.path));
        }
      }
    }
    // A listing comes back in whatever order the filesystem keeps, and the
    // models are written in the order they are read.
    files.sort((File a, File b) => a.path.compareTo(b.path));

    final sb = StringBuffer();
    // The public pages' specs, for the backend that cannot import this file.
    final List<String> pageSpecs = <String>[];
    // Where each model's records are, for Studio on the same backend.
    final List<String> studioSpecs = <String>[];
    // The same specs as data, for a development server that has no
    // generated code to import: `dartvel dev --release`.
    final List<Map<String, Object?>> studioManifest = <Map<String, Object?>>[];
    sb.writeln("import 'dart:async';");
    sb.writeln("import 'dart:convert' as convert;");
    sb.writeln("import 'dart:core';");
    sb.writeln("import 'dart:core' as core;");
    sb.writeln("import 'dart:math' as math;");
    sb.writeln();
    sb.writeln("import 'package:flutter/widgets.dart';");
    sb.writeln("import 'package:dartvel_core/dartvel.dart';");
    // Publishing a change and embedding a record are the framework's own
    // work, and this file is the framework doing it. An application sees the
    // members these back -- Model.changes, Model.semanticSearch -- and never
    // the machinery, which is why it is not in dartvel.dart.
    sb.writeln("import 'package:dartvel_core/framework.dart';");
    sb.writeln("import 'package:dartvel_flutter/dartvel_flutter.dart';");
    sb.writeln();
    sb.writeln('/// Reads a numeric column. The generated columns have TEXT');
    sb.writeln('/// affinity, which coerces bound numbers to strings.');
    sb.writeln('num _dvAsNum(Object? value) =>');
    sb.writeln('    value is num ? value : num.parse(value.toString());');
    sb.writeln();
    sb.writeln('/// Reads a timestamp. JSON has no date type, so a value that');
    sb.writeln('/// has been through jsonEncode arrives as the ISO string');
    sb.writeln('/// [toJson] wrote; one that has not is still a DateTime.');
    sb.writeln('DateTime _dvAsDateTime(Object? value) => value is DateTime');
    sb.writeln('    ? value');
    sb.writeln('    : value is num');
    sb.writeln('        ? DateTime.fromMillisecondsSinceEpoch(value.toInt())');
    sb.writeln('        : DateTime.parse(value.toString());');
    sb.writeln();
    sb.writeln('/// Reads a list, a map or a nested model. Decoded JSON gives');
    sb.writeln('/// untyped lists and maps, which no cast turns into a');
    sb.writeln('/// List<String> or a Map<String, Status>; a storage column');
    sb.writeln('/// may hold the same value as its JSON text.');
    sb.writeln('Object? _dvAsJson(Object? value) =>');
    sb.writeln('    value is String ? convert.jsonDecode(value) : value;');

    if (ownModuleId != null) {
      // This project is a module, so every statement below resolves its
      // table and its database through whatever mounted it. Unmounted --
      // the module running on its own, or its own tests -- that resolves to
      // the plain name in the configured database, which is what keeps a
      // module testable without a parent.
      sb.writeln();
      sb.writeln('/// How this module reaches its data, given how it was');
      sb.writeln('/// mounted. See DVModuleData.');
      sb.writeln("const DVModuleData _dvModule = DVModuleData('$ownModuleId');");
    }

    final classesGenerated = <String>[];
    final Set<String> captured = <String>{};
    final DVRuleConstants ruleConstants = DVRuleConstants(root: root, packageName: pkgName);

    // What Studio needs to know about a field beyond its type: the values an
    // enum declared among the models can take, and which declared model a
    // field such as accountId points at. Read up front, because a field can
    // name a model declared in a file read after its own.
    final Map<String, List<String>> studioEnums = <String, List<String>>{};
    final Set<String> studioModelNames = <String>{};
    for (final file in files) {
      final String text = dvDesugarPrimaryConstructors(await file.readAsString());
      studioEnums.addAll(dvStudioEnumValues(text));
      // Only a file that declares a model has its enums copied. Any other
      // file under lib/models is the application's own code, imported as
      // it is: a copy would be a second type of the same name, and a file
      // importing the barrel and that file would no longer compile.
      if (RegExp(r'@DVModel\b')
          .hasMatch(dvMaskAnnotationArgs(text, 'DVModel'))) {
        for (final declaration in dvModelEnumDeclarations(text)) {
          sb.writeln(declaration);
        }
      }
      for (final RegExpMatch m in RegExp(
        r'@DVModel\b[\s\S]*?class\s+_([A-Za-z0-9_]+)\b',
      ).allMatches(dvMaskAnnotationArgs(text, 'DVModel'))) {
        studioModelNames.add(m.group(1)!);
      }
    }

    // Relations are read up front for the same reason: the model a field
    // points at may be declared in a file read after its own.
    final List<_Relation> relations = await _collectRelations(
      files,
      studioModelNames,
      ownModuleId,
    );

    for (final file in files) {
      final content = dvDesugarPrimaryConstructors(await file.readAsString());
      // Scan for @DVModel(...) classes.
      //
      // Matched against a copy whose annotation arguments are blanked to
      // spaces, because `[^)]*` stops at the first close parenthesis and a
      // string argument can contain one -- `schemaType: 'Product (beta)'`.
      // The model was then not discovered at all: no generated class, no
      // table, no admin row, on a build that succeeded. Blanking keeps every
      // offset, so the arguments are read back out of `content` itself.
      final masked = dvMaskAnnotationArgs(content, 'DVModel');
      final classMatches = RegExp(
        r'@DVModel\s*\(([^)]*)\)\s*(?:@pragma\([^)]*\)\s*)*class\s+([A-Za-z0-9_]+)\b',
        dotAll: true,
      ).allMatches(masked);
      for (final match in classMatches) {
        final modelArgs =
            dvAnnotationArgs(content.substring(match.start), 'DVModel') ?? '';
        final sourceClassName = match.group(2)!;
        if (dvIsDeviceModelArgs(modelArgs)) {
          final String where = p.relative(file.path, from: root).replaceAll(r'\', '/');
          throw StateError(
            'Dartvel: $where declares $sourceClassName with storage: DVModelStorage.device. '
            'A model kept on the visitor\'s device has no table, so it is declared outside lib/models '
            '(lib/settings/, say), where the database scanners do not read. Move it there.',
          );
        }
        if (!sourceClassName.startsWith('_')) {
          throw StateError(
            'Dartvel model generation inputs must be private. Rename '
            '$sourceClassName to _$sourceClassName and reference the generated '
            '$sourceClassName type from dartvel_client/dartvel_client.dart.',
          );
        }
        final className = sourceClassName.substring(1);
        final constructorPrefix = RegExp(
          '\\bconst\\s+${RegExp.escape(sourceClassName)}\\s*\\(',
        ).hasMatch(content)
            ? 'const '
            : '';
        final isSearchableModel = modelArgs.contains(
          RegExp(r'\bsearchable\s*:\s*true\b'),
        );
        // Page-generation options feed the generated Model.Page component and
        // public static-path metadata.
        final pageDataModeMatch = RegExp(
          r'\bpageDataMode\s*:\s*DVModelPageDataMode\.([A-Za-z0-9_]+)',
        ).firstMatch(modelArgs);
        final pageDataMode = pageDataModeMatch?.group(1) ?? 'auto';
        // The schema.org type the public page is, declared rather than
        // guessed from the model's name.
        final schemaType = RegExp(r'''\bschemaType\s*:\s*['"]([A-Za-z0-9_]+)['"]''')
            .firstMatch(modelArgs)
            ?.group(1);
        // The favicon this model's pages wear. A path rather than an
        // identifier, so the pattern takes anything up to the quote that
        // ends it.
        final favicon = RegExp("\\bfavicon\\s*:\\s*['\"]([^'\"]+)['\"]")
            .firstMatch(modelArgs)
            ?.group(1);
        final tableName = '${className.toLowerCase()}s';
        // How this model's statements name their table, and where they send
        // them. An application names the table and uses the application's
        // database. A module asks its own registration, because the mode is
        // the parent's decision and this code was generated before there was
        // a parent: `store_orders` in the application's database, `orders` in
        // one of the module's own, or a refusal when the module's data is
        // somewhere else entirely.
        final String tableRef = ownModuleId == null
            ? "\${dvTenantTable('$tableName')}"
            : "\${_dvModule.table('$tableName')}";
        // The same table, as a Dart expression rather than a fragment of a
        // SQL string: a spec field and a getter need the value, not an
        // interpolation.
        // The plain name here, not the tenant-resolved one. This value is
        // stored -- in a const page-spec list and in a getter -- and a
        // resolved name that is stored is the first tenant's answer handed
        // to everybody afterwards, which is a worse leak than not resolving
        // it at all. The page resolver resolves it per request instead.
        final String tableExpr = ownModuleId == null
            ? "'$tableName'"
            : "_dvModule.table('$tableName')";
        classesGenerated.add(className);

        // Whether this model's rows belong to a tenant.
        //
        // DVTenantIsolation.sharedDatabase is "one database, one schema, rows
        // scoped by a tenant column". Resolution was real and the column was
        // not -- the word tenant appeared nowhere in this file and nowhere in
        // any database adapter -- so every generated query returned every
        // tenant's rows on the strategy the specification lists first.
        //
        // Opt in per model. A single-tenant application should not carry a
        // column it never reads, and a table deliberately shared across
        // tenants -- a currency list, a country table -- would be broken by a
        // predicate it never asked for.
        // This model's own arguments, not the file's. Read from the whole
        // file, one tenant-scoped model made every model beside it
        // tenant-scoped -- and the symptom is not a leak but the opposite:
        // a currency table written before the column existed has rows
        // belonging to no tenant, so every one of them disappears for every
        // tenant. Which is the case named two comments above as the reason
        // this is opt-in at all.
        final bool tenantScoped =
            RegExp(r'\btenantScoped\s*:\s*true\b').hasMatch(modelArgs);

        // @DVModel(history: DVHistory(...)): the change log the record table
        // writes with every change. Refused when it cannot be read, because a
        // history the generator skipped is a log that is silently never kept.
        String? historyArg;
        for (final String part in dvSplitArgs(modelArgs)) {
          final RegExpMatch? named =
              RegExp(r'^\s*history\s*:(?!:)([\s\S]*)$').firstMatch(part);
          if (named != null) historyArg = named.group(1)!.trim();
        }
        final history = dvHistoryArg(
          historyArg,
          (String message) =>
              throw StateError('Dartvel: $sourceClassName: $message.'),
        );

        // @DVModel(version: false) and @DVModel(softDelete: true). Read as
        // literals and refused otherwise: the generator reads text, and an
        // expression it skipped would be a model that checks versions, or
        // deletes rows, when its declaration says it does not.
        bool flagArg(String name, bool fallback) {
          bool? value;
          for (final String part in dvSplitArgs(modelArgs)) {
            final RegExpMatch? named =
                RegExp('^\\s*$name\\s*:(?!:)([\\s\\S]*)\$').firstMatch(part);
            if (named == null) continue;
            final String raw = named.group(1)!.trim();
            if (raw != 'true' && raw != 'false') {
              throw StateError(
                'Dartvel: $sourceClassName: $name: $raw is not true or false. '
                'Write the literal, which the generator reads.',
              );
            }
            value = raw == 'true';
          }
          return value ?? fallback;
        }

        final bool versioned = flagArg('version', true);
        final bool softDelete = flagArg('softDelete', false);
        // @DVModel(capture: true): every write lands in the process's
        // configured log. The model already declares its table, key, columns
        // and sensitive fields here, so the log is the only thing left to
        // hand it -- and handing it is what nobody could do before.
        final bool capture = flagArg('capture', false);
        if (capture) captured.add(className);
        // @DVModel(workflow: true): records go through the content workflow,
        // which the server and Studio read from the spec below.
        final bool workflow = flagArg('workflow', false);

        // Same reasoning for the semantic index. Building one by hand meant
        // restating the id, the fields, the loader, the sensitive set and the
        // JSON that are already declared a few lines above the annotation,
        // and then remembering to index each record after saving it.
        final bool semantic = flagArg('semantic', false);

        // @DVModel(offline: DVConflict.lastWriteWins). Same reasoning again:
        // the local store and the server side of replay each needed a
        // DVRecordTable written out by hand, so one model's table, key and
        // columns were stated three times and drifted on the first new field.
        final RegExpMatch? offlineMatch = RegExp(
          r'\boffline\s*:\s*DVConflict\.([A-Za-z0-9_]+)',
        ).firstMatch(modelArgs);
        final String? offlineStrategy = offlineMatch?.group(1);
        // The name the replay route knows the model by: the spec's id, which
        // carries the module a module's model belongs to.
        final String offlineId =
            ownModuleId == null ? className : '$ownModuleId.$className';
        if (offlineStrategy == 'ask') {
          // There is nobody to ask on a device with no network, so this
          // could only fail where it is hardest to see. Stop the build.
          throw StateError(
            'Dartvel: $sourceClassName: offline: DVConflict.ask cannot work '
            'offline, because a write made with no network has nobody to '
            'ask. Name lastWriteWins, firstWriteWins or merge.',
          );
        }
        if (offlineMatch == null &&
            RegExp(r'\boffline\s*:').hasMatch(modelArgs)) {
          throw StateError(
            'Dartvel: $sourceClassName: offline: must be a DVConflict '
            'literal, which the generator reads.',
          );
        }

        // @DVModel(local: true): the records live on this device and nowhere
        // else. Nothing is queued, so the contradictory declarations are
        // refused here rather than doing one of them silently.
        final bool local = flagArg('local', false);
        if (local) {
          if (offlineStrategy != null) {
            throw StateError(
              'Dartvel: $sourceClassName: local: true and offline: cannot be '
              'declared together. offline: keeps a copy of a server\'s rows '
              'and queues writes for it; local: true has no server.',
            );
          }
          if (tenantScoped) {
            throw StateError(
              'Dartvel: $sourceClassName: local: true and tenantScoped: true '
              'cannot be declared together. A tenant is a server\'s idea and '
              'a device has one owner.',
            );
          }
          if (capture) {
            throw StateError(
              'Dartvel: $sourceClassName: local: true and capture: true '
              'cannot be declared together. Change capture is the server\'s '
              'log, and a local model never reaches a server.',
            );
          }
          if (workflow) {
            throw StateError(
              'Dartvel: $sourceClassName: local: true and workflow: true '
              'cannot be declared together. The workflow publishes records '
              'on the server, and a local model never reaches one.',
            );
          }
        }

        // billable and nativePrice, which the specification writes as
        //
        //     @DVModel(billable: true, nativePrice: 100)
        //
        // and which were read by nothing. Both were declared on the
        // annotation and unit tested for holding the value they were given,
        // so a model marked billable generated exactly what an unbillable
        // one did and 100 was a number in a file.
        final bool billable =
            RegExp(r'\bbillable\s*:\s*true\b').hasMatch(modelArgs);
        final RegExpMatch? priceMatch =
            RegExp(r'\bnativePrice\s*:\s*(-?\d+)').firstMatch(modelArgs);
        final int? nativePrice =
            priceMatch == null ? null : int.parse(priceMatch.group(1)!);

        if (nativePrice != null && !billable) {
          // Silently ignoring it means a price that never applies, on a
          // model somebody priced deliberately.
          throw StateError(
            'Dartvel: $sourceClassName declares nativePrice but not '
            'billable: true. A price on a model nothing can charge for is '
            'never read. Add billable: true, or remove the price.',
          );
        }
        if (nativePrice != null && nativePrice < 0) {
          throw StateError(
            'Dartvel: $sourceClassName declares a negative nativePrice. A '
            'price is what something costs; a refund is a different '
            'operation.',
          );
        }
        if (nativePrice != null && nativeCurrency == null) {
          // A hundred of what? Emitting a price under a guessed currency is
          // the failure that looks exactly like the feature working.
          throw StateError(
            'Dartvel: $sourceClassName declares nativePrice: $nativePrice '
            'and the project sets no dartvel.nativeCurrency, so there is no '
            'currency for it to be in. Add nativeCurrency: USD (or whichever '
            'it is) under the dartvel: key in pubspec.yaml.',
          );
        }

        // Field annotations stack: a field can carry both
        // @DVModel.sensitiveField() and @DVModel.searchableField(), and a
        // pattern written expecting to sit directly above the declaration
        // misses whichever one ends up second. Each pattern below skips any
        // other annotations standing between itself and the `final`.
        const String otherAnnotations =
            r'(?:@[A-Za-z0-9_.]+\s*\([^)]*\)\s*)*';

        // Primary constructors have been desugared. Keep initializer/formal
        // defaults as well as the type and name, scoped to this model.
        final fields = dvModelFields(content, sourceClassName);
        // What stands in this model's own class. A field annotation is read
        // from here, not from the whole file: a file can declare several
        // models, and an annotation over one model's field is not another's.
        final String classBody = dvModelClassBody(content, sourceClassName);
        final searchableFields = <Map<String, String>>[];
        // Canonical form is @DVModel.searchableField(); the bare @DVSearchable
        // spelling is still accepted while it remains deprecated.
        final searchableFieldRegex = RegExp(
          r'@(?:DVModel\.searchableField|DVSearchable)\s*\(\s*\)\s*'
          '${otherAnnotations}final\\s+(.+?)\\s+([A-Za-z0-9_]+)\\s*(?:=|;)',
          dotAll: true,
        );
        for (final m in searchableFieldRegex.allMatches(classBody)) {
          searchableFields.add({'type': m.group(1)!, 'name': m.group(2)!});
        }
        // A searchable model is kept in its search engine by saving it, for
        // any provider the engine can be written to through.
        final bool searchIndexed =
            isSearchableModel || searchableFields.isNotEmpty;
        // Fields marked @DVModel.sensitiveField(...): excluded from public
        // serialization and generated display by default. The deprecated
        // @DVSensitiveModelField spelling is still accepted.
        // What each value has to meet, which fields no two records share,
        // the indexes and who may use the data: the rules Studio and the
        // data API check writes against, from the same annotations Studio
        // writes a designed model out with.
        final Map<String, Map<String, Object?>> fieldRules =
            dvModelFieldRules(classBody);
        // What each field declares beyond those five: the rules list, the label
        // and the messages, as the source they were written as.
        // A constant a rule names is reached through an import of the
        // library declaring it, since this file copies the model, not imports it.
        final Map<String, DVFieldValidationSource> validationSources = <String, DVFieldValidationSource>{
          for (final MapEntry<String, DVFieldValidationSource> entry in dvModelValidationSources(classBody).entries)
            entry.key: DVFieldValidationSource(
              rules: entry.value.rules == null
                  ? null
                  : ruleConstants.reach(entry.value.rules!, modelFile: file, source: content, field: entry.key),
              label: entry.value.label,
              messages: entry.value.messages == null
                  ? null
                  : ruleConstants.reach(entry.value.messages!, modelFile: file, source: content, field: entry.key),
            ),
        };
        final bool declaresRuleList = validationSources.values.any(
          (DVFieldValidationSource s) => s.rules != null || s.messages != null || s.label != null,
        );
        final bool declaresAnyRule = declaresRuleList ||
            fieldRules.values.any(
              (Map<String, Object?> r) => r.keys.any((String k) => k != 'unique'),
            );
        final List<({List<String> fields, bool unique})> modelIndexes =
            dvModelIndexes(modelArgs);
        final Map<String, String>? modelAccess = dvModelAccess(modelArgs);
        // The declared access, as the argument every generated check passes:
        // GraphQL, the page and the page resolver all ask dvModelActionAllowed
        // with it, the question the data API asks.
        final String accessArgument = modelAccess == null
            ? ''
            : ', access: const DVModelAccess(${modelAccess.entries.map((MapEntry<String, String> e) => '${e.key}: DVAccess.${e.value}').join(', ')})';
        final sensitiveFieldNames = <String>{};
        // Fields opted back into generated forms with
        // @DVModel.sensitiveField(showInForms: true).
        //
        // showInAdmin still gates nothing, and the reason has changed. It
        // used to be that there was no generated admin; there is one now,
        // and Model.Admin() renders this same generated form -- so a
        // sensitive field is already excluded from the admin by the form
        // that builds it, and showInAdmin has no separate set to gate.
        //
        // Making it mean something needs a second set of controls, admin
        // only, so that a field can be visible to an operator and not in an
        // application's own form. That is a real distinction and nobody has
        // asked for it, so it is recorded as absent rather than guessed at:
        // a flag that silently does what showInForms does would be worse
        // than one that does nothing, because it would look like the
        // narrower permission was being honoured.
        final sensitiveFormFields = <String>{};
        // Fields declared @DVModel.sensitiveField(encrypted: true). The value
        // is sealed by DVFieldEncryption on its way into the row and opened
        // on its way back out, under a keyring that only the server process
        // environment supplies.
        final encryptedFieldNames = <String>{};
        final sensitiveFieldRegex = RegExp(
          r'@(?:DVModel\.sensitiveField|DVSensitiveModelField)\s*\(([^)]*)\)\s*'
          '${otherAnnotations}final\\s+(.+?)\\s+([A-Za-z0-9_]+)\\s*(?:=|;)',
          dotAll: true,
        );
        for (final m in sensitiveFieldRegex.allMatches(classBody)) {
          final args = m.group(1)!;
          final type = m.group(2)!.trim();
          final name = m.group(3)!;
          sensitiveFieldNames.add(name);
          if (RegExp(r'\bshowInForms\s*:\s*true\b').hasMatch(args)) {
            sensitiveFormFields.add(name);
          }
          if (RegExp(r'\bencrypted\s*:\s*true\b').hasMatch(args)) {
            // A ciphertext is text. Encrypting an int would hand the model
            // back a String where its constructor wants a number, and the
            // failure would land at run time in generated code the developer
            // did not write, so it is refused here where the declaration is.
            if (type != 'String' && type != 'String?') {
              throw StateError(
                'Field "$name" on $sourceClassName is $type and declares '
                '@DVModel.sensitiveField(encrypted: true). Field encryption '
                'produces text, so only String and String? can carry it. '
                'Store the value as a String, or drop `encrypted: true`.',
              );
            }
            encryptedFieldNames.add(name);
          }
        }
        // A field whose type is another data model is a relationship: the
        // column holds the related model's key, the database has a foreign
        // key on it, and reading loads the model. `@DVModel.embedded()` keeps
        // the old storage (the model as JSON text in the record).
        final Map<String, _Relation> referenceFields = <String, _Relation>{
          for (final _Relation r in relations)
            if (r.source == className && r.typed) r.field: r,
        };
        for (final _Relation r in referenceFields.values) {
          stderr.writeln(
            'dartvel: DV-REL-001 $className.${r.field} (${r.target}) is a '
            'relationship: its column holds ${r.target}\'s key, with a foreign '
            'key, and reading $className loads the ${r.target}. Before '
            'relationships it was stored inside the record as JSON. To keep '
            'that, mark it @DVModel.embedded(); `dartvel migrate-code --apply` '
            'does so for every such field in the project.',
          );
        }

        // Whether this model gets a page per record, keyed by what, and which
        // fields no page may show: every model does unless it opts out, and
        // the router and the static-path manifest read the same decision.
        final DVPublicPages publicPages = DVPublicPages.of(
          className: className,
          modelArgs: modelArgs,
          fields: <DVPublicPagesField>[
            for (final Map<String, String> f in fields)
              (type: f['type']!, name: f['name']!),
          ],
          sensitive: sensitiveFieldNames,
          takenRoutes: takenRoutes,
        );
        final bool generatesPublicPages = publicPages.generates;
        if (publicPages.skipped case final String note) {
          stderr.writeln('dartvel: $note');
        }
        // The page's protected fields: sensitive ones and those naming the
        // privacy subject, every field for a row that is a person. Shown on
        // the page to a viewer the viewSensitive policy admits, and nowhere
        // else a page reaches.
        final Set<String> protectedFields = publicPages.protectedFields;

        // Generated model pages compose fields semantically rather than
        // dumping them in declaration order. These field annotations override
        // what the composition would otherwise infer, and live under the
        // DVModel parent like @DVModel.sensitiveField() rather than standing
        // alone.
        String? singleAnnotatedField(String constructor) {
          final match = RegExp(
            '@DVModel\\.$constructor\\s*\\(\\s*\\)\\s*'
            '${otherAnnotations}final\\s+.+?\\s+([A-Za-z0-9_]+)\\s*(?:=|;)',
            dotAll: true,
          ).firstMatch(classBody);
          return match?.group(1);
        }

        // A protected field is never the page's image, title or content,
        // whatever it is annotated as: those are what the head, the
        // structured data and the crawler text are made from.
        String? unprotected(String? name) =>
            name == null || protectedFields.contains(name) ? null : name;
        final featuredImageField =
            unprotected(singleAnnotatedField('featuredImage'));
        final pageTitleField = unprotected(singleAnnotatedField('pageTitle'));
        // @DVModel.statusField(...): the field Studio counts what waits by
        // and puts one-click actions on.
        final modelStatusField = dvModelStatusField(
          classBody,
          otherAnnotations: otherAnnotations,
          refuse: (String message) =>
              throw StateError('Dartvel: $sourceClassName: $message.'),
        );
        final mainContentField =
            unprotected(singleAnnotatedField('mainContent'));
        // The number Studio's Data table drags rows to set.
        final String? sortOrderField = singleAnnotatedField('sortOrder');

        final hiddenPageFields = <String>{};
        for (final m in RegExp(
          r'@DVModel\.hideFromPage\s*\(\s*\)\s*'
          '${otherAnnotations}final\\s+.+?\\s+([A-Za-z0-9_]+)\\s*(?:=|;)',
          dotAll: true,
        ).allMatches(classBody)) {
          hiddenPageFields.add(m.group(1)!);
        }

        final pageFieldOrder = <String, int>{};
        for (final m in RegExp(
          r'@DVModel\.pageOrder\s*\(\s*(-?\d+)\s*\)\s*'
          '${otherAnnotations}final\\s+.+?\\s+([A-Za-z0-9_]+)\\s*(?:=|;)',
          dotAll: true,
        ).allMatches(classBody)) {
          pageFieldOrder[m.group(2)!] = int.parse(m.group(1)!);
        }

        // Fields declared @DVModel.model3dField(...): a 3D asset, generated
        // like any other media field. Each maps to the policy expression the
        // generated model carries. An argument the annotation does not have
        // is an error rather than something to skip -- `maxSizeMB: 25` read
        // as no limit at all is the failure nobody would see.
        final model3dFields = <String, String>{};
        for (final m in RegExp(
          r'@DVModel\.model3dField\s*\(([^)]*)\)\s*'
          '${otherAnnotations}final\\s+(.+?)\\s+([A-Za-z0-9_]+)\\s*(?:=|;)',
          dotAll: true,
        ).allMatches(classBody)) {
          final String declared = m.group(2)!.trim();
          final String name = m.group(3)!;
          if (declared.replaceAll('?', '') != 'DVSceneAsset') {
            throw StateError(
              'Dartvel: $sourceClassName.$name is @DVModel.model3dField() '
              'but is declared $declared. A 3D field holds a DVSceneAsset -- '
              'the verified reference an upload produces -- so declare it '
              '`final DVSceneAsset? $name;`.',
            );
          }
          bool poster = true;
          int? maxSizeMb;
          int? maxTriangles;
          for (final String part in m.group(1)!.split(',')) {
            final String arg = part.trim();
            if (arg.isEmpty) continue;
            final Match? kv =
                RegExp(r'^([A-Za-z_][A-Za-z0-9_]*)\s*:\s*(\S+)$').firstMatch(arg);
            final String key = kv?.group(1) ?? arg;
            final String value = kv?.group(2) ?? '';
            switch (key) {
              case 'poster' when value == 'true' || value == 'false':
                poster = value == 'true';
              case 'maxSizeMb' when int.tryParse(value) != null:
                maxSizeMb = int.parse(value);
              case 'maxTriangles' when int.tryParse(value) != null:
                maxTriangles = int.parse(value);
              default:
                throw StateError(
                  "Dartvel: @DVModel.model3dField on $sourceClassName.$name "
                  "cannot read '$arg'. It takes poster: true|false, "
                  'maxSizeMb: <int> and maxTriangles: <int>, each written as '
                  'a literal.',
                );
            }
          }
          model3dFields[name] = 'DVModel3DFieldPolicy(poster: $poster, '
              'maxBytes: ${maxSizeMb == null ? 'null' : maxSizeMb * 1024 * 1024}, '
              'maxTriangles: ${maxTriangles ?? 'null'})';
        }

        // Inference for anything not annotated. The featured image is the
        // first DVImage field; the title is the first `title`/`name` string,
        // else the first string. Main content cannot be resolved here — the
        // spec picks the longest non-empty text, which is only known at render
        // time — so the generator emits the candidates and the page chooses.
        bool isPageVisible(String name) =>
            !protectedFields.contains(name) &&
            !hiddenPageFields.contains(name);

        String baseType(String type) =>
            type.endsWith('?') ? type.substring(0, type.length - 1) : type;

        String? firstOf(Iterable<String> names) {
          for (final name in names) {
            return name;
          }
          return null;
        }

        final resolvedFeaturedImage = featuredImageField ??
            firstOf(
              fields
                  .where((Map<String, String> f) =>
                      baseType(f['type']!) == 'DVImage' &&
                      isPageVisible(f['name']!))
                  .map((Map<String, String> f) => f['name']!),
            );

        final stringFields = fields
            .where((Map<String, String> f) =>
                baseType(f['type']!) == 'String' && isPageVisible(f['name']!))
            .map((Map<String, String> f) => f['name']!)
            .toList();

        final resolvedPageTitle = pageTitleField ??
            firstOf(stringFields.where((String name) {
              final lower = name.toLowerCase();
              return lower == 'title' || lower == 'name';
            })) ??
            firstOf(stringFields);

        // Candidates the page picks the longest value from, when no field is
        // annotated @DVModel.mainContent().
        final mainContentCandidates = mainContentField != null
            ? <String>[mainContentField]
            : stringFields
                .where((String name) => name != resolvedPageTitle)
                .toList();

        // Everything else, in @DVModel.pageOrder(n) order first and declaration
        // after, with the fields already placed above removed.
        final placedFields = <String>{
          if (resolvedFeaturedImage != null) resolvedFeaturedImage,
          if (resolvedPageTitle != null) resolvedPageTitle,
          ...mainContentCandidates,
        };
        final remainingPageFields = fields
            .map((Map<String, String> f) => f['name']!)
            .where((String name) =>
                isPageVisible(name) && !placedFields.contains(name))
            .toList();
        // Sorted on (order, declaration index) rather than order alone:
        // List.sort is not stable, so comparing equal would let unannotated
        // fields drift out of declaration order between runs.
        final declarationIndex = <String, int>{
          for (var i = 0; i < remainingPageFields.length; i++)
            remainingPageFields[i]: i,
        };
        remainingPageFields.sort((String a, String b) {
          final orderA = pageFieldOrder[a] ?? _unorderedPageField;
          final orderB = pageFieldOrder[b] ?? _unorderedPageField;
          if (orderA != orderB) return orderA.compareTo(orderB);
          return declarationIndex[a]!.compareTo(declarationIndex[b]!);
        });

        // Generate the public runtime model. The annotated source class is a
        // private schema input; application code uses this generated class.
        sb.writeln();
        sb.writeln('/// Generated public model for [$sourceClassName].');
        // A primary constructor: each field is declared once, in the header,
        // the way the input is written. `class const` when the input's
        // constructor is const.
        sb.writeln(
          'class $constructorPrefix$className(${fields.isEmpty ? '' : '{'}',
        );
        for (final field in fields) {
          // Inside the class a bare List is its static List widget.
          final type = _coreList(field['type']!);
          final name = field['name']!;
          final declaredDefault = field['default']?.trim();
          // A field the input lets a caller leave out stays optional here:
          // one with a declared default keeps it, a nullable one is null.
          if (declaredDefault != null && declaredDefault.isNotEmpty) {
            sb.writeln('  final $type $name = $declaredDefault,');
          } else if (type.endsWith('?') && field['required'] != 'true') {
            sb.writeln('  final $type $name,');
          } else {
            sb.writeln('  required final $type $name,');
          }
        }
        sb.writeln('${fields.isEmpty ? '' : '}'}) {');
        sb.writeln(
          '  /// How generated pages for this model resolve their data, as',
        );
        sb.writeln('  /// declared by @DVModel(pageDataMode:).');
        sb.writeln(
          '  static const DVModelPageDataMode pageDataMode = DVModelPageDataMode.$pageDataMode;',
        );
        sb.writeln();
        sb.writeln(
          '  /// Whether @DVModel(generatePages:) requested public',
        );
        sb.writeln('  /// pages and static paths for this model.');
        sb.writeln(
          '  static const bool generatePages = $generatesPublicPages;',
        );
        sb.writeln();
        sb.writeln(
          '  /// Field names marked @DVModel.sensitiveField(), excluded from',
        );
        sb.writeln('  /// public serialization and generated display.');
        sensitiveLogFields.addAll(sensitiveFieldNames);
        sb.writeln(
          '  static const Set<String> sensitiveFields = <String>{${sensitiveFieldNames.map((n) => "'$n'").join(', ')}};',
        );
        sb.writeln();
        sb.writeln(
          '  /// Field names declared @DVModel.sensitiveField(encrypted: true),',
        );
        sb.writeln('  /// whose columns hold a ciphertext rather than the');
        sb.writeln('  /// value. A dump, a backup or a hand-written query sees');
        sb.writeln('  /// text either way, so the set is what tells them apart.');
        sb.writeln(
          '  static const Set<String> encryptedFields = <String>{${encryptedFieldNames.map((n) => "'$n'").join(', ')}};',
        );
        sb.writeln();
        sb.writeln('  /// Upload limits of each @DVModel.model3dField(), by field.');
        sb.writeln(
          '  static const Map<String, DVModel3DFieldPolicy> model3dFields = '
          '<String, DVModel3DFieldPolicy>{'
          "${model3dFields.entries.map((MapEntry<String, String> e) => "'${e.key}': ${e.value}").join(', ')}};",
        );
        if (model3dFields.isNotEmpty) {
          final String first = model3dFields.keys.first;
          sb.writeln();
          sb.writeln('  /// An orbit viewer for [$first]: DVBox.scene with a');
          sb.writeln('  /// camera the user can turn and the studio environment.');
          sb.writeln('  Widget viewer3D() => DVModel3DViewer($first);');
        }
        sb.writeln();
        sb.writeln('  /// A form that creates a [$className].');
        sb.writeln('  ///');
        sb.writeln('  /// Saving is what the form does, so there is nothing to');
        sb.writeln('  /// hand it. Whether this reader may create one is the');
        sb.writeln('  /// policy\'s answer, as it is everywhere else.');
        sb.writeln('  static Widget Form() =>');
        sb.writeln(
          '      DVForm<$className>(null, ($className model) => model.save());',
        );
        sb.writeln();
        sb.writeln('  /// The same form with a submit of its own, for the');
        sb.writeln('  /// generated admin, which refreshes its list after a');
        sb.writeln('  /// write. An application never needs this.');
        sb.writeln(
          '  static Widget _dvFormWith($className model, void Function($className) onSubmit) =>',
        );
        sb.writeln('      DVForm<$className>(model, onSubmit);');
        sb.writeln();
        sb.writeln('  /// Generated lazy list component for [$className].');
        sb.writeln('  static Widget List(');
        sb.writeln('    Iterable<$className> models, {');
        sb.writeln('    Widget Function($className)? builder,');
        sb.writeln('  }) {');
        sb.writeln('    final itemBuilder = builder ?? Card;');
        sb.writeln(
          '    return DVBox.builder<$className>(models, itemBuilder);',
        );
        sb.writeln('  }');
        sb.writeln();
        sb.writeln('  /// Generated grid table component for [$className].');
        // A real table, not a grid of cards. This used to emit
        // DVBox.builder(...).grid(columns: 2): no header, no rows, nothing to
        // arrow between, and nothing a screen reader could announce as
        // tabular -- while the spec promises sorting, keyboard navigation and
        // accessibility from it.
        sb.writeln('  /// A sortable, keyboard-navigable table of [models].');
        sb.writeln('  ///');
        sb.writeln('  /// One column per non-sensitive field. Pass [builder]');
        sb.writeln('  /// to fall back to a card grid instead.');
        sb.writeln('  static Widget Table(');
        sb.writeln('    Iterable<$className> models, {');
        sb.writeln('    int columns = 2,');
        sb.writeln('    Widget Function($className)? builder,');
        sb.writeln('  }) {');
        sb.writeln('    if (builder != null) {');
        sb.writeln(
          '      return DVBox.builder<$className>(models, builder).grid(columns: columns);',
        );
        sb.writeln('    }');
        sb.writeln(
            '    return DVTable<$className>(');
        sb.writeln('      models.toList(growable: false),');
        sb.writeln('      columns: <DVTableColumn<$className>>[');
        for (final field in fields) {
          final name = field['name']!;
          // A sensitive field is excluded from tables by the same rule that
          // keeps it out of logs and AI context; putting it in a column would
          // be the widest possible exposure.
          if (sensitiveFieldNames.contains(name)) continue;
          final type = baseType(field['type']!);
          final label = _columnLabel(name);
          sb.writeln('        DVTableColumn<$className>(');
          sb.writeln("          label: '$label',");
          sb.writeln(
              '          value: (model) => model.$name.toString(),');
          // Only where the field has an order, and compared in its own type.
          // Comparing through toString sorts 10 before 9 and 2026-01 before
          // 2025-12: it looks like it works and orders nothing meaningfully,
          // which is worse than not offering the control.
          final String? comparator = switch (type) {
            'int' || 'double' || 'num' => 'a.$name.compareTo(b.$name)',
            'String' => 'a.$name.compareTo(b.$name)',
            'DateTime' => 'a.$name.compareTo(b.$name)',
            'bool' =>
              '(a.$name ? 1 : 0).compareTo(b.$name ? 1 : 0)',
            _ => null,
          };
          if (comparator != null) {
            final bool nullable = field['type']!.trim().endsWith('?');
            if (nullable) {
              // A null sorts last rather than throwing. A table that crashes
              // on a column with one empty cell is a table nobody can sort.
              sb.writeln('          compare: (a, b) => a.$name == null');
              sb.writeln('              ? (b.$name == null ? 0 : 1)');
              sb.writeln('              : b.$name == null');
              sb.writeln('                  ? -1');
              sb.writeln('                  : a.$name!.compareTo(b.$name!),');
            } else {
              sb.writeln('          compare: (a, b) => $comparator,');
            }
          }
          sb.writeln('        ),');
        }
        sb.writeln('      ],');
        sb.writeln('    );');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln('  /// Generated page component for [$className].');
        sb.writeln('  // ignore: constant_identifier_names');
        sb.writeln(
          '  static const ${className}PageComponent Page = ${className}PageComponent._();',
        );
        if (generatesPublicPages) {
          final publicPathField = publicPages.pageField!;
          // The page carries the slug where there is one, and the record is
          // found by its key, the id where there is one. When they differ the
          // page looks the slug up itself: find() only ever takes the key.
          final String pageKeyField = _keyFieldOf(fields);
          final publishedField = publicPages.publishedField;
          final bool personal = publicPages.personal;
          final bool viewPolicy = viewPolicies.contains(className);
          final String protectedLiteral =
              '<String>{${(protectedFields.toList()..sort()).map((String n) => "'$n'").join(', ')}}';
          pageSpecs.add(
            '  DVModelPageSpec(\n'
            "    model: '$className',\n"
            "    route: '${publicPages.route}',\n"
            "    param: '$publicPathField',\n"
            '    table: $tableExpr,\n'
            "    keyField: '$publicPathField',\n"
            "    titleField: ${resolvedPageTitle == null ? 'null' : "'$resolvedPageTitle'"},\n"
            "    contentFields: <String>[${mainContentCandidates.map((String n) => "'$n'").join(', ')}],\n"
            "    imageField: ${resolvedFeaturedImage == null ? 'null' : "'$resolvedFeaturedImage'"},\n"
            "    publishedField: ${publishedField == null ? 'null' : "'$publishedField'"},\n"
            "    schemaType: ${schemaType == null ? 'null' : "'$schemaType'"},\n"
            "    favicon: ${favicon == null ? 'null' : "'${esc(favicon)}'"},\n"
            '    protectedFields: $protectedLiteral,\n'
            '    personal: $personal,\n'
            '    viewPolicy: $viewPolicy,\n'
            '${modelAccess == null ? '' : '    access: ${accessArgument.substring(16)},\n'}'
            '  ),',
          );
          // Who may have a record's page, asked the way the GraphQL
          // resolvers ask: the request's caller where a server authenticated
          // one, and DV.Auth.currentUser otherwise.
          String mayView(String viewer, String record) =>
              "const DVModelPageAccess().mayView('$className', $viewer, "
              '$record, personal: $personal, declaredViewPolicy: $viewPolicy$accessArgument)';
          sb.writeln();
          sb.writeln(
            '  static FutureOr<Iterable<String>> Function()? _publicStaticPathsResolver;',
          );
          sb.writeln();
          sb.writeln(
            '  /// Registers the published-record path resolver used by static',
          );
          sb.writeln('  /// generation for this model\'s public pages.');
          sb.writeln(
            '  static void usePublicStaticPathsResolver(',
          );
          sb.writeln(
            '    FutureOr<Iterable<String>> Function() resolver,',
          );
          sb.writeln('  ) {');
          sb.writeln('    _publicStaticPathsResolver = resolver;');
          sb.writeln('  }');
          sb.writeln();
          sb.writeln(
            '  /// Resolves public page path values for generated static paths.',
          );
          sb.writeln('  ///');
          sb.writeln('  /// Only records anybody may see: published, and admitted');
          sb.writeln('  /// by the model\'s view policy asked as nobody, because a');
          sb.writeln('  /// static page and the sitemap are handed to everyone.');
          sb.writeln(
              '  static Future<core.List<String>> publicStaticPaths() async {');
          sb.writeln('    final resolver = _publicStaticPathsResolver;');
          sb.writeln('    if (resolver != null) {');
          sb.writeln(
              '    final values = await Future<Iterable<String>>.value(');
          sb.writeln('      resolver(),');
          sb.writeln('    );');
          sb.writeln('    return values.toList(growable: false);');
          sb.writeln('    }');
          if (personal) {
            // Every field of a person's row is theirs, the key included, and
            // a static page or a sitemap entry is published to everybody.
            sb.writeln('    return const <String>[];');
          } else {
            sb.writeln(
              // const DVDatabase(), which DV.Database returns on a device: a
              // backend is compiled without dartvel_flutter, where DV comes
              // from, so DV.Database here failed every backend with a model
              // that has pages.
              "    final rows = await ${ownModuleId == null ? 'const DVDatabase()' : '_dvModule.database'}.query('select * from $tableRef');",
            );
            sb.writeln('    final paths = <String>[];');
            sb.writeln('    for (final row in rows) {');
            sb.writeln('      final model = ${className}Parser.fromJson(row);');
            if (publishedField != null) {
              sb.writeln('      if (!model.$publishedField) continue;');
            }
            sb.writeln('      if (!await ${mayView('null', 'model')}) continue;');
            sb.writeln('      paths.add(model.$publicPathField);');
            sb.writeln('    }');
            sb.writeln('    return paths;');
          }
          sb.writeln('  }');
          sb.writeln();
          sb.writeln(
            '  /// Route generated for public [$className] pages.',
          );
          sb.writeln(
            "  static const String publicPageRoute = '${publicPages.route}';",
          );
          sb.writeln(
            "  /// The path parameter [publicPageRoute] carries.",
          );
          sb.writeln(
            "  static const String publicPageParam = '$publicPathField';",
          );
          sb.writeln();
          sb.writeln('  /// The page at [publicPageRoute], ready to route to.');
          sb.writeln('  ///');
          sb.writeln('  /// A record that is not there, is not published, or that');
          sb.writeln('  /// the model\'s view policy refuses this reader all render');
          sb.writeln('  /// the same not-found page, so a page never says that a');
          sb.writeln('  /// record exists. The protected fields are shown only to a');
          sb.writeln('  /// reader the viewSensitive policy admits.');
          sb.writeln('  static Widget publicPage(String $publicPathField) {');
          sb.writeln('    bool revealProtected = false;');
          sb.writeln('    return Page.fromId(');
          sb.writeln('      $publicPathField,');
          sb.writeln('      findById: (String value) async {');
          if (publicPathField == pageKeyField) {
            sb.writeln('        final found = await find(value);');
          } else if (offlineStrategy != null) {
            // An offline model's records are this device's copy, which has
            // no query: the page reads them through all().
            sb.writeln('        $className? found;');
            sb.writeln('        for (final record in await all()) {');
            sb.writeln('          if (record.$publicPathField == value) {');
            sb.writeln('            found = record;');
            sb.writeln('            break;');
            sb.writeln('          }');
            sb.writeln('        }');
          } else {
            sb.writeln(
              '        final found = await where((row) => row.$publicPathField.equals(value)).firstOrNull();',
            );
          }
          sb.writeln(
              "        final viewer = DVBackendPolicy.callerFor('$className.view') ??");
          sb.writeln('            const DVAuth().currentUser;');
          sb.writeln('        if (found == null ||');
          if (publishedField != null) {
            sb.writeln('            !found.$publishedField ||');
          }
          sb.writeln('            !await ${mayView('viewer', 'found')}) {');
          sb.writeln("          throw StateError('No $className for \"'");
          sb.writeln("              '\$value\".');");
          sb.writeln('        }');
          sb.writeln('        revealProtected = await const DVModelPageAccess()');
          sb.writeln("            .mayViewProtected('$className', viewer, found);");
          sb.writeln('        return found;');
          sb.writeln('      },');
          sb.writeln('      builder: (model) => revealProtected');
          sb.writeln('          ? DVBox.list([PageBody(model), _dvProtectedPageFields(model)])');
          sb.writeln('          : PageBody(model),');
          sb.writeln('    );');
          sb.writeln('  }');
          sb.writeln();
          sb.writeln('  /// The protected fields a page shows a reader the');
          sb.writeln('  /// viewSensitive policy admits, and nobody else.');
          sb.writeln('  static Widget _dvProtectedPageFields($className model) {');
          sb.writeln('    return DVBox.list([');
          for (final Map<String, String> field in fields) {
            final String name = field['name']!;
            if (!protectedFields.contains(name) ||
                hiddenPageFields.contains(name)) {
              continue;
            }
            final String type = baseType(field['type']!);
            if (type == 'DVImage') {
              sb.writeln('      DVImageView(model.$name),');
            } else if (type == 'DVSceneAsset') {
              sb.writeln('      DVModel3DViewer(model.$name),');
            } else {
              sb.writeln('      DVText(model.$name.toString()),');
            }
          }
          sb.writeln('    ]);');
          sb.writeln('  }');
        }
        sb.writeln();
        sb.writeln('  /// Generated card component for [$className].');
        sb.writeln('  static Widget Card($className model) {');
        sb.writeln('    return DVBox.list([');
        for (final field in fields) {
          final name = field['name']!;
          if (sensitiveFieldNames.contains(name)) continue;
          final type = baseType(field['type']!);
          if (type == 'DVImage') {
            sb.writeln('      DVImageView(model.$name),');
          } else if (type == 'DVSceneAsset') {
            sb.writeln('      DVModel3DViewer(model.$name),');
          } else {
            sb.writeln('      DVText(model.$name.toString()),');
          }
        }
        sb.writeln('    ]).modifier(const DVModifier().card());');
        sb.writeln('  }');
        sb.writeln();

        // Semantic page composition, in the order NEW_SPEC.md defines:
        // featured image, title, main content, then the remaining fields.
        sb.writeln('  /// Field a generated page renders as its featured');
        sb.writeln('  /// image, or null when the model has none.');
        sb.writeln(
          '  static const String? featuredImageField = '
          '${resolvedFeaturedImage == null ? 'null' : "'$resolvedFeaturedImage'"};',
        );
        sb.writeln('  /// Field a generated page renders as its title.');
        sb.writeln(
          '  static const String? pageTitleField = '
          '${resolvedPageTitle == null ? 'null' : "'$resolvedPageTitle'"};',
        );
        sb.writeln('  /// Fields a generated page may render as its main');
        sb.writeln('  /// content; the longest non-empty one wins.');
        // core-prefixed: the class already declares a static `List` component,
        // which shadows the type inside the class body.
        sb.writeln(
          '  static const core.List<String> mainContentFields = <String>'
          '[${mainContentCandidates.map((String n) => "'$n'").join(', ')}];',
        );
        sb.writeln('  /// Fields excluded from generated pages by');
        sb.writeln('  /// @DVModel.hideFromPage().');
        sb.writeln(
          '  static const Set<String> hiddenPageFields = <String>'
          '{${hiddenPageFields.map((String n) => "'$n'").join(', ')}};',
        );
        sb.writeln();
        sb.writeln('  /// Renders the semantic page body for [$className].');
        sb.writeln('  static Widget PageBody($className model) {');
        sb.writeln('    return DVBox.list([');
        if (resolvedFeaturedImage != null) {
          sb.writeln('      DVImageView(model.$resolvedFeaturedImage),');
        }
        if (resolvedPageTitle != null) {
          sb.writeln(
            '      DVText(model.$resolvedPageTitle.toString())'
            '.modifier(const DVModifier().fontSize(24)),',
          );
        }
        if (mainContentCandidates.isNotEmpty) {
          // The spec picks the largest text block, which depends on the
          // record's values, so the choice happens here rather than at
          // generation time.
          sb.writeln('      DVText(_mainContentOf(model)),');
        }
        for (final name in remainingPageFields) {
          final type = baseType(
            fields.firstWhere(
              (Map<String, String> f) => f['name'] == name,
            )['type']!,
          );
          if (type == 'DVImage') {
            sb.writeln('      DVImageView(model.$name),');
          } else if (type == 'DVSceneAsset') {
            sb.writeln('      DVModel3DViewer(model.$name),');
          } else {
            sb.writeln('      DVText(model.$name.toString()),');
          }
        }
        sb.writeln('    ]);');
        sb.writeln('  }');
        if (mainContentCandidates.isNotEmpty) {
          sb.writeln();
          sb.writeln('  /// The longest non-empty main-content candidate.');
          sb.writeln('  static String _mainContentOf($className model) {');
          sb.writeln('    final candidates = <String>[');
          for (final name in mainContentCandidates) {
            final isNullable = fields
                .firstWhere(
                  (Map<String, String> f) => f['name'] == name,
                )['type']!
                .endsWith('?');
            // `?.` on a non-nullable field is a warning, so the null handling
            // is emitted only where the field can actually be null.
            sb.writeln(
              isNullable
                  ? "      model.$name ?? '',"
                  : '      model.$name,',
            );
          }
          sb.writeln('    ];');
          // Explicitly typed rather than `var`: generated code is held to the
          // same lint rules as hand-written code.
          sb.writeln('    String longest = \'\';');
          sb.writeln('    for (final candidate in candidates) {');
          sb.writeln('      if (candidate.length > longest.length) {');
          sb.writeln('        longest = candidate;');
          sb.writeln('      }');
          sb.writeln('    }');
          sb.writeln('    return longest;');
          sb.writeln('  }');
        }

        // Persistence and model sync. The key column is the same field public
        // pages use; falling back to the first field keeps keyless models
        // usable for append-only data.
        // The tenant column and the fragments every statement needs. Built
        // once, because the schema, the writes and the reads have to agree:
        // a column written and not filtered on leaks, and one filtered on and
        // not written hides every row, and both look like the feature
        // working.
        // One definition, shared with the migration that adds this
        // column to a table older than the annotation.
        const String tenantColumn = dvTenantColumn;
        if (tenantScoped && generatesPublicPages) {
          // The public page resolver reads the row by key with no tenant
          // predicate, and it has to: a statically generated page is written
          // with no request and therefore no tenant to be current for. So
          // one tenant's row would be served at a public URL to anybody --
          // the exact leak the column exists to close, on the one path that
          // never sees it.
          throw StateError(
            'Model $className sets both tenantScoped: true and '
            'generatePages: true. A public page is rendered with no '
            'request, so there is no current tenant to scope it by, and the '
            'row would be served at a public URL to anybody. Choose one.',
          );
        }
        if (tenantScoped &&
            fields.any((Map<String, String> f) => f['name'] == tenantColumn)) {
          throw StateError(
            'Model $className declares a field named $tenantColumn and also '
            'sets tenantScoped: true. The generated table would have two '
            'columns of that name, which fails when the table is created in '
            'a deployment rather than here. Rename the field.',
          );
        }
        // Read when the statement runs, not captured once: the tenant is per
        // request and DVTenants keeps it in a zone that follows async work.
        const String tenantValue = 'const DVTenants().currentTenant';

        final keyField = fields.isEmpty
            ? null
            : (() {
                try {
                  return _keyFieldOf(fields);
                } on StateError {
                  // No String field: the first field is the key, which works
                  // for a number but not for a nested model, a list or a map
                  // (find and destroy cannot compare one, and the generated
                  // destroy did not compile).
                  final String firstType = fields.first['type']!.replaceAll('?', '').trim();
                  if (!const <String>{'int', 'double', 'num', 'bool', 'DateTime'}.contains(firstType)) {
                    throw StateError(
                      '$sourceClassName has no String field to be its key, and its first '
                      'field, ${fields.first['name']} ($firstType), cannot be one. Add '
                      "'required final String id' as its first field.",
                    );
                  }
                  return fields.first['name']!;
                }
              })();
        // Every write uses a fresh nonce, so the same value seals to different
        // bytes each time. A lookup binds the plaintext against a column of
        // those bytes and matches nothing -- find() returns null and save()
        // takes the insert branch, quietly duplicating the row instead of
        // replacing it. Nothing throws, which is why this is caught here.
        if (keyField != null && encryptedFieldNames.contains(keyField)) {
          throw StateError(
            'Field "$keyField" on $sourceClassName is the field generated '
            'lookups use, and declares '
            '@DVModel.sensitiveField(encrypted: true). Encryption is '
            'randomized, so find("...") would compare a plaintext against a '
            'ciphertext and never match, and save() would insert a second row '
            'rather than replace the first. Give the model a plain String id '
            'or slug and encrypt a different field.',
          );
        }
        if (keyField != null) {
          final String storedColumns = <String>[
            if (tenantScoped) tenantColumn,
            ...fields.map((Map<String, String> f) => f['name']!),
          ].map((String c) => "'$c'").join(', ');
          String toParam(Map<String, String> f) {
            final base = f['type']!.replaceAll('?', '');
            final name = f['name']!;
            final _Relation? reference = referenceFields[name];
            if (reference != null) {
              return f['type']!.trim().endsWith('?')
                  ? 'model.$name?.${reference.targetKey}'
                  : 'model.$name.${reference.targetKey}';
            }
            // Sealed before it reaches the statement, so the plaintext is
            // never a bound parameter -- a driver that logs its statements,
            // or a database that logs slow ones, would otherwise write the
            // value into a log the encryption was meant to keep it out of.
            if (encryptedFieldNames.contains(name)) {
              return "DVFieldEncryption.encrypt('$className', '$name', model.$name)";
            }
            // SQLite stores booleans as integers and DateTimes as text; the
            // conversion happens here so _fromRow can reverse it.
            if (base == 'bool') return 'model.$name == true ? 1 : 0';
            if (base == 'DateTime') {
              return f['type']!.endsWith('?')
                  ? 'model.$name?.toIso8601String()'
                  : 'model.$name.toIso8601String()';
            }
            if (studioEnums.containsKey(base)) {
              return f['type']!.endsWith('?')
                  ? 'model.$name?.name'
                  : 'model.$name.name';
            }
            // A list, a map or a nested model is not a value the database
            // can bind: left as the Dart object, SQLite refused the statement
            // and every save of the model was a 500. The row holds its JSON
            // text, which _fromRow reads back through _dvAsJson.
            if (base.startsWith('List<') || base.startsWith('Map<') || studioModelNames.contains(base)) {
              // A field does not promote after `model.x == null`, so a nullable one is
              // asserted inside the branch (3.47.26 wrote `model.x.map(...)` and the
              // app failed to compile).
              final bool nullable = f['type']!.endsWith('?');
              final String json = _jsonValue(<String, String>{'name': nullable ? 'model.$name!' : 'model.$name', 'type': base}, studioEnums, studioModelNames);
              return nullable
                  ? '(model.$name == null ? null : convert.jsonEncode($json))'
                  : 'convert.jsonEncode($json)';
            }
            return 'model.$name';
          }

          sb.writeln();
          sb.writeln('  /// Typed change stream for [$className], for the');
          sb.writeln('  /// current tenant.');
          sb.writeln(
            '  static Stream<DVModelChange<$className>> get changes =>',
          );
          sb.writeln('      DVModelSync.changes<$className>();');
          sb.writeln();
          sb.writeln('  /// Every tenant\'s changes, for a process that serves');
          sb.writeln('  /// all of them rather than one.');
          sb.writeln(
            '  static Stream<DVModelChange<$className>> get allChanges =>',
          );
          sb.writeln(
            '      DVModelSync.changes<$className>(allTenants: true);',
          );
          sb.writeln();
          sb.writeln('  /// Reads a row back into a [$className].');
          sb.writeln(
            referenceFields.isEmpty
                ? '  static $className _fromRow(Map<String, Object?> row) {'
                : '  static $className _fromRow(Map<String, Object?> row, Map<String, Object?> refs) {',
          );
          sb.writeln('    return $className(');
          for (final field in fields) {
            final name = field['name']!;
            final type = field['type']!;
            final base = type.replaceAll('?', '');
            final nullable = type.endsWith('?');
            String read;
            final _Relation? reference = referenceFields[name];
            if (reference != null) {
              final String related = "(refs['$name'] as ${reference.target}?)";
              read = nullable
                  ? related
                  : "$related ?? (throw StateError('Dartvel: $className.$name points at a ${reference.target} that cannot be read (key \${row['$name']}); the record it names is missing.'))";
            } else if (encryptedFieldNames.contains(name)) {
              // Reading the column through unchanged would hand back the
              // ciphertext: still a String, still non-null, and wrong
              // everywhere downstream without anything failing.
              final String opened =
                  "DVFieldEncryption.decrypt('$className', '$name', row['$name'] as String?)";
              read = nullable ? opened : '$opened!';
            } else if (base == 'bool') {
              // The generated columns have TEXT affinity, which coerces a
              // bound integer to the string '1'; accept every stored form.
              const truthy =
                  "== 1 || row['NAME'] == true || row['NAME'] == '1' || row['NAME'] == 'true'";
              final check = "row['$name'] ${truthy.replaceAll('NAME', name)}";
              read = nullable
                  ? "row['$name'] == null ? null : ($check)"
                  : check;
            } else if (base == 'int') {
              read = nullable
                  ? "row['$name'] == null ? null : _dvAsNum(row['$name']).toInt()"
                  : "_dvAsNum(row['$name']).toInt()";
            } else if (base == 'double') {
              read = nullable
                  ? "row['$name'] == null ? null : _dvAsNum(row['$name']).toDouble()"
                  : "_dvAsNum(row['$name']).toDouble()";
            } else if (base == 'DateTime') {
              read = nullable
                  ? "row['$name'] == null ? null : _dvAsDateTime(row['$name'])"
                  : "_dvAsDateTime(row['$name'])";
            } else if (studioEnums.containsKey(base)) {
              final value = "row['$name'] is $base ? row['$name'] as $base : $base.values.byName(row['$name'].toString())";
              read = nullable ? "row['$name'] == null ? null : ($value)" : value;
            } else if (_structuredRead("row['$name']", base, studioModelNames, studioEnums) case final String structured) {
              read = nullable ? "row['$name'] == null ? null : ($structured)" : structured;
            } else {
              read = "row['$name'] as $type";
            }
            final declaredDefault = field['default'];
            if (reference == null && (declaredDefault != null || !nullable)) {
              final fallback = declaredDefault ??
                  "throw DVIncompleteRecordError('$className', '$name', row['$keyField'])";
              read = "row['$name'] == null ? ($fallback) : ($read)";
            }
            sb.writeln('      $name: $read,');
          }
          sb.writeln('    );');
          sb.writeln('  }');
          sb.writeln();
          // Persistence goes through DVRecordTable, the one write path the
          // rest of the runtime reads. Generated save() was a delete then an
          // insert with no version, so the table had no _dv_version column:
          // the privacy walk refused to erase it, a sweep could not write at
          // the version it read, history and capture never saw a change, and
          // two people saving one record both succeeded while one of them
          // lost everything they typed.
          sb.writeln('  /// Where [$className] rows are read and written.');
          sb.writeln('  ///');
          sb.writeln('  /// Every write is conditional on the version it read, so');
          sb.writeln('  /// the erasure, the retention sweep, change capture and');
          sb.writeln('  /// history agree with this model about when a row moved.');
          if (offlineStrategy != null) {
            // An offline data model's rows are this device's copy, in the
            // store the runtime opens for the platform, and every write to
            // them is queued for the server. Reads and history go to the
            // same copy, so a record written in a tunnel reads back there.
            sb.writeln(
              '  static DVRecordTable _dvRecords() => _dvOfflineTable(DVOfflineSync.database);',
            );
            sb.writeln();
            sb.writeln('  /// This device\'s copy of [$className] and its queue.');
            sb.writeln(
              "  static Future<DVOfflineStore> _dvOffline() => DVOfflineSync.store('$offlineId');",
            );
          } else if (local) {
            // A local data model's rows are in this device's own database,
            // and the table is made the first time one is used: there is no
            // migration, because there is no server schema.
            sb.writeln('  /// [$className]\'s table, over [database].');
            sb.writeln(
              '  static DVRecordTable _dvLocalTable(DVDatabaseAdapter database) => DVRecordTable(',
            );
            sb.writeln("        table: '$tableName',");
            sb.writeln("        key: '$keyField',");
            sb.writeln('        columns: const <String>[$storedColumns],');
            if (sensitiveFieldNames.isNotEmpty) {
              sb.writeln(
                "        sensitive: const <String>{${sensitiveFieldNames.map((String n) => "'$n'").join(', ')}},",
              );
            }
            if (history != null) {
              sb.writeln('        history: const ${history.source},');
            }
            if (!versioned) sb.writeln('        versioned: false,');
            if (softDelete) sb.writeln('        softDelete: true,');
            sb.writeln('        database: database,');
            sb.writeln('      );');
            sb.writeln();
            sb.writeln('  /// Where [$className] rows are read and written: this');
            sb.writeln('  /// device\'s local database.');
            sb.writeln('  static DVRecordTable _dvRecords() => _dvLocalTable(');
            sb.writeln("        DVLocalModels.database('$className',");
            sb.writeln('          table: _dvLocalTable,');
            if (modelIndexes.isNotEmpty) {
              sb.writeln(
                '          indexes: const <DVIndex>[${modelIndexes.map((({List<String> fields, bool unique}) i) => "DVIndex(<String>[${i.fields.map((String f) => "'$f'").join(', ')}]${i.unique ? ', unique: true' : ''})").join(', ')}],',
              );
            }
            sb.writeln('        ),');
            sb.writeln('      );');
          } else {
          sb.writeln('  static DVRecordTable _dvRecords() => DVRecordTable(');
          sb.writeln(
            "        table: ${ownModuleId == null ? "dvTenantTable('$tableName')" : "_dvModule.table('$tableName')"},",
          );
          sb.writeln("        key: '$keyField',");
          sb.writeln('        columns: const <String>[$storedColumns],');
          if (sensitiveFieldNames.isNotEmpty) {
            sb.writeln(
              "        sensitive: const <String>{${sensitiveFieldNames.map((String n) => "'$n'").join(', ')}},",
            );
          }
          if (history != null) {
            sb.writeln('        history: const ${history.source},');
          }
          if (!versioned) sb.writeln('        versioned: false,');
          if (softDelete) sb.writeln('        softDelete: true,');
          if (capture) {
            sb.writeln('        capture: DVCapture.configured,');
          }
          if (tenantScoped) {
            // Read when the statement runs, not captured once.
            sb.writeln(
              "        scope: DVRecordScope('$tenantColumn', $tenantValue),",
            );
          }
          if (ownModuleId != null) {
            sb.writeln('        database: _dvModule.database,');
          }
          sb.writeln('      );');
          }
          sb.writeln();
          sb.writeln('  /// The record each [$className] loaded from the database');
          sb.writeln('  /// was read at, so saving it is checked against that');
          sb.writeln('  /// version. Beside the model rather than a field on it,');
          sb.writeln('  /// where it would reach equality, forms and JSON.');
          sb.writeln(
            "  static final Expando<DVRecord> _dvRead = Expando<DVRecord>('$className record');",
          );
          sb.writeln();
          if (declaresAnyRule) {
            // Every rule the model declares, as one constant. save() checks it,
            // and it is registered so that a backend function taking this model
            // as a parameter holds a request body to the same rules.
            sb.writeln('  /// The rules of every field of [$className], checked when it is');
            sb.writeln('  /// saved and when it arrives as a request body.');
            sb.writeln('  static const DVModelRules _dvRules = DVModelRules(');
            sb.writeln("    model: '$className',");
            if (ownModuleId != null) sb.writeln("    id: '$ownModuleId.$className',");
            sb.writeln("    key: '$keyField',");
            sb.writeln('    type: $className,');
            sb.writeln('    fields: <String, DVFieldRules>{');
            for (final Map<String, String> f in fields) {
              final Map<String, Object?>? attributes = fieldRules[f['name']];
              final DVFieldValidationSource? declared = validationSources[f['name']];
              if ((attributes == null || attributes.keys.every((String k) => k == 'unique')) && declared == null) continue;
              sb.writeln("      '${f['name']}': ${dvFieldRulesSource(attributes, declared)},");
            }
            sb.writeln('    },');
            sb.writeln('  );');
            sb.writeln();
          }
          if (referenceFields.isNotEmpty) {
            sb.writeln('  /// The models each record\'s references load, until it is built.');
            sb.writeln(
              "  static final Expando<Map<String, Object?>> _dvRefs = Expando<Map<String, Object?>>('$className references');",
            );
            sb.writeln();
          }
          sb.writeln('  static $className _dvLoaded(DVRecord record) {');
          sb.writeln(
            referenceFields.isEmpty
                ? '    final model = _fromRow(record.values);'
                : '    final model = _fromRow(record.values, _dvRefs[record] ?? (throw StateError(\'Dartvel: $className was built from a record whose references were not loaded.\')));',
          );
          sb.writeln('    _dvRead[model] = record;');
          sb.writeln('    return model;');
          sb.writeln('  }');
          sb.writeln();
          sb.writeln('  /// [records] as models, with the models they reference loaded:');
          sb.writeln('  /// one statement per reference however many records there are.');
          sb.writeln(
            '  static Future<core.List<$className>> _dvLoadAll(core.List<DVRecord> records) async {',
          );
          for (final _Relation r in referenceFields.values) {
            sb.writeln(
              "    final ${r.field}Found = await dvLoadReferences<${r.target}>(<Object?>[for (final record in records) record.values['${r.field}']], () => ${r.target}.query, '${r.targetKey}', (${r.target} related) => related.${r.targetKey});",
            );
          }
          if (referenceFields.isNotEmpty) {
            sb.writeln('    for (final record in records) {');
            sb.writeln('      _dvRefs[record] = <String, Object?>{');
            for (final _Relation r in referenceFields.values) {
              sb.writeln(
                "        '${r.field}': ${r.field}Found[dvReferenceKey(record.values['${r.field}'], '${r.targetKey}')],",
              );
            }
            sb.writeln('      };');
            sb.writeln('    }');
          }
          sb.writeln('    return dvLoadEach<$className>(records, _dvLoaded);');
          sb.writeln('  }');
          sb.writeln();
          sb.writeln('  static Future<$className> _dvLoadOne(DVRecord record) async =>');
          sb.writeln('      (await _dvLoadAll(<DVRecord>[record])).single;');
          sb.writeln();
          _writeObserve(sb, className: className, softDelete: softDelete);
          if (offlineStrategy != null) {
            _writeOfflinePersistence(
              sb,
              className: className,
              keyField: keyField,
              offlineId: offlineId,
              fields: fields,
              toParam: toParam,
              semantic: semantic,
              searchIndexed: searchIndexed,
            );
          } else {
          sb.writeln('  /// Every stored [$className].');
          sb.writeln('  static Future<core.List<$className>> all() async {');
          sb.writeln('    final records = await _dvRecords().all();');
          sb.writeln('    return _dvLoadAll(records);');
          sb.writeln('  }');
          sb.writeln();
          sb.writeln('  /// The stored [$className] whose $keyField matches,');
          sb.writeln('  /// or null.');
          sb.writeln('  static Future<$className?> find(String $keyField) async {');
          sb.writeln('    final record = await _dvRecords().read($keyField);');
          sb.writeln('    return record == null ? null : (await _dvLoadAll(<DVRecord>[record])).firstOrNull;');
          sb.writeln('  }');
          sb.writeln();
          _writeQueryMembers(sb, className, fields, softDelete, references: referenceFields.keys.toSet());
          _writeRelationMembers(sb, className, relations);
          sb.writeln('  /// Stores [model] and publishes the change.');
          sb.writeln('  ///');
          sb.writeln('  /// A model loaded from the database, or copied from one, is');
          sb.writeln('  /// saved at the version it was read and refused with');
          sb.writeln('  /// [DVConflictError] when the row has moved since. One built');
          sb.writeln('  /// by hand has read nothing: it creates a record that does');
          sb.writeln('  /// not exist, and is refused over one that does');
          sb.writeln('  /// (DV-HISTORY-001), because it cannot know what it would');
          sb.writeln('  /// replace. Pass [onConflict] to decide otherwise at the');
          sb.writeln('  /// call, such as DVConflict.lastWriteWins to replace it.');
          sb.writeln('  static Future<$className> save($className model, {DVConflict onConflict = DVConflict.ask}) async {');
          if (workflow) {
            // A workflow model's table holds what the workflow published and
            // nothing else; the workflow's own publish writes it by another
            // path.
            sb.writeln("    throw const DVWorkflowWriteRefused('${ownModuleId == null ? className : '$ownModuleId.$className'}');");
          }
          _writeBeforeSave(sb, className, isNew: '_dvRead[model] == null');
          // The rules the model declares, checked before anything is
          // written: the same check Studio and the data API make.
          final List<Map<String, String>> ruled = <Map<String, String>>[
            for (final Map<String, String> f in fields)
              if ((fieldRules[f['name']] ?? const <String, Object?>{})
                  .keys
                  .any((String k) => k != 'unique'))
                f,
          ];
          if (declaresRuleList) {
            // The whole set, on every field at once: the person is told each
            // field that is wrong, not the first. Checked on what the model
            // holds, an enum as its name, a secret as typed (never as stored).
            sb.writeln('    await _dvRules.check(<String, Object?>{');
            for (final Map<String, String> f in fields) {
              final String base = f['type']!.replaceAll('?', '').trim();
              final String access = studioEnums.containsKey(base)
                  ? (f['type']!.endsWith('?') ? 'model.${f['name']}?.name' : 'model.${f['name']}.name')
                  : 'model.${f['name']}';
              sb.writeln("      '${f['name']}': $access,");
            }
            sb.writeln('    });');
          } else if (ruled.isNotEmpty) {
            sb.writeln("    dvCheckModelRules('$className', const <DVStudioFieldSpec>[");
            for (final Map<String, String> f in ruled) {
              sb.writeln("      DVStudioFieldSpec(name: '${f['name']}', type: '${f['type']}'${dvStudioFieldRulesSource(fieldRules[f['name']])}),");
            }
            sb.writeln('    ], <String, Object?>{');
            for (final Map<String, String> f in ruled) {
              sb.writeln("      '${f['name']}': model.${f['name']},");
            }
            sb.writeln('    });');
          }
          if (local) {
            // The device has one writer, so a record built by hand replaces
            // the one stored under its key, as an offline model's save does,
            // and nothing is checked against a version somebody else moved.
            sb.writeln('    final read = _dvRead[model] ?? await _dvRecords().read(model.$keyField);');
          } else {
            sb.writeln('    final read = _dvRead[model];');
          }
          sb.writeln('    final written = await _dvRecords().write(');
          sb.writeln('      <String, Object?>{');
          for (final Map<String, String> f in fields) {
            sb.writeln("        '${f['name']}': ${toParam(f)},");
          }
          sb.writeln('      },');
          sb.writeln('      base: read,');
          // A write with no read version used to replace the row at whatever
          // version it found: the lost update, for every model built by hand.
          sb.writeln(
            local
                ? '      onConflict: DVConflict.lastWriteWins,'
                : '      onConflict: onConflict,',
          );
          sb.writeln('    );');
          // The writer that created or wrote the row knows its version, so it
          // saves again against that; a discarded write left the row alone.
          sb.writeln('    if (!written.discarded) _dvRead[model] = written.record;');
          sb.writeln('    await DVModelSync.publish<$className>(');
          sb.writeln('      model,');
          sb.writeln('      kind: written.inserted');
          sb.writeln('          ? DVModelChangeKind.created');
          sb.writeln('          : DVModelChangeKind.updated,');
          sb.writeln('    );');
          sb.writeln('    await DVModelObservers.afterSave<$className>(model, isNew: written.inserted);');
          if (semantic) {
            // Saving is what indexes it. The queue does the embedding, so
            // this returns as soon as the job is written.
            sb.writeln('    await _dvSemanticIndex?.indexed(model);');
          }
          if (searchIndexed) {
            sb.writeln('    await _dvSearchIndex?.indexed(model);');
          }
          sb.writeln('    return model;');
          sb.writeln('  }');
          sb.writeln();
          sb.writeln('  /// Removes [model] and publishes the deletion. Refused');
          sb.writeln('  /// with [DVConflictError] when a loaded model\'s row has');
          sb.writeln('  /// moved since it was read.');
          sb.writeln('  static Future<void> destroy($className model) async {');
          if (workflow) {
            sb.writeln("    throw const DVWorkflowWriteRefused('${ownModuleId == null ? className : '$ownModuleId.$className'}');");
          }
          sb.writeln('    await DVModelObservers.beforeDelete<$className>(model);');
          sb.writeln(
            local
                ? '    await _dvRecords().delete(model.$keyField);'
                : '    await _dvRecords().delete(model.$keyField, base: _dvRead[model]);',
          );
          sb.writeln('    _dvRead[model] = null;');
          sb.writeln(
            '    await DVModelSync.publish<$className>(model, kind: DVModelChangeKind.deleted);',
          );
          sb.writeln('    await DVModelObservers.afterDelete<$className>(model);');
          if (semantic) {
            sb.writeln(
              '    await _dvSemanticIndex?.removed(model.$keyField);',
            );
          }
          if (searchIndexed) {
            sb.writeln('    await _dvSearchIndex?.removed(model.$keyField);');
          }
          sb.writeln('  }');
          }
          if (softDelete) {
            for (final String member in <String>['restore']) {
              if (fields.any((Map<String, String> f) => f['name'] == member)) {
                throw StateError(
                  'Dartvel: $sourceClassName declares softDelete: true and a '
                  'field named $member, which the generated $className.$member '
                  'would clash with. Rename the field.',
                );
              }
            }
            sb.writeln();
            sb.writeln('  /// Brings back the soft-deleted [$className] whose');
            sb.writeln('  /// $keyField matches, and publishes the restore. Refused');
            sb.writeln('  /// with DVRestoreConflictError (DV-HISTORY-006) when a live');
            sb.writeln('  /// record holds one of its unique fields.');
            sb.writeln('  static Future<$className> restore(String $keyField) async {');
            sb.writeln('    final records = _dvRecords();');
            sb.writeln('    final before = await records.read($keyField, withDeleted: true);');
            sb.writeln('    if (before != null) await DVModelObservers.beforeRestore<$className>(await _dvLoadOne(before));');
            sb.writeln('    final record = await records.restore($keyField);');
            sb.writeln('    final model = await _dvLoadOne(record);');
            // Only a restore that happened is published: a live record asked
            // to be restored was not deleted, and watchers saw nothing change.
            sb.writeln('    if (before?.deletedAt != null) {');
            sb.writeln(
              '      await DVModelSync.publish<$className>(model, kind: DVModelChangeKind.restored);',
            );
            sb.writeln('      await DVModelObservers.afterRestore<$className>(model);');
            if (searchIndexed) {
              sb.writeln('      await _dvSearchIndex?.indexed(model);');
            }
            sb.writeln('    }');
            sb.writeln('    return model;');
            sb.writeln('  }');
            sb.writeln();
          }
          sb.writeln();
          sb.writeln('  /// Generated CRUD admin for [$className].');
          sb.writeln('  ///');
          sb.writeln('  /// One call rather than a generated screen: the model');
          sb.writeln('  /// supplies list, blank, save, delete and its own');
          sb.writeln('  /// form, and DVModelAdmin is the screen around them.');
          sb.writeln('  ///');
          sb.writeln('  /// Each action is asked of the model\'s policy about [as],');
          sb.writeln('  /// the application\'s own user, or DV.Auth.currentUser when');
          sb.writeln('  /// it is null, and one the policy refuses is not offered.');
          sb.writeln('  ///');
          sb.writeln('  /// Deprecated: Studio\'s Data screen (`/__studio/models`) lists,');
          sb.writeln('  /// creates, edits and deletes records behind the Studio grant,');
          sb.writeln('  /// and `$className.query.Table()` draws them in a screen of');
          sb.writeln('  /// your own. Removed in the release after 3.53.');
          sb.writeln("  @Deprecated('Use Studio\\'s Data screen, or $className.query.Table() in a screen of your own. Removed after 3.53.')");
          sb.writeln('  static Widget Admin({Object? as}) {');
          sb.writeln('    return DVModelAdmin<$className>(');
          sb.writeln('      as: as,');
          sb.writeln("      title: '$className',");
          // A model with a query is read a page at a time, in the order of its
          // key; one without (offline) still lists what its device holds.
          if (offlineStrategy == null && _hasKeyField(fields)) {
            sb.writeln('      loadPage: (int page, int perPage) => query');
            sb.writeln('          .orderBy((row) => <DVOrder<$className>>[row.$keyField.asc])');
            sb.writeln('          .paginate(page: page, perPage: perPage),');
          } else {
            sb.writeln('      load: all,');
          }
          sb.writeln('      save: save,');
          sb.writeln('      destroy: destroy,');
          // The registered factory is the same blank the form falls back to,
          // so New and an empty form agree on what a new record looks like.
          sb.writeln(
            '      blank: () => createDVModel<$className>()!,',
          );
          sb.writeln(
            "      label: ($className model) => '\${model.$keyField}',",
          );
          sb.writeln(
            '      form: ($className model, void Function($className) onSubmit) =>',
          );
          sb.writeln('          _dvFormWith(model, onSubmit),');
          sb.writeln('    );');
          sb.writeln('  }');
          sb.writeln();
          sb.writeln('  /// Calls [callback] with every stored [$className]');
          sb.writeln('  /// now and again after each change, per the spec\'s');
          sb.writeln('  /// `Model.watch((models) { ... })`.');
          sb.writeln(
            '  static Future<DVModelWatch> watch(void Function(core.List<$className>) callback) async {',
          );
          sb.writeln('    Future<void> emit() async => callback(await all());');
          sb.writeln('    await emit();');
          sb.writeln(
            '    final subscription = DVModelSync.changes<$className>().listen((_) { emit(); });',
          );
          sb.writeln('    return DVModelWatch(subscription);');
          sb.writeln('  }');
        }

        // Billing metadata, so something can read what the annotation said.
        // In the class rather than in the extension below it: a static
        // declared in an extension is reached as ExtensionName.member and
        // never as Model.member, so this was emitted and Product.nativePrice
        // still did not exist.
        //
        // A model that is not billable says so rather than being silent,
        // because "no answer" and "not for sale" are different and only one
        // of them is a bug.
        sb.writeln();
        sb.writeln('  /// Whether [$className] is recorded as billable.');
        sb.writeln('  static const bool billable = $billable;');
        sb.writeln();
        sb.writeln('  /// The price [$className] carries in the project\'s');
        sb.writeln('  /// native currency, or null when it declares none.');
        sb.writeln(
          nativePrice == null
              ? '  static const DVMoney? nativePrice = null;'
              : "  static final DVMoney? nativePrice = DVMoney(amount: $nativePrice, currency: '$nativeCurrency');",
        );

        // Importing into an Article is Article.importCsv, and exporting is
        // Article.exportCsv. ArticleImport and ArticleExport were two more
        // names for one model's own capabilities; they stay as the private
        // machinery the model reaches for.
        sb.writeln();
        sb.writeln('  /// Reads [$className] rows from a file.');
        sb.writeln('  ///');
        sb.writeln('  /// The result carries what parsed and, row by row, what');
        sb.writeln('  /// did not, so a bad line names itself instead of');
        sb.writeln('  /// failing the file.');
        sb.writeln(
          '  static DVImportResult<$className> importCsv(String content) => _${className}Import.csv(content);',
        );
        sb.writeln(
          '  static DVImportResult<$className> importNdjson(String content) => _${className}Import.ndjson(content);',
        );
        sb.writeln(
          '  static DVImportResult<$className> importExcel(String content) => _${className}Import.excel(content);',
        );
        sb.writeln();
        sb.writeln('  /// The same read, one chunk per job, so a large file');
        sb.writeln('  /// survives a restart and resumes where it stopped.');
        sb.writeln(
          '  static Future<core.List<DVJobEnvelope<DVImportChunk>>> importResumableCsv(String content, {String queue = \'imports\', int chunkSize = 500}) => _${className}Import.resumableCsv(content, queue: queue, chunkSize: chunkSize);',
        );
        sb.writeln(
          '  static Future<core.List<DVJobEnvelope<DVImportChunk>>> importResumableNdjson(String content, {String queue = \'imports\', int chunkSize = 500}) => _${className}Import.resumableNdjson(content, queue: queue, chunkSize: chunkSize);',
        );
        sb.writeln();
        sb.writeln('  /// Writes [$className] rows out. A sensitive field is');
        sb.writeln('  /// left out unless it is asked for by name.');
        sb.writeln(
          '  static DVExportResult exportCsv(Iterable<$className> items, {String fileName = \'${className.toLowerCase()}s.csv\', DVExportOptions<$className> options = const DVExportOptions<$className>()}) => _${className}Export.csv(items, fileName: fileName, options: options);',
        );
        sb.writeln(
          '  static DVExportResult exportJson(Iterable<$className> items, {String fileName = \'${className.toLowerCase()}s.json\', DVExportOptions<$className> options = const DVExportOptions<$className>()}) => _${className}Export.json(items, fileName: fileName, options: options);',
        );
        sb.writeln(
          '  static DVExportResult exportNdjson(Iterable<$className> items, {String fileName = \'${className.toLowerCase()}s.ndjson\', DVExportOptions<$className> options = const DVExportOptions<$className>()}) => _${className}Export.ndjson(items, fileName: fileName, options: options);',
        );
        sb.writeln();
        sb.writeln('  /// The same write, a chunk at a time, so a large export');
        sb.writeln('  /// never holds every row in memory at once.');
        sb.writeln(
          '  static Stream<DVExportResult> exportStreamCsv(Iterable<$className> items, {String fileName = \'${className.toLowerCase()}s.csv\', DVExportOptions<$className> options = const DVExportOptions<$className>()}) => _${className}Export.streamCsv(items, fileName: fileName, options: options);',
        );
        sb.writeln(
          '  static Stream<DVExportResult> exportStreamNdjson(Iterable<$className> items, {String fileName = \'${className.toLowerCase()}s.ndjson\', DVExportOptions<$className> options = const DVExportOptions<$className>()}) => _${className}Export.streamNdjson(items, fileName: fileName, options: options);',
        );

        // Searching an Article is Article.search. A companion class made the
        // reader learn a second name -- ArticleSearch -- for one model's own
        // capability, and put the tuning and the provider there too.
        if (isSearchableModel || searchableFields.isNotEmpty) {
          final searchFields =
              (searchableFields.isEmpty ? fields : searchableFields)
                  .where(
                    (Map<String, String> field) =>
                        !sensitiveFieldNames.contains(field['name']),
                  )
                  .toList(growable: false);
          sb.writeln();
          sb.writeln('  /// Ranking configured under `dartvel.search` in');
          sb.writeln('  /// pubspec.yaml, in one place rather than at each call.');
          sb.writeln(
            '  static const DVSearchTuning searchTuning = $searchTuningSrc;',
          );
          sb.writeln();
          sb.writeln(
            '  static DVSearchProvider<$className, ${className}Facets> _searchProvider = const DVUnconfiguredSearchProvider<$className, ${className}Facets>();',
          );
          sb.writeln();
          sb.writeln('  static DVSearchIndex<$className>? _dvSearchIndex;');
          sb.writeln();
          sb.writeln('  /// Where searching this model goes. A provider that can');
          sb.writeln('  /// be written to (Meilisearch, Algolia, OpenSearch) is also');
          sb.writeln('  /// where saving a [$className] puts its document, through a');
          sb.writeln('  /// queued job, and destroying one removes it.');
          sb.writeln(
            '  static void useSearchProvider(DVSearchProvider<$className, ${className}Facets> provider) {',
          );
          sb.writeln('    _searchProvider = provider;');
          sb.writeln('    _dvSearchIndex = null;');
          sb.writeln('    if (provider is DVSearchIndexWriter) {');
          sb.writeln('      _dvSearchIndex = DVSearchIndex<$className>(');
          sb.writeln("        name: '${className.toLowerCase()}',");
          sb.writeln('        writer: provider as DVSearchIndexWriter,');
          sb.writeln("        idField: '$keyField',");
          sb.writeln('        idOf: ($className record) => record.$keyField,');
          sb.writeln(
            '        document: ($className record) => record.toPublicJson(),',
          );
          sb.writeln('        load: $className.find,');
          if (tenantScoped) {
            // The job runs as the tenant that saved the record, so the
            // tenant now is the record's.
            sb.writeln(
              '        tenantOf: ($className record) => $tenantValue,',
            );
          }
          sb.writeln('      );');
          sb.writeln('    }');
          sb.writeln('  }');
          sb.writeln();
          sb.writeln('  /// Queues every stored [$className] to be indexed: the');
          sb.writeln('  /// first fill of an engine, or a refill after it lost the');
          sb.writeln('  /// index. Answers how many were queued.');
          sb.writeln('  static Future<int> reindexSearch() async {');
          sb.writeln('    final index = _dvSearchIndex;');
          sb.writeln('    if (index == null) {');
          sb.writeln('      throw StateError(');
          sb.writeln(
            "        '$className.reindexSearch needs $className.useSearchProvider(...) with a provider that can be written to.',",
          );
          sb.writeln('      );');
          sb.writeln('    }');
          sb.writeln('    return index.reindex(await all());');
          sb.writeln('  }');
          sb.writeln();
          sb.writeln('  /// Searches [$className].');
          sb.writeln(
            '  static Future<DVSearchResultPage<$className>> search(',
          );
          sb.writeln('    String value, {');
          sb.writeln('    ${className}Facets? facets,');
          sb.writeln('    int page = 1,');
          sb.writeln('    int perPage = 20,');
          sb.writeln('  }) =>');
          sb.writeln('      _searchProvider.query(');
          sb.writeln('        value,');
          sb.writeln('        facets: facets,');
          sb.writeln('        page: page,');
          sb.writeln('        perPage: perPage,');
          sb.writeln('      );');
          // Kept so the facet fields cannot drift from what is indexed.
          if (searchFields.isEmpty) sb.writeln();
        }

        // Who may see a change is a fact about the model, so it is set on the
        // model. Naming DVModelSync to say it put the delivery machinery in
        // the application's hands for one line of policy.
        sb.writeln();
        sb.writeln('  /// Which [$className] changes reach a watcher. Called');
        sb.writeln('  /// with the model a change carries; false withholds it.');
        sb.writeln(
          '  static void syncPolicy(bool Function($className model) allow) {',
        );
        sb.writeln('    DVModelSync.registerPolicy<$className>(allow);');
        sb.writeln('  }');

        if (offlineStrategy != null) {
          // The device's copy, built from the table, key and columns
          // declared once, above. The server side of replay is the generated
          // backend's, built from the same declaration through the model's
          // spec; neither is a member an application names.
          final String offlineColumns = <String>[
            if (tenantScoped) tenantColumn,
            ...fields.map((Map<String, String> f) => f['name']!),
          ].map((String c) => "'$c'").join(', ');
          sb.writeln();
          sb.writeln('  /// Where this record stands relative to the server:');
          sb.writeln('  /// pending while it waits, syncing, synced, conflicted');
          sb.writeln('  /// when the server kept something else, or rejected');
          sb.writeln('  /// when the server refused it. The current state first,');
          sb.writeln('  /// then each change.');
          sb.writeln('  Stream<DVSyncState> get syncState async* {');
          sb.writeln('    final store = await $className._dvOffline();');
          sb.writeln('    yield store.syncStateOf($keyField);');
          sb.writeln('    yield* store.watchSyncState($keyField);');
          sb.writeln('  }');
          sb.writeln();
          sb.writeln('  /// The device copy\'s shape, from what the model declares.');
          sb.writeln(
            '  static DVRecordTable _dvOfflineTable(DVDatabaseAdapter database) =>',
          );
          sb.writeln('      DVRecordTable(');
          sb.writeln("        table: '$tableName',");
          sb.writeln("        key: '$keyField',");
          sb.writeln('        columns: const <String>[$offlineColumns],');
          if (sensitiveFieldNames.isNotEmpty) {
            sb.writeln(
              "        sensitive: const <String>{${sensitiveFieldNames.map((String n) => "'$n'").join(', ')}},",
            );
          }
          if (!versioned) sb.writeln('        versioned: false,');
          if (softDelete) sb.writeln('        softDelete: true,');
          if (tenantScoped) {
            // The same scope every ordinary read and write carries. Without
            // it a device signed into one tenant replayed writes onto a
            // table with no tenant filter at all: the row it wrote belonged
            // to nobody, and the stored row the server read back when it
            // resolved a conflict could be another tenant's of the same key.
            // Read when the statement runs, not captured once.
            sb.writeln(
              "        scope: DVRecordScope('$tenantColumn', $tenantValue),",
            );
          }
          sb.writeln('        database: database,');
          sb.writeln('      );');
        }

        if (semantic) {
          // The prose the model already declares: what it says is searchable,
          // plus its title and its main content, which are prose by
          // definition. A sensitive field is never embedded -- its text would
          // reach the vector store and every result that matched it.
          final Set<String> semanticNames = <String>{
            ...searchableFields.map((Map<String, String> f) => f['name']!),
            if (pageTitleField != null) pageTitleField,
            // The annotated main content, or with none the page's fallback of
            // every text field -- but only when the model declared no
            // searchable fields. A model that said which fields are prose has
            // said it; the fallback embedded its paths and slugs as well.
            if (mainContentField != null)
              mainContentField
            else if (searchableFields.isEmpty)
              ...mainContentCandidates,
          };
          final semanticFields = fields
              .where(
                (Map<String, String> field) =>
                    field['type'] == 'String' &&
                    field['name'] != keyField &&
                    !sensitiveFieldNames.contains(field['name']) &&
                    (semanticNames.isEmpty ||
                        semanticNames.contains(field['name'])),
              )
              .toList(growable: false);
          sb.writeln();
          sb.writeln(
            '  static DVSemanticIndex<$className>? _dvSemanticIndex;',
          );
          sb.writeln();
          sb.writeln('  /// Where embedding and vector search for this model');
          sb.writeln('  /// go. Saving a record indexes it from then on, and');
          sb.writeln('  /// destroying one removes it.');
          sb.writeln('  ///');
          sb.writeln('  /// The id, the fields, the loader, the sensitive set');
          sb.writeln('  /// and the JSON come from the model.');
          sb.writeln('  static void useSemanticSearch({');
          sb.writeln('    required DVEmbedder embedder,');
          sb.writeln('    DVVectorAdapter? vectors,');
          sb.writeln('    DVChunking chunking = const DVChunking(),');
          sb.writeln('    String queue = \'semantic\',');
          sb.writeln('  }) {');
          sb.writeln('    _dvSemanticIndex = DVSemanticIndex<$className>(');
          sb.writeln("      name: '${className.toLowerCase()}',");
          sb.writeln('      embedder: embedder,');
          sb.writeln(
            '      vectors: vectors ?? DVInMemoryVectorAdapter(),',
          );
          sb.writeln(
            '      idOf: ($className record) => record.$keyField,',
          );
          sb.writeln(
            '      fields: <String, String Function($className)>{',
          );
          for (final Map<String, String> field in semanticFields) {
            sb.writeln(
              "        '${field['name']}': ($className record) => record.${field['name']},",
            );
          }
          sb.writeln('      },');
          sb.writeln('      load: $className.find,');
          sb.writeln('      sensitiveFields: $className.sensitiveFields,');
          if (tenantScoped) {
            sb.writeln(
              '      tenantOf: ($className record) => record.tenantId,',
            );
          }
          if (isSearchableModel || searchableFields.isNotEmpty) {
            // The model's own keyword search, for keyword and hybrid modes,
            // read when a query runs so a provider set later is the one used.
            sb.writeln(
              '      keyword: DVDeferredSearchProvider<$className>(() => _searchProvider),',
            );
          }
          sb.writeln(
            '      toJson: ($className record) => record.toPublicJson(),',
          );
          sb.writeln('      chunking: chunking,');
          sb.writeln('      queue: queue,');
          sb.writeln('    );');
          sb.writeln('  }');
          sb.writeln();
          sb.writeln('  /// Searches the vectors. Answers nothing until');
          sb.writeln('  /// [useSemanticSearch] has been called.');
          sb.writeln(
            '  static Future<DVSemanticPage<$className>> semanticSearch(',
          );
          sb.writeln('    String text, {');
          sb.writeln('    DVSearchMode mode = DVSearchMode.semantic,');
          sb.writeln('    int limit = 10,');
          sb.writeln('    double minScore = 0,');
          sb.writeln('  }) async {');
          sb.writeln('    final index = _dvSemanticIndex;');
          sb.writeln('    if (index == null) {');
          sb.writeln('      throw StateError(');
          sb.writeln(
            "        '$className.semanticSearch needs $className.useSemanticSearch(...) first.',",
          );
          sb.writeln('      );');
          sb.writeln('    }');
          sb.writeln(
            '    return index.query(text, mode: mode, limit: limit, minScore: minScore);',
          );
          sb.writeln('  }');
          sb.writeln();
          sb.writeln('  /// Embeds every stored [$className] the index does not');
          sb.writeln('  /// have yet, now, and returns how many records it holds.');
          sb.writeln('  ///');
          sb.writeln('  /// Saving enqueues the embedding for a worker, so records');
          sb.writeln('  /// stored before [useSemanticSearch], or by a process with');
          sb.writeln('  /// no worker, are found only after this. A run that stops');
          sb.writeln('  /// part-way resumes rather than paying twice.');
          sb.writeln('  static Future<int> semanticBackfill() async {');
          sb.writeln('    final index = _dvSemanticIndex;');
          sb.writeln('    if (index == null) {');
          sb.writeln('      throw StateError(');
          sb.writeln(
            "        '$className.semanticBackfill needs $className.useSemanticSearch(...) first.',",
          );
          sb.writeln('      );');
          sb.writeln('    }');
          sb.writeln(
            '    final result = await index.backfill(await $className.all(), complete: true);',
          );
          sb.writeln('    return result.processed;');
          sb.writeln('  }');
        }
        sb.writeln('}');

        sb.writeln();
        // The instance form is an extension because a class cannot hold a
        // static Form and an instance Form under one name. Generated per
        // model so it can save, which the generic alias on T cannot: T has
        // no save().
        sb.writeln(
          '/// The form that edits one [$className].',
        );
        sb.writeln('///');
        sb.writeln(
          '/// Model.Form() creates a record; model.Form() edits that record.',
        );
        sb.writeln(
          '/// Neither takes a callback: saving is what the form does, and',
        );
        sb.writeln(
          '/// whether this reader may is the policy\'s answer.',
        );
        sb.writeln('extension ${className}FormX on $className {');
        sb.writeln(
          '  Widget Form() => DVForm<$className>(this, ($className model) => model.save());',
        );
        sb.writeln('}');

        sb.writeln();
        sb.writeln(
          '/// Generated model-aware page component for [$className].',
        );
        sb.writeln('class ${className}PageComponent {');
        sb.writeln('  const ${className}PageComponent._();');
        sb.writeln();
        sb.writeln(
          '  /// Renders a collection page for already-loaded models.',
        );
        sb.writeln('  Widget call(');
        sb.writeln('    Iterable<$className> models, {');
        sb.writeln('    Widget Function($className)? builder,');
        sb.writeln('  }) {');
        sb.writeln('    return DVBox.list([');
        sb.writeln("      const DVText('$className'),");
        sb.writeln('      $className.List(models, builder: builder),');
        sb.writeln('    ]);');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln('  /// Renders a detail page for an already-loaded model.');
        sb.writeln('  Widget sync(');
        sb.writeln('    $className model, {');
        sb.writeln('    Widget Function($className)? builder,');
        sb.writeln('  }) {');
        // A page renders the semantic composition; Card stays the compact
        // representation used inside lists and tables.
        sb.writeln('    final render = builder ?? $className.PageBody;');
        sb.writeln('    return render(model);');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln('  /// Renders a detail page from a future.');
        sb.writeln('  Widget async(');
        sb.writeln('    Future<$className> model, {');
        sb.writeln('    $className? initialData,');
        sb.writeln('    Widget Function($className)? builder,');
        sb.writeln(
          "    Widget loading = const DVText('Loading $className...'),",
        );
        sb.writeln('    Widget Function(String message)? errorBuilder,');
        sb.writeln('  }) {');
        sb.writeln('    return FutureBuilder<$className>(');
        sb.writeln('      future: model,');
        sb.writeln('      initialData: initialData,');
        sb.writeln('      builder: (context, snapshot) {');
        sb.writeln('        if (snapshot.hasError) {');
        sb.writeln('          final message = snapshot.error.toString();');
        sb.writeln(
          '          return errorBuilder?.call(message) ?? DVText(message);',
        );
        sb.writeln('        }');
        sb.writeln('        final value = snapshot.data;');
        sb.writeln('        if (value == null) return loading;');
        sb.writeln('        return sync(value, builder: builder);');
        sb.writeln('      },');
        sb.writeln('    );');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln('  /// Renders a detail page from a Dartvel signal.');
        sb.writeln('  Widget signal(');
        sb.writeln('    DVSignal<$className> model, {');
        sb.writeln('    Widget Function($className)? builder,');
        sb.writeln('  }) {');
        sb.writeln('    return sync(model.value, builder: builder);');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln('  /// Resolves and renders a detail page by id.');
        sb.writeln('  Widget fromId(');
        sb.writeln('    String id, {');
        sb.writeln(
          '    required Future<$className> Function(String id) findById,',
        );
        sb.writeln(
          '    DVModelPageDataMode dataMode = $className.pageDataMode,',
        );
        sb.writeln('    $className? cachedModel,');
        sb.writeln('    Widget Function($className)? builder,');
        sb.writeln(
          "    Widget loading = const DVText('Loading $className...'),",
        );
        sb.writeln('    Widget Function(String message)? errorBuilder,');
        sb.writeln('  }) {');
        sb.writeln('    if (dataMode == DVModelPageDataMode.cached &&');
        sb.writeln('        cachedModel != null) {');
        sb.writeln('      return sync(cachedModel, builder: builder);');
        sb.writeln('    }');
        sb.writeln('    final initialData =');
        sb.writeln(
          '        dataMode == DVModelPageDataMode.staleWhileRevalidate',
        );
        sb.writeln('            ? cachedModel');
        sb.writeln('            : null;');
        sb.writeln('    return async(');
        sb.writeln('      findById(id),');
        sb.writeln('      initialData: initialData,');
        sb.writeln('      builder: builder,');
        sb.writeln('      loading: loading,');
        sb.writeln('      errorBuilder: errorBuilder,');
        sb.writeln('    );');
        sb.writeln('  }');
        sb.writeln('}');

        // Generate extension
        sb.writeln();
        sb.writeln('/// Dartvel generated extension for [$className]');
        sb.writeln('extension ${className}DartvelExtension on $className {');

        // toJson
        sb.writeln('  /// Serializes [$className] to a JSON map.');
        sb.writeln('  Map<String, Object?> toJson() => {');
        for (final field in fields) {
          final name = field['name']!;
          sb.writeln("    '$name': ${_jsonValue(field, studioEnums, studioModelNames)},");
        }
        sb.writeln('  };');

        // toPublicJson (excludes @DVModel.sensitiveField() fields)
        sb.writeln();
        sb.writeln(
          '  /// Serializes [$className] for client/public output, omitting',
        );
        sb.writeln('  /// @DVModel.sensitiveField() fields.');
        sb.writeln('  Map<String, Object?> toPublicJson() => {');
        for (final field in fields) {
          final name = field['name']!;
          if (sensitiveFieldNames.contains(name)) continue;
          sb.writeln("    '$name': ${_jsonValue(field, studioEnums, studioModelNames)},");
        }
        sb.writeln('  };');

        // copyWith
        sb.writeln();
        sb.writeln(
          '  /// Returns a copy of [$className] with the given fields replaced.',
        );
        // An already-nullable field is already optional here; appending a
        // second `?` is a syntax error, not a more optional parameter.
        final params = fields.map((f) {
          final type = f['type']!;
          return '${type.endsWith('?') ? type : '$type?'} ${f['name']}';
        }).join(', ');
        sb.writeln('  $className copyWith({$params}) {');
        sb.writeln('    final dvCopy = $className(');
        for (final field in fields) {
          final name = field['name']!;
          sb.writeln('      $name: $name ?? this.$name,');
        }
        sb.writeln('    );');
        if (keyField != null) {
          // `order.copyWith(quantity: 3).save()` is the edit of a record that
          // was read, and has to be checked against that read like one.
          sb.writeln('    final dvRead = $className._dvRead[this];');
          sb.writeln('    if (dvRead != null) $className._dvRead[dvCopy] = dvRead;');
        }
        sb.writeln('    return dvCopy;');
        sb.writeln('  }');

        // Instance persistence.
        //
        // There is no sync(). Saving is what publishes the change, and a
        // model that has to be told to sync is not realtime: the surface
        // carried two ways to do one thing, and the second one said that
        // syncing is something an application triggers.
        if (fields.isNotEmpty) {
          sb.writeln();
          sb.writeln('  /// Stores this model and publishes the change, checked');
          sb.writeln('  /// against the version it was read at; see [$className.save].');
          sb.writeln('  Future<$className> save({DVConflict onConflict = DVConflict.ask}) =>');
          sb.writeln('      $className.save(this, onConflict: onConflict);');
          sb.writeln();
          sb.writeln('  /// Removes this model and publishes the deletion.');
          sb.writeln('  Future<void> destroy() => $className.destroy(this);');
          if (history != null) {
            if (fields.any((Map<String, String> f) => f['name'] == 'history')) {
              throw StateError(
                'Dartvel: $sourceClassName declares history: and a field named '
                'history. The generated model.history() would be hidden by the '
                'field, so the change log could not be read. Rename the field.',
              );
            }
            sb.writeln();
            sb.writeln('  /// Who changed this model, what and when, oldest first.');
            sb.writeln('  /// Sensitive fields are recorded as changed, never as values.');
            sb.writeln(
              '  Future<List<DVHistoryEntry>> history() => $className._dvRecords().history($keyField);',
            );
            if (fields.any((Map<String, String> f) => f['name'] == 'revert')) {
              throw StateError(
                'Dartvel: $sourceClassName declares history: and a field named '
                'revert, which the generated model.revert() would clash with. '
                'Rename the field.',
              );
            }
            sb.writeln();
            sb.writeln('  /// Puts this record back as it was after [to], as a new');
            sb.writeln('  /// change: the entries in between stay, and inside');
            sb.writeln('  /// DV.transaction it rolls back with the rest.');
            sb.writeln('  ///');
            sb.writeln('  /// Checked against the version this model was read at, as');
            sb.writeln('  /// a save is, so it never reverts a change made since.');
            sb.writeln('  /// Sensitive fields changed since [to] cannot be put back');
            sb.writeln('  /// and are named in DVRevertResult.unrestored');
            sb.writeln('  /// (DV-HISTORY-003).');
            sb.writeln('  Future<DVRevertResult> revert({required DVHistoryEntry to}) async {');
            sb.writeln('    final records = $className._dvRecords();');
            sb.writeln('    final read = $className._dvRead[this];');
            if (versioned) {
              // A model built by hand read nothing, so it cannot say which
              // version it means to revert from.
              sb.writeln('    if (read == null) {');
              sb.writeln('      final current = await records.read($keyField, withDeleted: true);');
              sb.writeln('      throw DVConflictError(');
              sb.writeln('        table: records.table,');
              sb.writeln('        key: $keyField,');
              sb.writeln('        mine: const <String, Object?>{},');
              sb.writeln('        theirs: current?.values ?? const <String, Object?>{},');
              sb.writeln('        base: null,');
              sb.writeln('        expectedVersion: null,');
              sb.writeln('        actualVersion: current?.version ?? 0,');
              sb.writeln('      );');
              sb.writeln('    }');
            }
            sb.writeln('    final result = await records.revert($keyField, to: to, base: read);');
            sb.writeln(
              '    await DVModelSync.publish<$className>(await $className._dvLoadOne(result.record), kind: DVModelChangeKind.updated);',
            );
            sb.writeln('    return result;');
            sb.writeln('  }');
          }
        }

        // Database metadata
        sb.writeln();
        sb.writeln('  /// Database table name for [$className].');
        sb.writeln('  String get tableName => $tableExpr;');
        sb.writeln();
        sb.writeln('  /// SQL statement to create the [$className] table.');
        final columnNames = <String>[
          if (tenantScoped) tenantColumn,
          ...fields.map((f) => f['name']!),
        ];
        // The record table's bookkeeping columns follow the fields, typed:
        // the version is NOT NULL DEFAULT 1 so that no row, created here or
        // migrated from before, holds a version a conditional write can
        // never match.
        // Typed columns: a number is a number to the database, so it orders
        // and compares as one (a TEXT column answers 9 > 10000). A column
        // that is a key or in an index is VARCHAR(255), because MySQL cannot
        // index TEXT. The key is the primary key, except on a tenant-scoped
        // table, where keys are unique per tenant: a composite unique index.
        final Set<String> indexedColumns = <String>{
          if (keyField != null) keyField,
          for (final f in fields)
            if (fieldRules[f['name']]?['unique'] == true) f['name']!,
          for (final ({List<String> fields, bool unique}) index in modelIndexes)
            ...index.fields,
          for (final _Relation r in relations)
            if (r.source == className) r.field,
        };
        final fieldColumns = <DVRecordColumn>[
          for (final field in fields)
            DVRecordColumn(field['name']!,
              type: _columnSqlType(
                field['type']!,
                studioEnums,
                indexed: indexedColumns.contains(field['name']),
                reference: referenceFields.containsKey(field['name']),
              ),
              nullable: true,
              primaryKey: !tenantScoped && field['name'] == keyField,
              defaultSql: dvModelDefaultSql(field,
                encrypted: encryptedFieldNames.contains(field['name']))),
        ];
        final cols = <String>[
          if (tenantScoped) '"$tenantColumn" VARCHAR(255)',
          ...fieldColumns.map((c) => c.definition),
          ...dvRecordColumns.map((DVRecordColumn c) => c.definition),
        ].join(', ');
        // SQL string defaults contain quotes. Escape them for the Dart string
        // while leaving the tenant/module interpolation in tableRef intact.
        final dartCols = cols.replaceAll('\\', '\\\\')
            .replaceAll("'", "\\'").replaceAll(r'$', r'\$')
            .replaceAll('\n', r'\n').replaceAll('\r', r'\r');
        sb.writeln(
          "  String get createTableSql => 'CREATE TABLE IF NOT EXISTS $tableRef ($dartCols)';",
        );
        // A module's tableRef is a Dart interpolation resolved at run time,
        // so there is no fixed name to migrate here: the parent's own
        // generation records the module's tables under the names the parent
        // gives them, which is where a migration has to read them from.
        // The table, the key generated find() uses and the fields, so Studio
        // on the backend reads and writes the rows this class does. A
        // module's table is its parent's decision, made at run time, so its
        // spec names the module and resolves the table through the mount the
        // way the model does.
        // Where a workflow model's draft is previewed: the page that
        // shows its records.
        final String? recordPage = workflow
            ? _recordPageOf(
                className,
                recordPages,
                generatesPublicPages ? publicPages.route : null,
                <String>{for (final Map<String, String> f in fields) f['name']!},
              )
            : null;
        // What a record is called where Studio lists or picks one: the
        // field its page takes its title from, never the key itself.
        final String? studioTitleField =
            resolvedPageTitle == keyField ? null : resolvedPageTitle;
        if (keyField != null && ownModuleId == null && !local) {
          studioManifest.add(DVStudioModelSpec(
            model: className,
            table: tableName,
            key: keyField,
            tenantScoped: tenantScoped,
            versioned: versioned,
            softDelete: softDelete,
            capture: capture,
            workflow: workflow,
            page: recordPage,
            status: modelStatusField == null
                ? null
                : DVStudioStatusSpec(
                    field: modelStatusField.field,
                    waiting: modelStatusField.waiting,
                    actions: modelStatusField.actions,
                  ),
            fields: <DVStudioFieldSpec>[
              for (final Map<String, String> f in fields)
                DVStudioFieldSpec.fromJson(<String, Object?>{
                  ...?fieldRules[f['name']],
                  ...DVStudioFieldSpec(
                    name: f['name']!,
                    type: f['type']!,
                    sensitive: sensitiveFieldNames.contains(f['name']),
                    encrypted: encryptedFieldNames.contains(f['name']),
                    options:
                        studioEnums[f['type']!.replaceAll('?', '').trim()],
                    relation: dvStudioRelationOf(
                      f['name']!,
                      f['type']!.replaceAll('?', '').trim(),
                      studioModelNames,
                      className,
                    ),
                    sortOrder: f['name'] == sortOrderField,
                    hasDefault: _hasDefault(f),
                  ).toJson(),
                }),
            ],
            indexes: <DVStudioIndexSpec>[
              for (final ({List<String> fields, bool unique}) index
                  in modelIndexes)
                DVStudioIndexSpec(fields: index.fields, unique: index.unique),
            ],
            access: modelAccess == null
                ? null
                : DVModelAccess.fromJson(modelAccess),
            titleField: studioTitleField,
          ).toManifest());
        }
        if (keyField != null && !local) {
          studioSpecs.add(
            '  DVStudioModelSpec(\n'
            "    model: '$className',\n"
            "    table: '$tableName',\n"
            "    key: '$keyField',\n"
            '    fields: <DVStudioFieldSpec>[\n'
            '${fields.map((Map<String, String> f) => "      DVStudioFieldSpec(name: '${f['name']}', type: '${f['type']}'${sensitiveFieldNames.contains(f['name']) ? ', sensitive: true' : ''}${encryptedFieldNames.contains(f['name']) ? ', encrypted: true' : ''}${_studioFieldExtras(f, studioEnums, studioModelNames, className)}${dvStudioFieldRulesSource(fieldRules[f['name']])}${f['name'] == sortOrderField ? ', sortOrder: true' : ''}${_hasDefault(f) ? ', hasDefault: true' : ''}),\n").join()}'
            '    ],\n'
            '${tenantScoped ? '    tenantScoped: true,\n' : ''}'
            '${versioned ? '' : '    versioned: false,\n'}'
            '${softDelete ? '    softDelete: true,\n' : ''}'
            // The server's own writes to a captured model -- Studio's, a
            // device's replayed ones -- are recorded as its saves are, and
            // the capture runtime backfills the tables named here.
            '${capture ? '    capture: true,\n' : ''}'
            '${workflow ? '    workflow: true,\n' : ''}'
            '${recordPage == null ? '' : "    page: '$recordPage',\n"}'
            '${modelStatusField == null ? '' : '    status: DVStudioStatusSpec(field: ${dvDartString(modelStatusField.field)}, waiting: ${dvDartString(modelStatusField.waiting)}, actions: <String, String>{${modelStatusField.actions.entries.map((MapEntry<String, String> e) => '${dvDartString(e.key)}: ${dvDartString(e.value)}').join(', ')}}),\n'}'
            // Only the models that said so. The route that applies replayed
            // writes builds its registry from these, and a spec that
            // defaulted to a strategy would put every model in it.
            '${offlineStrategy == null ? '' : '    offline: DVConflict.$offlineStrategy,\n'}'
            '${modelIndexes.isEmpty ? '' : '    indexes: <DVStudioIndexSpec>[${modelIndexes.map((({List<String> fields, bool unique}) i) => "DVStudioIndexSpec(fields: <String>[${i.fields.map((String f) => "'$f'").join(', ')}]${i.unique ? ', unique: true' : ''})").join(', ')}],\n'}'
            '${studioTitleField == null ? '' : "    titleField: '$studioTitleField',\n"}'
            '${modelAccess == null ? '' : '    access: DVModelAccess(${modelAccess.entries.map((MapEntry<String, String> e) => '${e.key}: DVAccess.${e.value}').join(', ')}),\n'}'
            '${ownModuleId == null ? '' : "    module: '$ownModuleId',\n    data: _dvModule,\n"}'
            '  ),',
          );
        }
        if (ownModuleId != null) {
          moduleTables.add(<String, Object?>{
            'table': tableName,
            'model': className,
            'module': ownModuleId,
            'tenantScoped': tenantScoped,
            'columns': <String>[
              ...columnNames,
              ...dvRecordColumns.map((DVRecordColumn c) => c.name),
            ],
            'columnTypes': <String, Object?>{
              for (final c in fieldColumns) c.name: c.toJson(),
              for (final DVRecordColumn c in dvRecordColumns) c.name: c.toJson(),
            },
            'createSql': 'CREATE TABLE IF NOT EXISTS "$tableName" ($cols)',
          });
        }
        if (ownModuleId != null && !local && tenantScoped) {
          scopedTables.add(tableName);
        }
        if (ownModuleId == null && !local) {
          if (tenantScoped) scopedTables.add(tableName);
          schemaTables.add(<String, Object?>{
            'table': tableName,
            'model': className,
            'tenantScoped': tenantScoped,
            'columns': <String>[
              ...columnNames,
              ...dvRecordColumns.map((DVRecordColumn c) => c.name),
            ],
            // What migrate adds a missing column as, where that is not
            // nullable TEXT.
            'columnTypes': <String, Object?>{
              for (final c in fieldColumns) c.name: c.toJson(),
              for (final DVRecordColumn c in dvRecordColumns)
                c.name: c.toJson(),
            },
            // A foreign key per relation to a model whose key is its primary
            // key: the database refuses a record that points at nothing.
            'foreignKeys': <Map<String, Object?>>[
              for (final _Relation r in relations)
                if (r.source == className && !r.targetTenantScoped)
                  <String, Object?>{
                    'column': r.field,
                    'references': '${r.target.toLowerCase()}s',
                    'referencesColumn': r.targetKey,
                    'onDelete': 'restrict',
                  },
            ],
            // Indexes the model asks for: declared ones, unique fields, and
            // the composite key of a tenant-scoped table.
            'indexes': <Map<String, Object?>>[
              if (tenantScoped && keyField != null)
                <String, Object?>{
                  'columns': <String>[tenantColumn, keyField],
                  'unique': true,
                },
              for (final f in fields)
                if (fieldRules[f['name']]?['unique'] == true && f['name'] != keyField)
                  <String, Object?>{
                    'columns': <String>[f['name']!],
                    'unique': true,
                  },
              // Reading a customer's orders is a query on this column.
              for (final _Relation r in relations)
                if (r.source == className)
                  <String, Object?>{'columns': <String>[r.field], 'unique': false},
              for (final ({List<String> fields, bool unique}) index in modelIndexes)
                <String, Object?>{'columns': index.fields, 'unique': index.unique},
            ],
            // The plain table name, not tableRef: tableRef is a Dart
            // interpolation that resolves the tenant's schema at run time,
            // and the migration is SQL somebody runs. Under
            // schemaPerTenant this creates the unqualified table and the
            // per-tenant schemas are not created here -- recorded as absent
            // rather than half-done, because creating them needs a list of
            // tenants that the build does not have.
            // Every name quoted, so a field called group or order is a
            // column and not a syntax error at the binary's first start.
            'createSql':
                'CREATE TABLE IF NOT EXISTS "$tableName" ($cols)',
          });
          if (history != null) {
            // The log the record table writes with every change. Made by the
            // same migration, or the model's first save is rolled back for
            // want of somewhere to write its entry (DV-HISTORY-005).
            schemaTables.add(<String, Object?>{
              'table': '${tableName}__history',
              'model': className,
              'tenantScoped': false,
              'columns': <String>[
                for (final DVRecordColumn c in dvHistoryColumns) c.name,
              ],
              'createSql': dvHistoryCreateSql(tableName),
            });
          }
        }

        sb.writeln('}');

        // Helper fromJson
        sb.writeln();
        sb.writeln('/// Helper class for parsing [$className] from JSON.');
        sb.writeln('class ${className}Parser {');
        sb.writeln('  /// Parses [$className] from a JSON map.');
        sb.writeln('  static $className fromJson(Map<String, Object?> json) {');
        sb.writeln('    return $className(');
        for (final field in fields) {
          final name = field['name']!;
          sb.writeln('      $name: ${_fromJsonValue(field, studioModelNames, studioEnums)},');
        }
        sb.writeln('    );');
        sb.writeln('  }');
        sb.writeln('}');

        sb.writeln();
        sb.writeln('/// Generated typed test factory for [$className].');
        sb.writeln(
          'class const ${className}Factory(${fields.isEmpty ? '' : '{'}',
        );
        for (final field in fields) {
          final type = field['type']!;
          final name = field['name']!;
          final nullableType = type.endsWith('?') ? type : '$type?';
          sb.writeln('  final $nullableType $name,');
        }
        sb.writeln('${fields.isEmpty ? '' : '}'}) {');
        sb.writeln('  /// Varies the identifying fields between calls.');
        sb.writeln('  ///');
        sb.writeln('  /// Without it every create() returned the same');
        sb.writeln('  /// identifier, so a test making two records silently');
        sb.writeln('  /// got one -- and the failure read as an assertion');
        sb.writeln('  /// about the wrong record rather than about the');
        sb.writeln('  /// factory.');
        sb.writeln('  static int _sequence = 0;');
        sb.writeln();
        sb.writeln('  /// Rewinds the sequence, so a test is repeatable.');
        sb.writeln('  ///');
        sb.writeln('  /// Otherwise the identifiers depend on how many tests');
        sb.writeln('  /// ran before this one, which makes a golden or a');
        sb.writeln('  /// snapshot assertion unrepeatable.');
        sb.writeln('  static void resetSequence() {');
        sb.writeln('    _sequence = 0;');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln('  ${className}Factory copyWith({');
        for (final field in fields) {
          final type = field['type']!;
          final name = field['name']!;
          final nullableType = type.endsWith('?') ? type : '$type?';
          sb.writeln('    $nullableType $name,');
        }
        sb.writeln('  }) {');
        sb.writeln('    return ${className}Factory(');
        for (final field in fields) {
          final name = field['name']!;
          sb.writeln('      $name: $name ?? this.$name,');
        }
        sb.writeln('    );');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln('  ${className}Factory admin() {');
        sb.writeln('    return copyWith(');
        for (final field in fields) {
          final type = field['type']!;
          final name = field['name']!;
          final value = _factoryAdminValue(type, name);
          if (value != null) {
            sb.writeln('      $name: $value,');
          }
        }
        sb.writeln('    );');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln('  $className create() {');
        sb.writeln('    final n = ++_sequence;');
        sb.writeln('    return $className(');
        for (final field in fields) {
          final type = field['type']!;
          final name = field['name']!;
          final defaultValue = _factoryDefaultValue(
            type: type,
            name: name,
            className: className,
            sequenced: true,
            enums: studioEnums,
            models: studioModelNames,
          );
          sb.writeln('      $name: $name ?? $defaultValue,');
        }
        sb.writeln('    );');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln('  /// [count] models, each with its own identifier.');
        sb.writeln('  ///');
        sb.writeln('  /// Every list-shaped test needs this, and writing the');
        sb.writeln('  /// loop by hand is where people reach for a shared');
        sb.writeln('  /// instance and reintroduce the duplicate-id bug.');
        sb.writeln('  List<$className> createMany(int count) {');
        sb.writeln(
            '    return List<$className>.generate(count, (_) => create());');
        sb.writeln('  }');
        sb.writeln('}');

        // Generated form controls helper
        sb.writeln();
        sb.writeln('/// Generated form controls for [$className]');
        sb.writeln('class ${className}FormControls extends DVFormControls {');
        sb.writeln('  final $className? ${className.toLowerCase()};');
        sb.writeln('  ${className}FormControls({');
        sb.writeln('    this.${className.toLowerCase()},');
        sb.writeln('    super.onSubmit,');
        sb.writeln('    super.onReset,');
        sb.writeln('  }) : super(${className.toLowerCase()});');

        for (final field in fields) {
          final name = field['name']!;
          final type = field['type']!;
          // A sensitive field stays out of generated forms unless it was
          // opted back in with @DVModel.sensitiveField(showInForms: true).
          if (sensitiveFieldNames.contains(name) &&
              !sensitiveFormFields.contains(name)) {
            continue;
          }
          var defaultVal = 'null';
          if (type == 'String') {
            defaultVal = "''";
          } else if (type == 'int') {
            defaultVal = '0';
          } else if (type == 'double') {
            defaultVal = '0.0';
          } else if (type == 'bool') {
            defaultVal = 'false';
          }

          // No default means the getter can return null, whatever the field
          // was declared as. Keeping the field's own type there made the
          // whole generated client fail to compile for a DateTime.
          final hasDefault = defaultVal != 'null';
          final getterType =
              hasDefault || type.endsWith('?') ? type : '$type?';
          sb.writeln();
          sb.writeln(
            '  $getterType get $name => ${className.toLowerCase()}?.$name'
            '${hasDefault ? ' ?? $defaultVal' : ''};',
          );
          if (type.replaceAll('?', '') == 'String') {
            // A nullable string has no text to validate until it has one;
            // calling trim() on it unconditionally does not compile.
            final subject = getterType.endsWith('?') ? '($name ?? \'\')' : name;
            final validation = name.toLowerCase().contains('email')
                ? '$subject.isNotEmpty && $subject.contains(\'@\')'
                : '$subject.trim().isNotEmpty';
            sb.writeln('  bool get ${name}IsValid => $validation;');
          }
        }
        sb.writeln('}');
        sb.writeln();
        if (keyField != null && !local) {
          sb.writeln('/// [model] as GraphQL returns it: its public fields, and the');
          sb.writeln('/// version it was read at for the client to send back.');
          sb.writeln(
            'Map<String, Object?> _dvGraphQL$className($className model) => <String, Object?>{',
          );
          sb.writeln('  ...model.toPublicJson(),');
          sb.writeln("  'dvVersion': $className._dvRead[model]?.version,");
          sb.writeln('};');
          sb.writeln();
        }
        // A plain function, not a lazy final: a lazy runs once per isolate,
        // which makes re-registration after a test reset silently a no-op.
        sb.writeln('void _register$className() {');
        // A transport cannot carry a model without a codec; registering it
        // here means cross-client sync works without app wiring.
        sb.writeln('  DVModelSync.registerCodec<$className>(');
        sb.writeln("    name: '$className',");
        sb.writeln('    encode: ($className model) => model.toJson(),');
        sb.writeln('    decode: ${className}Parser.fromJson,');
        sb.writeln('  );');
        if (offlineStrategy != null && keyField != null) {
          // Registered with the runtime as the application starts, so the
          // queue a previous session left is sent without anything touching
          // this model. A copy the server replaced is published like any
          // other change, so a watcher shows what is now true.
          sb.writeln("  DVOfflineSync.register('$offlineId', (DVDatabaseAdapter database) => DVOfflineStore(");
          sb.writeln('    table: $className._dvOfflineTable(database),');
          sb.writeln(
            '    policy: const DVOffline(strategy: DVConflict.$offlineStrategy),',
          );
          sb.writeln('    onAdopted: (DVRecord record) {');
          sb.writeln(
            '      unawaited(DVModelSync.publish<$className>($className._dvLoaded(record), kind: DVModelChangeKind.updated));',
          );
          sb.writeln('    },');
          sb.writeln('  ));');
        }
        if (keyField != null && declaresAnyRule) {
          // The rules, for a request body that decodes to this model; and how
          // DVRule.unique and DVRule.exists ask this model's table, without
          // ever naming it.
          sb.writeln('  dvRegisterModelRules<$className>($className._dvRules);');
        }
        if (keyField != null) {
          sb.writeln('  dvRegisterModelProbe<$className>(DVModelProbe(');
          sb.writeln("    key: '$keyField',");
          sb.writeln('    has: (String field, Object? value, {Object? exceptKey}) =>');
          sb.writeln('        $className._dvRecords().hasValue(field, value, exceptKey: exceptKey),');
          sb.writeln('  ));');
        }
        if (keyField != null) {
          // A form rebuilds the model it returns from JSON; the edit inherits
          // the read of the model it edits, or it saves as unread.
          sb.writeln(
            '  registerDVModelReadCarrier<$className>(($className read, $className edited) {',
          );
          sb.writeln('    final dvRead = $className._dvRead[read];');
          sb.writeln('    if (dvRead != null) $className._dvRead[edited] = dvRead;');
          sb.writeln('  });');
        }
        sb.writeln(
          '  registerFormControlsFactory<$className>((model, {onSubmit, onReset}) {',
        );
        sb.writeln('    return ${className}FormControls(');
        sb.writeln('      ${className.toLowerCase()}: model as $className?,');
        sb.writeln('      onSubmit: onSubmit,');
        sb.writeln('      onReset: onReset,');
        sb.writeln('    );');
        sb.writeln('  });');
        sb.writeln(
          // Not const, even when the constructor is: the defaults include
          // expressions such as DateTime.fromMillisecondsSinceEpoch that no
          // const invocation can hold. A non-const call to a const
          // constructor is always legal; the reverse is not.
          '  registerDVModelFactory<$className>(() => $className(',
        );
        for (final field in fields) {
          final name = field['name']!;
          final type = field['type']!;
          final defaultValue = _factoryDefaultValue(
            type: type,
            name: name,
            className: className,
            enums: studioEnums,
            models: studioModelNames,
          );
          sb.writeln('    $name: $defaultValue,');
        }
        sb.writeln('  ));');
        sb.writeln(
          '  registerDVModelSerializer<$className>((model) => model.toJson());',
        );
        // The way back: without it a DVForm can render a model but not
        // return an edited one.
        sb.writeln(
          '  registerDVModelDeserializer<$className>(${className}Parser.fromJson);',
        );
        // The fields Model.Form() may show. The serializer above is the
        // internal one and carries every field, so without this the form
        // drew a sensitive field as an input, prefilled with its value --
        // while the builder form, through the form controls, hid it. Same
        // rule as the controls: sensitive fields stay off unless a field
        // opted back in with showInForms: true.
        final formFieldNames = fields
            .map((Map<String, String> f) => f['name']!)
            .where((String name) =>
                !sensitiveFieldNames.contains(name) ||
                sensitiveFormFields.contains(name))
            .map((String name) => "'$name'")
            .join(', ');
        sb.writeln(
          '  registerDVModelFormFields<$className>(const <String>{$formFieldNames});',
        );
        // The sensitive fields left off that list are on the form all the
        // same, as write-only inputs: obscured, never prefilled, set when
        // something is typed and kept as stored when nothing is -- a
        // password field, which is what a sensitive field is to a form.
        final writeOnlyFieldNames = fields
            .map((Map<String, String> f) => f['name']!)
            .where((String name) =>
                sensitiveFieldNames.contains(name) &&
                !sensitiveFormFields.contains(name))
            .map((String name) => "'$name'")
            .join(', ');
        if (writeOnlyFieldNames.isNotEmpty) {
          sb.writeln(
            '  registerDVModelWriteOnlyFields<$className>(const <String>{$writeOnlyFieldNames});',
          );
        }

        // GraphQL: the generated API surface for this model. Sensitive fields
        // stay out of the type and the resolvers -- GraphQL is a public API,
        // so it reads through toPublicJson -- and are write-only arguments of
        // the save mutation.
        if (keyField != null && !local) {
          String sdlType(Map<String, String> f) {
            final base = f['type']!.replaceAll('?', '');
            final nullable = f['type']!.endsWith('?');
            final scalar = switch (base) {
              'int' => 'Int',
              'double' || 'num' => 'Float',
              'bool' => 'Boolean',
              _ => 'String',
            };
            return nullable ? scalar : '$scalar!';
          }

          final publicFields = fields
              .where((Map<String, String> f) =>
                  !sensitiveFieldNames.contains(f['name']))
              .toList();
          final singular =
              className[0].toLowerCase() + className.substring(1);

          sb.writeln('  DVGraphQL.registerType(DVGraphQLObjectType(');
          sb.writeln("    '$className',");
          sb.writeln('    const <DVGraphQLField>[');
          if (fields.any((Map<String, String> f) => f['name'] == 'dvVersion')) {
            throw StateError(
              'Dartvel: $sourceClassName declares a field named dvVersion. '
              'GraphQL carries the version a record was read at under that '
              'name, so an update can be checked against it. Rename the field.',
            );
          }
          for (final f in publicFields) {
            sb.writeln(
              "      DVGraphQLField('${f['name']}', '${sdlType(f)}'),",
            );
          }
          // The version the record was read at. A client sends it back with
          // saveX, and an update without it is refused (DV-HISTORY-001).
          sb.writeln("      DVGraphQLField('dvVersion', 'Int'),");
          sb.writeln('    ],');
          sb.writeln('  ));');
          // Every resolver asks the model's policy before it reads or writes,
          // as the admin asks before it offers an action: a mutation sent past
          // the UI must meet the question the UI's button did. Asked about
          // the request's caller when a server authenticated one, and
          // DV.Auth.currentUser otherwise; a model no policy answers refuses.
          final String caller = 'user: const DVAuth().currentUser$accessArgument';
          // The list pages in the database when the caller says how big a
          // page is: perPage (with page, or after for a cursor). Without it
          // the whole list comes back, as it always did, and the cost limits
          // price it at the default page size.
          final bool paged = offlineStrategy == null;
          sb.writeln('  DVGraphQL.registerQuery(DVGraphQLField(');
          sb.writeln("    '$tableName',");
          sb.writeln("    '[$className!]!',");
          if (paged) {
            sb.writeln(
              "    args: const <String, String>{'perPage': 'Int', 'page': 'Int', 'after': 'String'},",
            );
          }
          sb.writeln('    resolve: (args, parent) async {');
          sb.writeln(
            "      await DVGraphQL.authorizeModel('$className.viewAny', $caller);",
          );
          if (paged) {
            sb.writeln("      final perPage = args['perPage'];");
            sb.writeln('      if (perPage is int) {');
            sb.writeln("        final after = args['after'];");
            sb.writeln('        final items = after is String');
            sb.writeln('            ? (await $className.query.cursorPaginate(perPage: perPage, after: after)).items');
            sb.writeln("            : (await $className.query.paginate(page: (args['page'] as int?) ?? 1, perPage: perPage)).items;");
            sb.writeln('        return items.map(_dvGraphQL$className).toList();');
            sb.writeln('      }');
          }
          sb.writeln('      return (await $className.all())');
          sb.writeln(
            '          .map(_dvGraphQL$className)',
          );
          sb.writeln('          .toList();');
          sb.writeln('    },');
          sb.writeln('  ));');
          if (paged) {
            // The same list with what a pager needs beside it.
            sb.writeln('  DVGraphQL.registerType(DVGraphQLObjectType(');
            sb.writeln("    '${className}Page',");
            sb.writeln('    const <DVGraphQLField>[');
            sb.writeln("      DVGraphQLField('items', '[$className!]!'),");
            sb.writeln("      DVGraphQLField('total', 'Int'),");
            sb.writeln("      DVGraphQLField('currentPage', 'Int'),");
            sb.writeln("      DVGraphQLField('perPage', 'Int!'),");
            sb.writeln("      DVGraphQLField('lastPage', 'Int'),");
            sb.writeln("      DVGraphQLField('hasMorePages', 'Boolean!'),");
            sb.writeln("      DVGraphQLField('next', 'String'),");
            sb.writeln('    ],');
            sb.writeln('  ));');
            sb.writeln('  DVGraphQL.registerQuery(DVGraphQLField(');
            sb.writeln("    '${tableName}Page',");
            sb.writeln("    '${className}Page!',");
            sb.writeln(
              "    args: const <String, String>{'perPage': 'Int', 'page': 'Int', 'after': 'String'},",
            );
            sb.writeln('    resolve: (args, parent) async {');
            sb.writeln(
              "      await DVGraphQL.authorizeModel('$className.viewAny', $caller);",
            );
            sb.writeln("      final perPage = (args['perPage'] as int?) ?? 15;");
            // A page number asks for numbered pages with the total; without
            // one the page is a cursor page, the first when no cursor is sent.
            sb.writeln("      if (args['page'] is! int) {");
            sb.writeln('        final page = await $className.query.cursorPaginate(perPage: perPage, after: args[\'after\'] as String?);');
            sb.writeln('        return <String, Object?>{');
            sb.writeln("          'items': page.items.map(_dvGraphQL$className).toList(),");
            sb.writeln("          'perPage': perPage,");
            sb.writeln("          'hasMorePages': page.hasMorePages,");
            sb.writeln("          'next': page.next,");
            sb.writeln('        };');
            sb.writeln('      }');
            sb.writeln("      final page = await $className.query.paginate(page: (args['page'] as int?) ?? 1, perPage: perPage);");
            sb.writeln('      return <String, Object?>{');
            sb.writeln("        'items': page.items.map(_dvGraphQL$className).toList(),");
            sb.writeln("        'total': page.total,");
            sb.writeln("        'currentPage': page.currentPage,");
            sb.writeln("        'perPage': page.perPage,");
            sb.writeln("        'lastPage': page.lastPage,");
            sb.writeln("        'hasMorePages': page.hasMorePages,");
            sb.writeln('      };');
            sb.writeln('    },');
            sb.writeln('  ));');
          }
          sb.writeln('  DVGraphQL.registerQuery(DVGraphQLField(');
          sb.writeln("    '$singular',");
          sb.writeln("    '$className',");
          sb.writeln("    args: const <String, String>{'$keyField': 'String!'},");
          sb.writeln('    resolve: (args, parent) async {');
          sb.writeln(
            "      final model = await $className.find(args['$keyField'] as String);",
          );
          sb.writeln('      if (model == null) return null;');
          sb.writeln(
            "      await DVGraphQL.authorizeModel('$className.view', resource: model, $caller);",
          );
          sb.writeln('      return _dvGraphQL$className(model);');
          sb.writeln('    },');
          sb.writeln('  ));');

          // save<Model>: public fields as arguments. A sensitive field is a
          // write-only argument, like a password field: optional, used when
          // a value was sent, and otherwise the stored record's value -- or
          // the generated default for a new one. It is never in the type, so
          // no query reads it back. It used to take the default every time,
          // which blanked it on every update.
          final constructorArgs = fields.map((Map<String, String> f) {
            final name = f['name']!;
            final type = f['type']!;
            if (sensitiveFieldNames.contains(name)) {
              final fallback = _factoryDefaultValue(
                type: type,
                name: name,
                className: className,
                enums: studioEnums,
                models: studioModelNames,
              );
              final base = type.replaceAll('?', '').trim();
              final sent = base == 'String'
                  ? "args['$name'] is String && (args['$name'] as String).isNotEmpty"
                  : "args['$name'] != null";
              final kept = fallback == 'null'
                  ? 'stored?.$name'
                  : '(stored?.$name ?? $fallback)';
              return "$name: $sent ? args['$name'] as $base : $kept";
            }
            // An enum arrives as its name, a nested data model or a list as
            // decoded JSON: a cast of either throws on every save.
            final nullable = type.endsWith('?');
            final base = nullable ? type.substring(0, type.length - 1) : type;
            final structured = _structuredRead(
                "args['$name']", base, studioModelNames, studioEnums);
            if (structured != null) {
              return nullable
                  ? "$name: args['$name'] == null ? null : ($structured)"
                  : '$name: $structured';
            }
            return "$name: args['$name'] as $type";
          }).join(', ');
          sb.writeln('  DVGraphQL.registerMutation(DVGraphQLField(');
          sb.writeln("    'save$className',");
          sb.writeln("    '$className!',");
          sb.writeln('    args: const <String, String>{');
          for (final f in publicFields) {
            sb.writeln("      '${f['name']}': '${sdlType(f)}',");
          }
          for (final f in fields) {
            if (!sensitiveFieldNames.contains(f['name'])) continue;
            final optional = sdlType(f).replaceAll('!', '');
            sb.writeln("      '${f['name']}': '$optional',");
          }
          sb.writeln("      'dvVersion': 'Int',");
          sb.writeln('    },');
          sb.writeln('    resolve: (args, parent) async {');
          // Runtime argument values: never const, whatever the source
          // class's constructor is.
          // An update is asked about the stored record, not the arguments:
          // ownership is judged on what exists, so sending somebody else's
          // value must not make their record editable. Found first, because
          // a write-only field nobody sent keeps its stored value.
          sb.writeln(
            "      final stored = await $className.find('\${args['$keyField']}');",
          );
          sb.writeln('      final candidate = $className($constructorArgs);');
          sb.writeln('      if (stored != null) {');
          sb.writeln(
            "        await DVGraphQL.authorizeModel('$className.update', resource: stored, $caller);",
          );
          // The update is checked against the version the client says it
          // read. Without one it read nothing, and save refuses it rather
          // than replacing the row at whatever version it holds now.
          sb.writeln("        final dvClaimed = args['dvVersion'];");
          sb.writeln('        final dvStored = $className._dvRead[stored];');
          sb.writeln('        if (dvClaimed is int && dvStored != null) {');
          sb.writeln('          $className._dvRead[candidate] = DVRecord(');
          sb.writeln('            key: dvStored.key,');
          sb.writeln('            version: dvClaimed,');
          sb.writeln('            values: dvStored.values,');
          sb.writeln('          );');
          sb.writeln('        }');
          sb.writeln('      } else {');
          sb.writeln(
            "        await DVGraphQL.authorizeModel('$className.create', resource: candidate, $caller);",
          );
          sb.writeln('      }');
          sb.writeln(
            '      return _dvGraphQL$className(await $className.save(candidate));',
          );
          sb.writeln('    },');
          sb.writeln('  ));');
          sb.writeln('  DVGraphQL.registerMutation(DVGraphQLField(');
          sb.writeln("    'delete$className',");
          sb.writeln("    'Boolean!',");
          sb.writeln("    args: const <String, String>{'$keyField': 'String!'},");
          sb.writeln('    resolve: (args, parent) async {');
          sb.writeln(
            "      final model = await $className.find(args['$keyField'] as String);",
          );
          sb.writeln('      if (model == null) return false;');
          sb.writeln(
            "      await DVGraphQL.authorizeModel('$className.delete', resource: model, $caller);",
          );
          sb.writeln('      await $className.destroy(model);');
          sb.writeln('      return true;');
          sb.writeln('    },');
          sb.writeln('  ));');
        }
        sb.writeln('}');

        if (keyField != null && offlineStrategy == null) {
          _writeQueryFields(sb, className, fields, studioEnums, encryptedFieldNames, relations);
        }
        sb.writeln();
        sb.writeln('/// How [$className] reads a file. Reached through the model.');
        sb.writeln('class _${className}Import {');
        sb.writeln('  static DVImportResult<$className> csv(String content) {');
        // Records, not lines: a quoted value can hold a comma or a line
        // break, and the exporter writes exactly those (dvParseCsv).
        sb.writeln('    final lines = dvParseCsv(content);');
        sb.writeln('    if (lines.isEmpty) {');
        sb.writeln(
          '      return const DVImportResult<$className>(items: <$className>[]);',
        );
        sb.writeln('    }');
        sb.writeln('    final headers = lines.first;');
        sb.writeln('    final items = <$className>[];');
        sb.writeln('    final errors = <DVImportRowError>[];');
        sb.writeln(
          '    for (int index = 1; index < lines.length; index += 1) {',
        );
        sb.writeln('      final values = lines[index];');
        sb.writeln('      final row = <String, Object?>{};');
        sb.writeln('      for (int i = 0; i < headers.length; i += 1) {');
        sb.writeln(
          "        row[headers[i]] = i < values.length ? values[i] : '';",
        );
        sb.writeln('      }');
        sb.writeln('      try {');
        sb.writeln('        items.add(${className}Parser.fromJson(row));');
        sb.writeln('      } on Object catch (error) {');
        sb.writeln('        errors.add(DVImportRowError(');
        sb.writeln('          row: index + 1,');
        sb.writeln('          message: error.toString(),');
        sb.writeln('        ));');
        sb.writeln('      }');
        sb.writeln('    }');
        sb.writeln(
          '    return DVImportResult<$className>(items: items, errors: errors);',
        );
        sb.writeln('  }');
        sb.writeln();
        sb.writeln(
          '  static Future<List<DVJobEnvelope<DVImportChunk>>> resumableCsv(',
        );
        sb.writeln('    String content, {');
        sb.writeln("    String queue = 'imports',");
        sb.writeln('    int chunkSize = 500,');
        sb.writeln('  }) async {');
        sb.writeln(
          '    final chunks = dvChunkImportRows(content, chunkSize: chunkSize, hasHeader: true);',
        );
        sb.writeln('    final jobs = <DVJobEnvelope<DVImportChunk>>[];');
        sb.writeln('    for (final chunk in chunks) {');
        sb.writeln(
          '      jobs.add(await const DVQueues().dispatch<DVImportChunk>(',
        );
        sb.writeln('        DVImportChunk(');
        sb.writeln("          model: '$className',");
        sb.writeln("          format: 'csv',");
        sb.writeln('          startRow: chunk.startRow,');
        sb.writeln('          rows: chunk.rows,');
        sb.writeln('          header: chunk.header,');
        sb.writeln('        ),');
        sb.writeln('        queue: queue,');
        sb.writeln('      ));');
        sb.writeln('    }');
        sb.writeln('    return jobs;');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln(
          '  static DVImportResult<$className> ndjson(String content) {',
        );
        sb.writeln('    final lines = const convert.LineSplitter()');
        sb.writeln('        .convert(content)');
        sb.writeln('        .where((line) => line.trim().isNotEmpty)');
        sb.writeln('        .toList(growable: false);');
        sb.writeln('    final items = <$className>[];');
        sb.writeln('    final errors = <DVImportRowError>[];');
        sb.writeln(
          '    for (int index = 0; index < lines.length; index += 1) {',
        );
        sb.writeln('      try {');
        sb.writeln('        final decoded = convert.jsonDecode(lines[index]);');
        sb.writeln('        if (decoded is! Map<Object?, Object?>) {');
        sb.writeln(
          "          throw const FormatException('NDJSON row must be a JSON object.');",
        );
        sb.writeln('        }');
        sb.writeln(
          '        items.add(${className}Parser.fromJson(Map<String, Object?>.from(decoded)));',
        );
        sb.writeln('      } on Object catch (error) {');
        sb.writeln('        errors.add(DVImportRowError(');
        sb.writeln('          row: index + 1,');
        sb.writeln('          message: error.toString(),');
        sb.writeln('        ));');
        sb.writeln('      }');
        sb.writeln('    }');
        sb.writeln(
          '    return DVImportResult<$className>(items: items, errors: errors);',
        );
        sb.writeln('  }');
        sb.writeln();
        sb.writeln(
          '  static Future<List<DVJobEnvelope<DVImportChunk>>> resumableNdjson(',
        );
        sb.writeln('    String content, {');
        sb.writeln("    String queue = 'imports',");
        sb.writeln('    int chunkSize = 500,');
        sb.writeln('  }) async {');
        sb.writeln(
          '    final chunks = dvChunkImportRows(content, chunkSize: chunkSize, hasHeader: false);',
        );
        sb.writeln('    final jobs = <DVJobEnvelope<DVImportChunk>>[];');
        sb.writeln('    for (final chunk in chunks) {');
        sb.writeln(
          '      jobs.add(await const DVQueues().dispatch<DVImportChunk>(',
        );
        sb.writeln('        DVImportChunk(');
        sb.writeln("          model: '$className',");
        sb.writeln("          format: 'ndjson',");
        sb.writeln('          startRow: chunk.startRow,');
        sb.writeln('          rows: chunk.rows,');
        sb.writeln('          header: chunk.header,');
        sb.writeln('        ),');
        sb.writeln('        queue: queue,');
        sb.writeln('      ));');
        sb.writeln('    }');
        sb.writeln('    return jobs;');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln(
          '  static DVImportResult<$className> excel(String content) {',
        );
        sb.writeln('    final lines = const convert.LineSplitter()');
        sb.writeln('        .convert(content)');
        sb.writeln('        .where((line) => line.trim().isNotEmpty)');
        sb.writeln('        .toList(growable: false);');
        sb.writeln('    if (lines.isEmpty) {');
        sb.writeln(
          '      return const DVImportResult<$className>(items: <$className>[]);',
        );
        sb.writeln('    }');
        sb.writeln("    final headers = lines.first.split('\\t');");
        sb.writeln('    final items = <$className>[];');
        sb.writeln('    final errors = <DVImportRowError>[];');
        sb.writeln(
          '    for (int index = 1; index < lines.length; index += 1) {',
        );
        sb.writeln("      final values = lines[index].split('\\t');");
        sb.writeln('      final row = <String, Object?>{};');
        sb.writeln('      for (int i = 0; i < headers.length; i += 1) {');
        sb.writeln(
          "        row[headers[i]] = i < values.length ? values[i] : '';",
        );
        sb.writeln('      }');
        sb.writeln('      try {');
        sb.writeln('        items.add(${className}Parser.fromJson(row));');
        sb.writeln('      } on Object catch (error) {');
        sb.writeln('        errors.add(DVImportRowError(');
        sb.writeln('          row: index + 1,');
        sb.writeln('          message: error.toString(),');
        sb.writeln('        ));');
        sb.writeln('      }');
        sb.writeln('    }');
        sb.writeln(
          '    return DVImportResult<$className>(items: items, errors: errors);',
        );
        sb.writeln('  }');
        sb.writeln('}');
        sb.writeln();
        sb.writeln('/// Generated export helpers for [$className].');
        sb.writeln('class _${className}Export {');
        sb.writeln(
          '  static DVExportResult csv(Iterable<$className> items, {String fileName = \'${className.toLowerCase()}s.csv\', DVExportOptions<$className> options = const DVExportOptions<$className>()}) {',
        );
        sb.writeln('    final exportItems = options.apply(items);');
        sb.writeln('    final buffer = StringBuffer();');
        // An export is a file that leaves the system, so sensitive columns are
        // written only when the caller asks for them.
        final publicFieldNames = fields
            .map((Map<String, String> f) => f['name']!)
            .where((String name) => !sensitiveFieldNames.contains(name))
            .toList();
        final allFieldNames =
            fields.map((Map<String, String> f) => f['name']!).toList();
        if (sensitiveFieldNames.isEmpty) {
          sb.writeln("    buffer.writeln('${allFieldNames.join(',')}');");
        } else {
          sb.writeln(
            '    final includeSensitive = options.includeSensitiveFields;',
          );
          sb.writeln(
            "    buffer.writeln(includeSensitive ? '${allFieldNames.join(',')}'"
            " : '${publicFieldNames.join(',')}');",
          );
        }
        sb.writeln('    for (final item in exportItems) {');
        sb.writeln('      buffer.writeln([');
        for (final field in fields) {
          final name = field['name']!;
          final guard =
              sensitiveFieldNames.contains(name) ? 'if (includeSensitive) ' : '';
          sb.writeln('        ${guard}_escapeCsvValue(item.$name),');
        }
        sb.writeln("      ].join(','));");
        sb.writeln('    }');
        sb.writeln('    return DVExportResult(');
        sb.writeln('      fileName: fileName,');
        sb.writeln("      contentType: 'text/csv; charset=utf-8',");
        sb.writeln('      bytes: convert.utf8.encode(buffer.toString()),');
        sb.writeln('      metadata: options.exportMetadata(),');
        sb.writeln('    );');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln(
          '  static DVExportResult json(Iterable<$className> items, {String fileName = \'${className.toLowerCase()}s.json\', DVExportOptions<$className> options = const DVExportOptions<$className>()}) {',
        );
        sb.writeln('    return DVExportResult(');
        sb.writeln('      fileName: fileName,');
        sb.writeln("      contentType: 'application/json; charset=utf-8',");
        // toPublicJson drops sensitive fields; toJson is the internal form and
        // is reached only when the caller explicitly asks for it.
        final exportJsonCall = sensitiveFieldNames.isEmpty
            ? 'item.toJson()'
            : '(options.includeSensitiveFields ? item.toJson() '
                ': item.toPublicJson())';
        sb.writeln(
          '      bytes: convert.utf8.encode(convert.jsonEncode(options.apply(items).map((item) => $exportJsonCall).toList(growable: false))),',
        );
        sb.writeln('      metadata: options.exportMetadata(),');
        sb.writeln('    );');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln(
          '  static DVExportResult ndjson(Iterable<$className> items, {String fileName = \'${className.toLowerCase()}s.ndjson\', DVExportOptions<$className> options = const DVExportOptions<$className>()}) {',
        );
        sb.writeln('    final exportItems = options.apply(items);');
        sb.writeln('    final buffer = StringBuffer();');
        sb.writeln('    for (final item in exportItems) {');
        sb.writeln(
          '      buffer.writeln(convert.jsonEncode($exportJsonCall));',
        );
        sb.writeln('    }');
        sb.writeln('    return DVExportResult(');
        sb.writeln('      fileName: fileName,');
        sb.writeln("      contentType: 'application/x-ndjson; charset=utf-8',");
        sb.writeln('      bytes: convert.utf8.encode(buffer.toString()),');
        sb.writeln('      metadata: options.exportMetadata(),');
        sb.writeln('    );');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln(
          '  static Stream<DVExportResult> streamCsv(Iterable<$className> items, {String fileName = \'${className.toLowerCase()}s.csv\', DVExportOptions<$className> options = const DVExportOptions<$className>()}) async* {',
        );
        sb.writeln(
          '    final exportItems = options.apply(items).toList(growable: false);',
        );
        sb.writeln('    if (options.chunkSize < 1) {');
        sb.writeln(
          "      throw ArgumentError.value(options.chunkSize, 'chunkSize', 'chunkSize must be positive.');",
        );
        sb.writeln('    }');
        sb.writeln(
          '    for (int index = 0; index < exportItems.length; index += options.chunkSize) {',
        );
        sb.writeln(
          '      final end = math.min(index + options.chunkSize, exportItems.length);',
        );
        sb.writeln('      yield csv(');
        sb.writeln('        exportItems.sublist(index, end),');
        sb.writeln(
          "        fileName: fileName.replaceFirst('.csv', '.part\${(index ~/ options.chunkSize) + 1}.csv'),",
        );
        sb.writeln('        options: options,');
        sb.writeln('      );');
        sb.writeln('    }');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln(
          '  static Stream<DVExportResult> streamNdjson(Iterable<$className> items, {String fileName = \'${className.toLowerCase()}s.ndjson\', DVExportOptions<$className> options = const DVExportOptions<$className>()}) async* {',
        );
        sb.writeln(
          '    final exportItems = options.apply(items).toList(growable: false);',
        );
        sb.writeln('    if (options.chunkSize < 1) {');
        sb.writeln(
          "      throw ArgumentError.value(options.chunkSize, 'chunkSize', 'chunkSize must be positive.');",
        );
        sb.writeln('    }');
        sb.writeln(
          '    for (int index = 0; index < exportItems.length; index += options.chunkSize) {',
        );
        sb.writeln(
          '      final end = math.min(index + options.chunkSize, exportItems.length);',
        );
        sb.writeln('      yield ndjson(');
        sb.writeln('        exportItems.sublist(index, end),');
        sb.writeln(
          "        fileName: fileName.replaceFirst('.ndjson', '.part\${(index ~/ options.chunkSize) + 1}.ndjson'),",
        );
        sb.writeln('        options: options,');
        sb.writeln('      );');
        sb.writeln('    }');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln(
          '  static DVExportResult excel(Iterable<$className> items, {String fileName = \'${className.toLowerCase()}s.xls\', DVExportOptions<$className> options = const DVExportOptions<$className>()}) {',
        );
        sb.writeln('    final exportItems = options.apply(items);');
        sb.writeln('    final buffer = StringBuffer();');
        sb.writeln("    buffer.writeln('<?xml version=\"1.0\"?>');");
        sb.writeln(
          "    buffer.writeln('<?mso-application progid=\"Excel.Sheet\"?>');",
        );
        sb.writeln(
          "    buffer.writeln('<Workbook xmlns=\"urn:schemas-microsoft-com:office:spreadsheet\" xmlns:ss=\"urn:schemas-microsoft-com:office:spreadsheet\">');",
        );
        sb.writeln("    buffer.writeln('<Worksheet ss:Name=\"$className\">');");
        sb.writeln("    buffer.writeln('<Table>');");
        if (sensitiveFieldNames.isNotEmpty) {
          sb.writeln(
            '    final includeSensitive = options.includeSensitiveFields;',
          );
        }
        sb.writeln("    buffer.writeln('<Row>');");
        for (final field in fields) {
          final name = field['name']!;
          final sensitive = sensitiveFieldNames.contains(name);
          if (sensitive) sb.writeln('    if (includeSensitive) {');
          sb.writeln(
            "    ${sensitive ? '  ' : ''}buffer.writeln('<Cell><Data ss:Type=\"String\">$name</Data></Cell>');",
          );
          if (sensitive) sb.writeln('    }');
        }
        sb.writeln("    buffer.writeln('</Row>');");
        sb.writeln('    for (final item in exportItems) {');
        sb.writeln("      buffer.writeln('<Row>');");
        for (final field in fields) {
          final name = field['name']!;
          final sensitive = sensitiveFieldNames.contains(name);
          if (sensitive) sb.writeln('      if (includeSensitive) {');
          sb.writeln(
            "      ${sensitive ? '  ' : ''}buffer.writeln('<Cell><Data ss:Type=\"String\">\${_escapeExcelCell(item.$name)}</Data></Cell>');",
          );
          if (sensitive) sb.writeln('      }');
        }
        sb.writeln("      buffer.writeln('</Row>');");
        sb.writeln('    }');
        sb.writeln("    buffer.writeln('</Table>');");
        sb.writeln("    buffer.writeln('</Worksheet>');");
        sb.writeln("    buffer.writeln('</Workbook>');");
        sb.writeln('    return DVExportResult(');
        sb.writeln('      fileName: fileName,');
        sb.writeln(
          "      contentType: 'application/vnd.ms-excel; charset=utf-8',",
        );
        sb.writeln('      bytes: convert.utf8.encode(buffer.toString()),');
        sb.writeln('      metadata: options.exportMetadata(),');
        sb.writeln('    );');
        sb.writeln('  }');
        sb.writeln('}');
        sb.writeln();
        sb.writeln('/// Generated reporting helpers for [$className].');
        sb.writeln('class ${className}Report {');
        sb.writeln(
          '  static DVReportResult monthly(Iterable<$className> items, {DateTime? month}) {',
        );
        sb.writeln('    final selectedMonth = month ?? DateTime.now();');
        sb.writeln('    return DVReportResult(');
        sb.writeln("      name: '${className.toLowerCase()}.monthly',");
        sb.writeln('      generatedAt: DateTime.now().toUtc(),');
        sb.writeln('      metrics: <String, Object?>{');
        sb.writeln("        'month': selectedMonth.month,");
        sb.writeln("        'year': selectedMonth.year,");
        sb.writeln("        'count': items.length,");
        sb.writeln('      },');
        sb.writeln('    );');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln(
          "  static DVScheduledReport scheduleMonthly({String cron = '0 0 1 * *', String queue = 'reports', DateTime? scheduledAt, DateTime? periodStart, DateTime? periodEnd, Map<String, String> metadata = const <String, String>{}}) {",
        );
        sb.writeln('    final report = DVScheduledReport(');
        sb.writeln("      name: '${className.toLowerCase()}.monthly',");
        sb.writeln("      model: '$className',");
        sb.writeln("      report: 'monthly',");
        sb.writeln('      cron: cron,');
        sb.writeln('      queue: queue,');
        sb.writeln('      scheduledAt: scheduledAt ?? DateTime.now().toUtc(),');
        sb.writeln('      periodStart: periodStart,');
        sb.writeln('      periodEnd: periodEnd,');
        sb.writeln('      metadata: metadata,');
        sb.writeln('    );');
        sb.writeln('    // Parsed here, so an unusable cron fails where the');
        sb.writeln('    // schedule is declared rather than silently never');
        sb.writeln('    // running in a worker nobody is watching.');
        sb.writeln('    report.schedule;');
        sb.writeln('    return report;');
        sb.writeln('  }');
        sb.writeln();
        sb.writeln(
          "  static Future<DVJobEnvelope<DVScheduledReport>> dispatchMonthly({String cron = '0 0 1 * *', String queue = 'reports', int priority = 0, int maxAttempts = 3, Duration backoff = const Duration(seconds: 30), DateTime? scheduledAt, DateTime? periodStart, DateTime? periodEnd, Map<String, String> metadata = const <String, String>{}}) {",
        );
        sb.writeln('    return const DVQueues().dispatch<DVScheduledReport>(');
        sb.writeln('      scheduleMonthly(');
        sb.writeln('        cron: cron,');
        sb.writeln('        queue: queue,');
        sb.writeln('        scheduledAt: scheduledAt,');
        sb.writeln('        periodStart: periodStart,');
        sb.writeln('        periodEnd: periodEnd,');
        sb.writeln('        metadata: metadata,');
        sb.writeln('      ),');
        sb.writeln('      queue: queue,');
        sb.writeln('      priority: priority,');
        sb.writeln('      maxAttempts: maxAttempts,');
        sb.writeln('      backoff: backoff,');
        sb.writeln('    );');
        sb.writeln('  }');
        sb.writeln('}');

        if (isSearchableModel || searchableFields.isNotEmpty) {
          // A sensitive field is excluded from search indexing by the same
          // rule that keeps it out of tables, forms and toPublicJson. There
          // is no showInSearch opt-in the way showInForms exists, so the
          // filter applies to the explicit list too: a field carrying both
          // annotations is a contradiction, and a facet is a client-facing
          // surface.
          final effectiveSearchableFields =
              (searchableFields.isEmpty ? fields : searchableFields)
                  .where(
                    (Map<String, String> f) =>
                        !sensitiveFieldNames.contains(f['name']),
                  )
                  .toList(growable: false);
          sb.writeln();
          sb.writeln(
            '/// The facets [$className] can be filtered by when searched.',
          );
          final List<String> facets = <String>[
            for (final field in effectiveSearchableFields)
              'final List<${field['type']!}>? ${field['name']!}',
          ];
          if (facets.length < 2) {
            sb.writeln(
              'class const ${className}Facets'
              '(${facets.isEmpty ? '' : '{${facets.single}}'});',
            );
          } else {
            sb.writeln('class const ${className}Facets({');
            for (final String facet in facets) {
              sb.writeln('  $facet,');
            }
            sb.writeln('});');
          }
          sb.writeln();
        }
      }
    }

    // The per-model registration blocks are lazy top-level finals, which
    // nothing evaluates on its own — form factories, codecs and GraphQL
    // resolvers would silently never register. This function forces them and
    // is called from the generated configureDartvelRuntime().
    sb.writeln();
    sb.writeln('/// Runs every generated model registration: form');
    sb.writeln('/// factories, codecs, sync codecs and GraphQL resolvers.');
    sb.writeln('/// Idempotent — registries overwrite by key — and');
    sb.writeln('/// repeatable after a test reset.');
    sb.writeln('void registerDartvelModels() {');
    // Before the per-model registrations, and emitted even when the set is
    // empty, so a generated client always says what it scopes rather than
    // leaving the answer to whatever ran before it. The runtime adds rather
    // than replaces, because a module's client registers its own tables in
    // the same process.
    // A module's names are its own; its mount decides what they are in the
    // application, and the runtime resolves them when it reads them.
    final String scopedSet =
        '<String>{${scopedTables.map((String t) => "'$t'").join(', ')}}';
    sb.writeln(ownModuleId == null
        ? '  dvRegisterTenantScopedTables($scopedSet);'
        : "  dvRegisterModuleTenantScopedTables('$ownModuleId', $scopedSet);");
    // Sensitive fields are redacted from every log record by name, on the
    // client and the server alike.
    sb.writeln(
      '  dvRegisterSensitiveLogFields(<String>{'
      '${(sensitiveLogFields.toList()..sort()).map((String name) => "'$name'").join(', ')}});',
    );
    for (final className in classesGenerated) {
      sb.writeln('  _register$className();');
    }
    sb.writeln('}');

    if (classesGenerated.isNotEmpty) {
      sb.writeln();
      sb.writeln('String _escapeCsvValue(Object? value) {');
      sb.writeln("  final text = value?.toString() ?? '';");
      sb.writeln(
        "  if (text.contains(',') || text.contains('\"') || text.contains('\\n')) {",
      );
      sb.writeln(r'''    return '"${text.replaceAll('"', '""')}"';''');
      sb.writeln('  }');
      sb.writeln('  return text;');
      sb.writeln('}');
      sb.writeln();
      sb.writeln('String _escapeExcelCell(Object? value) {');
      sb.writeln("  final text = value?.toString() ?? '';");
      sb.writeln('  return text');
      sb.writeln("      .replaceAll('&', '&amp;')");
      sb.writeln("      .replaceAll('<', '&lt;')");
      sb.writeln("      .replaceAll('>', '&gt;')");
      sb.writeln("      .replaceAll('\"', '&quot;')");
      sb.writeln("      .replaceAll(\"'\", '&apos;');");
      sb.writeln('}');
      sb.writeln();
    }

    final clientDir = Directory(p.join(root, 'lib', 'dartvel_client'));
    if (!clientDir.existsSync()) {
      clientDir.createSync(recursive: true);
    }
    final generatedHeader =
        // unnecessary_nullable_for_final_variable_declarations: page metadata
        // is declared `String?` for every model, so it reads as unnecessary on
        // the models that happen to resolve a value.
        // prefer_const_constructors: the registered factory is deliberately
        // not const -- a model with a DateTime default cannot be, and the
        // rule is one rule for every model. It only reads as unnecessary on
        // the models whose defaults happen to all be literals.
        '// GENERATED CODE - DO NOT MODIFY BY HAND\n// ignore_for_file: directives_ordering, non_constant_identifier_names, unused_element, use_super_parameters, unnecessary_nullable_for_final_variable_declarations, unnecessary_import, prefer_const_constructors, unnecessary_string_interpolations\n';
    // The no-models stub must still define registerDartvelModels(): the
    // generated dartvel_runtime.dart imports and calls it unconditionally,
    // so an app with no @DVModel inputs otherwise generates a client that
    // does not compile.
    final content = classesGenerated.isEmpty
        ? '${generatedHeader}library dartvel_client_models;\n\n'
            '/// This application declares no @DVModel inputs; the generated\n'
            '/// runtime calls this unconditionally.\n'
            'void registerDartvelModels() {}\n'
        : '$generatedHeader\n${_withRuleImports(sb.toString(), ruleConstants)}';
    File(p.join(clientDir.path, 'models.g.dart')).writeAsStringSync(content);
    // The same library without the widgets, for a backend: it is compiled
    // without Flutter and could not import the one above.
    File(p.join(clientDir.path, 'models_server.g.dart'))
        .writeAsStringSync(dvServerModelsSource(content));
    // What backend code imports, as pages import dartvel_client.dart.
    File(p.join(clientDir.path, 'dartvel_server.dart')).writeAsStringSync(
      '${generatedHeader}/// The generated surface a backend function imports: the data\n'
      '/// models, without the widgets a server has no Flutter to build.\n'
      'library dartvel_client_server;\n\n'
      "export 'models_server.g.dart';\n"
      // The typed routes, for a page's data function that redirects.
      '${File(p.join(clientDir.path, 'routes.g.dart')).existsSync() ? "export 'routes.g.dart';\n" : ''}',
    );

    // The schema, where something other than Dart can read it.
    //
    // `dartvel db migrate` said it had migrated and touched no database: it
    // discovered a list of table names, printed a line for each, and wrote a
    // snapshot. The statements existed -- one per model, correct, carrying
    // the tenant column -- and createTableSql was called by nothing anywhere.
    // The command needs the statements, and it cannot import generated Dart,
    // so they are written here beside the generated client rather than
    // reconstructed there from a second parse of the models.
    final File schemaFile = File(
      p.join(root, '.dart_tool', 'dartvel_schema.g.json'),
    );
    schemaFile.parent.createSync(recursive: true);
    File(p.join(root, '.dart_tool', 'dartvel_studio_models.json'))
        .writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(<String, Object?>{
        'models': studioManifest,
      })}\n',
    );
    schemaFile.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(<String, Object?>{
        'tables': schemaTables,
        if (moduleTables.isNotEmpty) 'moduleTables': moduleTables,
      })}\n',
    );

    // Pure Dart, no Flutter: what the backend renders a public page from.
    //
    // `final` rather than `const` in a module, because a module's table name
    // is the answer to how it was mounted and that is not known until it is.
    File(p.join(clientDir.path, 'model_pages.g.dart')).writeAsStringSync(
      '${generatedHeader}library dartvel_client_model_pages;\n\n'
      "import 'package:dartvel_core/dartvel.dart' show DVModelPageSpec"
      // A field spec is only named inside a model's spec, and a shown name
      // nothing uses is an analyzer warning in the application.
      "${studioSpecs.isEmpty ? '' : ', DVStudioFieldSpec'}, DVStudioModelSpec"
      // The rules a model declares, named only where one declares them.
      "${studioSpecs.any((String spec) => spec.contains('DVStudioIndexSpec(')) ? ', DVStudioIndexSpec' : ''}"
      "${studioSpecs.any((String spec) => spec.contains('DVStudioStatusSpec(')) ? ', DVStudioStatusSpec' : ''}"
      "${<String>[...studioSpecs, ...pageSpecs].any((String spec) => spec.contains('DVModelAccess(')) ? ', DVAccess, DVModelAccess' : ''}"
      // Named only by a model that declared offline:, and this file is
      // excluded from an application's own analyze, so a missing name here
      // surfaces as a failure to compile the suite rather than as an error
      // anybody reads.
      "${studioSpecs.any((String spec) => spec.contains('offline: DVConflict.')) ? ', DVConflict' : ''}"
      '${ownModuleId == null ? '' : ', DVModuleData'};\n\n'
      '${ownModuleId == null ? '' : "const DVModuleData _dvModule = DVModuleData('$ownModuleId');\n\n"}'
      '/// Where each public model page\'s rows are and which fields carry its\n'
      '/// title, content, image and published flag. The backend resolves a\n'
      '/// page\'s data from these on request.\n'
      '${ownModuleId == null ? 'const' : 'final'} List<DVModelPageSpec> dartvelModelPages = <DVModelPageSpec>[\n'
      '${pageSpecs.join('\n')}${pageSpecs.isEmpty ? '' : '\n'}'
      '];\n\n'
      '/// Where each model\'s records are, for Studio on the backend: the\n'
      '/// table, the key its find() uses, and which fields are sensitive.\n'
      'const List<DVStudioModelSpec> dartvelStudioModels = <DVStudioModelSpec>[\n'
      '${studioSpecs.join('\n')}${studioSpecs.isEmpty ? '' : '\n'}'
      '];\n',
    );
    return captured;
  }

  /// Whether [field] is not nullable and declares a default, which a record
  /// without it reads back as. Every other non-nullable field is one the
  /// model cannot do without, and Studio refuses a write that leaves it out.
  static bool _hasDefault(Map<String, String> field) =>
      !field['type']!.trim().endsWith('?') &&
      (field['default']?.trim() ?? '').isNotEmpty;

  /// The options or relation a field's Studio spec carries, as source.
  static String _studioFieldExtras(
    Map<String, String> field,
    Map<String, List<String>> enums,
    Set<String> models,
    String own,
  ) {
    final String base = field['type']!.replaceAll('?', '').trim();
    final List<String>? values = enums[base];
    if (values != null && values.isNotEmpty) {
      return ", options: <String>[${values.map((String v) => "'$v'").join(', ')}]";
    }
    final String? related = dvStudioRelationOf(field['name']!, base, models, own);
    return related == null ? '' : ", relation: '$related'";
  }

  /// A default value for [name].
  ///
  /// [sequenced] is only true inside a factory's create(), which declares an
  /// `n`. The registry and fallback callers build a single instance with no
  /// sequence in scope, and emitting `$n` there produced generated code that
  /// did not compile: "Undefined name 'n'".
  static String _factoryDefaultValue({
    required String type,
    required String name,
    required String className,
    bool sequenced = false,
    Map<String, List<String>> enums = const <String, List<String>>{},
    Set<String> models = const <String>{},
  }) {
    final String seq = sequenced ? r'$n' : '1';
    final baseType = type.replaceAll('?', '');
    final lowerName = name.toLowerCase();
    if (type.endsWith('?')) return 'null';
    // A choice the project declares as an enum: its first value, which every
    // enum has. A model with a required choice -- the shape Studio writes a
    // designed model's choices in -- otherwise stopped the build here.
    final List<String>? values = enums[baseType.trim()];
    if (values != null && values.isNotEmpty) {
      return '${baseType.trim()}.${values.first}';
    }
    if (baseType == 'String') {
      // Identifying and unique fields carry the sequence; descriptive ones do
      // not. An email has a unique constraint in most schemas, so two records
      // sharing one fail to insert -- while varying a display name only makes
      // test expectations read strangely.
      if (lowerName == 'id' || lowerName.endsWith('id')) {
        // The field name is baked in here; only the sequence is interpolated
        // in the generated code. Escaping both put a literal ${name} into the
        // output, where it resolved to the factory's own nullable `name`
        // field and every id came out as "null_1".
        return "'${name}_$seq'";
      }
      if (lowerName.contains('email')) return "'user$seq@example.com'";
      if (lowerName.contains('slug') || lowerName.contains('username')) {
        return "'$name-$seq'";
      }
      if (lowerName.contains('name')) return "'Test User'";
      if (lowerName.contains('status')) return "'active'";
      if (lowerName.contains('role')) return "'user'";
      return "'test_$name'";
    }
    if (baseType == 'int') return '1';
    if (baseType == 'double') return '1.0';
    if (baseType == 'num') return '1';
    if (baseType == 'bool') return 'true';
    if (baseType == 'DateTime') {
      return 'DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)';
    }
    if (baseType == 'DVImage') {
      // An asset rather than a URL: a test factory should not have a default
      // that makes a network request when something renders it.
      return "const DVImage.asset('assets/test_$name.png')";
    }
    if (baseType == 'DVSceneAsset') {
      // Bundled, for the same reason: rendering a test model makes no
      // request and needs no storage.
      return 'const DVSceneAsset(kind: DVSceneAssetKind.model, '
          "source: DVSceneAssetSource.bundled, reference: 'assets/models/test_$name.glb')";
    }
    if (baseType == 'List<String>') return "const <String>['test']";
    if (baseType == 'List<int>') return 'const <int>[1]';
    if (baseType == 'List<double>') return 'const <double>[1.0]';
    if (baseType == 'List<num>') return 'const <num>[1]';
    if (baseType == 'List<bool>') return 'const <bool>[true]';
    if (baseType == 'Map<String,String>' || baseType == 'Map<String, String>') {
      return "const <String, String>{'test': 'value'}";
    }
    if (baseType == 'Map<String,int>' || baseType == 'Map<String, int>') {
      return "const <String, int>{'test': 1}";
    }
    if (baseType == 'Map<String,double>' || baseType == 'Map<String, double>') {
      return "const <String, double>{'test': 1.0}";
    }
    if (baseType == 'Map<String,bool>' || baseType == 'Map<String, bool>') {
      return "const <String, bool>{'test': true}";
    }
    // Another data model: its own factory makes one.
    if (models.contains(baseType.trim())) return '${baseType.trim()}Factory().create()';
    // A list or map of anything else -- an enum, a model -- starts empty:
    // an empty collection is a valid value of every element type.
    final listOf = RegExp(r'^List<(.+)>$').firstMatch(baseType.trim());
    if (listOf != null) return 'const <${listOf.group(1)!.trim()}>[]';
    final mapOf = RegExp(r'^Map<String,\s*(.+)>$').firstMatch(baseType.trim());
    if (mapOf != null) return 'const <String, ${mapOf.group(1)!.trim()}>{}';
    throw StateError(
      'Cannot generate ${className}Factory default for required field '
      '$className.$name of type $type. Make the field nullable or add an '
      'explicit value with ${className}Factory($name: ...).',
    );
  }

  /// How a field is written into a JSON map.
  ///
  /// A `DateTime` is not JSON: leaving one in the map makes `jsonEncode` throw
  /// on the whole model, so it goes out as the ISO string [_fromJsonValue]
  /// reads back.
  static String _jsonValue(
    Map<String, String> field, [
    Map<String, List<String>> enums = const <String, List<String>>{},
    Set<String> models = const <String>{},
  ]) {
    final name = field['name']!;
    final type = field['type']!;
    final nullable = type.endsWith('?');
    final base = nullable ? type.substring(0, type.length - 1) : type;
    // An enum, a model, or a list or map holding either, is not JSON as it
    // stands: jsonEncode throws on the whole model (an enum object, or a
    // model whose toJson is an extension it cannot see).
    final structured = _structuredWrite(name, base, enums, models);
    if (structured != null) {
      // Every write starts `name.`; `?.` short-circuits the rest of the chain.
      return nullable ? structured.replaceFirst('$name.', '$name?.') : structured;
    }
    if (type.replaceAll('?', '') == 'DVSceneAsset') {
      // A value, not JSON: left in the map, jsonEncode throws on the model.
      return nullable ? '$name?.toJson()' : '$name.toJson()';
    }
    if (type.replaceAll('?', '') != 'DateTime') return name;
    return nullable ? '$name?.toIso8601String()' : '$name.toIso8601String()';
  }

  /// [source] written as JSON when [type] is an enum, a model, or a list or
  /// map holding one; null for any other type, which goes out as it is.
  /// The SQL type a field's column is declared with. Numbers and booleans are
  /// numbers; a `DateTime` is its ISO 8601 text, which orders as time does;
  /// everything else (text, an enum's name, a list, a map, a nested model) is
  /// text, bounded when [indexed] because MySQL cannot index an unbounded one.
  static String _columnSqlType(
    String dartType,
    Map<String, List<String>> enums, {
    required bool indexed,
    bool reference = false,
  }) {
    final String base = dartType.trim().replaceAll('?', '');
    switch (base) {
      case 'int' || 'bool':
        return 'BIGINT';
      case 'double' || 'num':
        return 'DOUBLE PRECISION';
    }
    final bool scalarText =
        reference || base == 'String' || base == 'DateTime' || enums.containsKey(base);
    return indexed && scalarText ? 'VARCHAR(255)' : 'TEXT';
  }

  /// Whether the model has a key field, which is what gives it a query.
  static bool _hasKeyField(List<Map<String, String>> fields) {
    if (fields.isEmpty) return false;
    try {
      _keyFieldOf(fields);
      return true;
    } on StateError {
      return const <String>{'int', 'double', 'num', 'bool', 'DateTime'}.contains(
        fields.first['type']!.replaceAll('?', '').trim(),
      );
    }
  }

  static String _capital(String name) =>
      '${name[0].toUpperCase()}${name.substring(1)}';

  /// The lazy relation members of [className]: `order.customer` for each
  /// relation it holds a key for, and `customer.orders` for each that points
  /// at it. Read what `include` loaded, or load.
  static void _writeRelationMembers(
    StringBuffer sb,
    String className,
    List<_Relation> relations,
  ) {
    for (final _Relation r in relations) {
      if (r.source == className && !r.typed) {
        sb.writeln('  /// What [${r.field}] points at: `await ${_lower(className)}.${r.property}.load()`,');
        sb.writeln('  /// or `.value` once `include` has loaded it.');
        sb.writeln(
          '  static final Expando<DVLoaded<${r.target}>> _dv${_capital(r.property)}Slot =',
        );
        sb.writeln("      Expando<DVLoaded<${r.target}>>('$className.${r.property}');");
        sb.writeln('  DVRelation<$className, ${r.target}> get ${r.property} =>');
        sb.writeln('      DVRelation<$className, ${r.target}>(');
        sb.writeln('        this,');
        sb.writeln('        _dv${_capital(r.property)}Slot,');
        if (r.nullable) {
          sb.writeln(
            '        () => ${r.field} == null ? Future<${r.target}?>.value() : ${r.target}.find(${r.field}!),',
          );
        } else {
          sb.writeln('        () => ${r.target}.find(${r.field}),');
        }
        sb.writeln('      );');
        sb.writeln();
      }
      if (r.target == className && r.inverse != null) {
        sb.writeln('  /// Every [${r.source}] whose [${r.field}] is this one, as a query');
        sb.writeln('  /// (`.query`, `.where(...)`) and as the list `include` loaded.');
        sb.writeln(
          '  static final Expando<core.List<${r.source}>> _dv${_capital(r.inverse!)}Slot =',
        );
        sb.writeln("      Expando<core.List<${r.source}>>('$className.${r.inverse}');");
        sb.writeln('  DVRelationList<$className, ${r.source}> get ${r.inverse} =>');
        sb.writeln('      DVRelationList<$className, ${r.source}>(');
        sb.writeln('        this,');
        sb.writeln('        _dv${_capital(r.inverse!)}Slot,');
        sb.writeln(
          r.typed
              ? '        ${r.source}.where((DVRow<${r.source}> row) => row.${r.field}.equals(this)),'
              : '        ${r.source}.where((DVRow<${r.source}> row) => row.${r.field}.equals(${r.targetKey})),',
        );
        sb.writeln('      );');
        sb.writeln();
      }
    }
  }

  static String _lower(String name) =>
      '${name[0].toLowerCase()}${name.substring(1)}';

  /// `@DVModel.embedded()` over a field, as the annotation, the type and the name.
  static final RegExp _embeddedFieldPattern = RegExp(
    r'@DVModel\.embedded\s*\(\s*\)\s*(?:@[A-Za-z0-9_.]+\s*(?:\([^)]*\))?\s*)*final\s+(.+?)\s+([A-Za-z0-9_]+)\s*(?:=|;)',
    dotAll: true,
  );

  /// The model a field refers to by its type, when the field is a reference:
  /// a single declared model with a String key, not marked embedded. A list
  /// or a map of models is never one.
  static String? _typedTarget(
    Map<String, String> field,
    Map<String, _ModelFacts> facts,
    Set<String> embedded,
  ) {
    if (embedded.contains(field['name'])) return null;
    final String base = field['type']!.trim().replaceAll('?', '');
    return facts.containsKey(base) ? base : null;
  }

  /// The relations among the models in [files]: a field `customerId` that
  /// names a declared model `Customer` whose key is a `String`.
  static Future<List<_Relation>> _collectRelations(
    List<FileSystemEntity> files,
    Set<String> modelNames,
    String? ownModuleId,
  ) async {
    // A module's tables are named at run time, so nothing here can point at
    // one by name.
    if (ownModuleId != null) return const <_Relation>[];
    final Map<String, _ModelFacts> facts = <String, _ModelFacts>{};
    final Map<String, Set<String>> embeddedOf = <String, Set<String>>{};
    final Map<String, List<Map<String, String>>> fieldsOf = <String, List<Map<String, String>>>{};
    for (final FileSystemEntity entity in files) {
      if (entity is! File) continue;
      final String content = dvDesugarPrimaryConstructors(await entity.readAsString());
      final String masked = dvMaskAnnotationArgs(content, 'DVModel');
      for (final RegExpMatch match in RegExp(
        r'@DVModel\s*\(([^)]*)\)\s*(?:@pragma\([^)]*\)\s*)*class\s+(_[A-Za-z0-9_]+)\b',
        dotAll: true,
      ).allMatches(masked)) {
        final String args =
            dvAnnotationArgs(content.substring(match.start), 'DVModel') ?? '';
        final String source = match.group(2)!;
        final String name = source.substring(1);
        final List<Map<String, String>> fields = dvModelFields(content, source);
        if (fields.isEmpty) continue;
        String? key;
        try {
          key = _keyFieldOf(fields);
        } on StateError {
          continue;
        }
        if (fields.firstWhere((Map<String, String> f) => f['name'] == key)['type']!.trim() != 'String') {
          continue;
        }
        facts[name] = _ModelFacts(
          key,
          RegExp(r'\btenantScoped\s*:\s*true\b').hasMatch(args),
          RegExp(r'\boffline\s*:\s*DVConflict\.').hasMatch(args) ||
          RegExp(r'\blocal\s*:\s*true\b').hasMatch(args),
        );
        fieldsOf[name] = fields;
        embeddedOf[name] = <String>{
          for (final RegExpMatch e in _embeddedFieldPattern.allMatches(dvModelClassBody(content, source))) e.group(2)!,
        };
      }
    }
    final List<_Relation> out = <_Relation>[];
    final Map<String, int> pointsAt = <String, int>{};
    for (final MapEntry<String, List<Map<String, String>>> entry in fieldsOf.entries) {
      final String source = entry.key;
      if (facts[source]!.offline) continue;
      for (final Map<String, String> field in entry.value) {
        final String type = field['type']!.trim();
        final String base = type.replaceAll('?', '');
        final String? target = _typedTarget(field, facts, embeddedOf[source]!) ??
            (base == 'String' ? dvStudioRelationOf(field['name']!, base, modelNames, source) : null);
        if (target == null) continue;
        final _ModelFacts? t = facts[target];
        if (t == null || t.offline) continue;
        pointsAt['$source>$target'] = (pointsAt['$source>$target'] ?? 0) + 1;
      }
    }
    for (final MapEntry<String, List<Map<String, String>>> entry in fieldsOf.entries) {
      final String source = entry.key;
      if (facts[source]!.offline) continue;
      final Set<String> names = <String>{for (final Map<String, String> f in entry.value) f['name']!};
      for (final Map<String, String> field in entry.value) {
        final String type = field['type']!.trim();
        final String base = type.replaceAll('?', '');
        final String? typedTarget = _typedTarget(field, facts, embeddedOf[source]!);
        final String? target = typedTarget ??
            (base == 'String' ? dvStudioRelationOf(field['name']!, base, modelNames, source) : null);
        if (target == null) continue;
        final _ModelFacts? t = facts[target];
        if (t == null || t.offline) continue;
        final String name = field['name']!;
        final String property = typedTarget != null ? name : name.replaceFirst(RegExp(r'(Id|Key|Slug)$'), '');
        // A name the model already uses, or two relations to one target
        // (where `customerId` and `customerKey` would both be `customer`),
        // gets no relation members rather than a guess.
        // A model-typed field is always a reference, however many fields of
        // the model point at one target (a buyer and a seller). A key field is
        // only a relation when it is the one, because its member name is
        // taken from the field.
        final bool several = pointsAt['$source>$target'] != 1;
        if (typedTarget == null && (names.contains(property) || several)) {
          continue;
        }
        final String inverse = '${_lower(source)}s';
        final Set<String> targetNames = <String>{
          for (final Map<String, String> f in fieldsOf[target]!) f['name']!,
        };
        out.add(_Relation(
          source: source,
          field: name,
          property: property,
          target: target,
          targetKey: t.key,
          nullable: type.endsWith('?'),
          targetTenantScoped: t.tenantScoped,
          inverse: targetNames.contains(inverse) || several ? null : inverse,
          typed: typedTarget != null,
        ));
      }
    }
    // A target pointed at from one model by two relations of different
    // names gets an inverse for each only when the names differ, and they do:
    // the source class name decides it.
    return out;
  }

  /// The names a model's generated query members take, so a field called
  /// one of them is refused rather than shadowed (DV-QUERY-017).
  static const List<String> _queryMemberNames = <String>[
    'where',
    'orderBy',
    'query',
    'withDeleted',
  ];

  /// `Model.query`, `Model.where`, `Model.orderBy` and, for a soft-delete
  /// model, `Model.withDeleted`: the typed query entry points.
  static void _writeQueryMembers(
    StringBuffer sb,
    String className,
    List<Map<String, String>> fields,
    bool softDelete, {
    Set<String> references = const <String>{},
  }) {
    for (final String member in _queryMemberNames) {
      if (member == 'withDeleted' && !softDelete) continue;
      if (fields.any((Map<String, String> f) => f['name'] == member)) {
        throw StateError(
          'Dartvel DV-QUERY-017: $className has a field named $member, which '
          'the generated $className.$member query member would clash with. '
          'Rename the field.',
        );
      }
    }
    sb.writeln('  /// Every [$className] the caller may see, as a query:');
    sb.writeln('  /// `$className.query.count()`. Nothing runs until a terminal');
    sb.writeln('  /// method such as `all`, `first` or `count` is called.');
    sb.writeln('  static DVQuery<$className> get query =>');
    sb.writeln('      DVQuery<$className>(DVQuerySource<$className>(');
    sb.writeln('        table: _dvRecords,');
    sb.writeln('        loadMany: _dvLoadAll,');
    // The fields a record cannot be read back without (_fromRow throws
    // DVIncompleteRecordError for one left empty): not nullable, no default,
    // not a reference. The query leaves such a record out in the database,
    // so its counts, sums and pages agree with what it shows.
    final List<String> required = <String>[
      for (final Map<String, String> field in fields)
        if (!field['type']!.endsWith('?') && field['default'] == null && !references.contains(field['name']))
          '\'${field['name']}\'',
    ];
    if (required.isNotEmpty) sb.writeln('        required: <String>[${required.join(', ')}],');
    sb.writeln('      ));');
    sb.writeln();
    sb.writeln('  /// The [$className] rows [predicate] picks, as a query. The');
    sb.writeln('  /// filter runs in the database:');
    sb.writeln('  /// `$className.where((row) => row.field > 10).count()`.');
    sb.writeln('  static DVQuery<$className> where(');
    sb.writeln('    DVWhere<$className> Function(DVRow<$className> row) predicate,');
    sb.writeln('  ) => query.where(predicate);');
    sb.writeln();
    sb.writeln('  /// Every [$className], ordered by the keys [order] lists.');
    sb.writeln('  static DVQuery<$className> orderBy(');
    sb.writeln('    core.List<DVOrder<$className>> Function(DVRow<$className> row) order,');
    sb.writeln('  ) => query.orderBy(order);');
    sb.writeln();
    if (softDelete) {
      sb.writeln('  /// Queries that include soft-deleted records, which [find]');
      sb.writeln('  /// and [all] leave out.');
      sb.writeln('  static DVQuery<$className> get withDeleted => query.withDeleted;');
      sb.writeln();
    }
  }

  /// What a relation (`DVBelongsTo`) has itself, which a field reached through
  /// it cannot be named.
  static const Set<String> _relationMembers = <String>{
    'column',
    'foreignKeyOf',
    'keyOf',
    'targetKeyColumn',
    'target',
    'store',
    'eager',
    'equals',
    'oneOf',
    'has',
    'isNull',
    'isNotNull',
    'attach',
    'through',
    'hashCode',
    'runtimeType',
    'toString',
    'noSuchMethod',
  };

  /// The extension that gives a query's row one typed member per field.
  static void _writeQueryFields(
    StringBuffer sb,
    String className,
    List<Map<String, String>> fields,
    Map<String, List<String>> enums,
    Set<String> encrypted,
    List<_Relation> relations,
  ) {
    final StringBuffer members = StringBuffer();
    // The same fields again, for reaching them through a relation.
    final StringBuffer pathMembers = StringBuffer();
    for (final Map<String, String> field in fields) {
      final String name = field['name']!;
      // Ciphertext is randomised, so it matches nothing: no predicate.
      if (encrypted.contains(name)) continue;
      final String type = field['type']!.trim();
      final bool nullable = type.endsWith('?');
      final String base = nullable ? type.substring(0, type.length - 1) : type;
      final String? declaration = switch (base) {
        'String' => nullable
            ? 'DVNullableTextField<$className>'
            : 'DVTextField<$className>',
        'int' || 'double' || 'num' => nullable
            ? 'DVNullableNumberField<$className, $base>'
            : 'DVNumberField<$className, $base>',
        'bool' => nullable
            ? 'DVNullableBoolField<$className>'
            : 'DVBoolField<$className>',
        'DateTime' => nullable
            ? 'DVNullableDateField<$className>'
            : 'DVDateField<$className>',
        _ when enums.containsKey(base) => nullable
            ? 'DVNullableEnumField<$className, $base>'
            : 'DVEnumField<$className, $base>',
        _ => null,
      };
      if (declaration == null) continue;
      final String extra = enums.containsKey(base) ? ", $base.values" : '';
      members.writeln('  $declaration get $name =>');
      members.writeln("      const $declaration('$name'$extra);");
      // Through a relation the model is one of the owner's, so the field's
      // model type is the owner's (`M`) and its conditions are carried
      // through the relation. A name the relation already has (`has`,
      // `equals`, `column` ...) would never be reached: an extension member
      // loses to the one the class has, and reads as though it worked.
      if (!_relationMembers.contains(name)) {
        final String pathDeclaration = declaration.replaceFirst('<$className', '<M');
        pathMembers.writeln('  $pathDeclaration get $name =>');
        pathMembers.writeln("      $pathDeclaration('$name'$extra, through: through);");
      }
    }
    // The relations: what a query can ask of a model that points at another,
    // and the inverse on the model that is pointed at.
    for (final _Relation r in relations) {
      if (r.source == className) {
        members.writeln('  DVBelongsTo<$className, ${r.target}> get ${r.property} =>');
        members.writeln('      DVBelongsTo<$className, ${r.target}>(');
        members.writeln("        column: '${r.field}',");
        members.writeln(
          r.typed
              ? '        foreignKeyOf: ($className owner) => owner.${r.field}${r.nullable ? '?' : ''}.${r.targetKey},'
              : '        foreignKeyOf: ($className owner) => owner.${r.field},',
        );
        members.writeln('        keyOf: (${r.target} related) => related.${r.targetKey},');
        members.writeln("        targetKeyColumn: '${r.targetKey}',");
        members.writeln('        target: () => ${r.target}.query,');
        if (r.typed) {
          // The field is the related model, loaded with every read.
          members.writeln('        eager: true,');
          members.writeln('        store: ($className owner, ${r.target}? related) {},');
        } else {
          members.writeln(
            '        store: ($className owner, ${r.target}? related) =>',
          );
          members.writeln(
            '            $className._dv${_capital(r.property)}Slot[owner] = DVLoaded<${r.target}>(related),',
          );
        }
        members.writeln('      );');
      }
      if (r.target == className && r.inverse != null) {
        members.writeln('  DVHasMany<$className, ${r.source}> get ${r.inverse} =>');
        members.writeln('      DVHasMany<$className, ${r.source}>(');
        members.writeln('        parentKeyOf: ($className parent) => parent.${r.targetKey},');
        members.writeln("        parentKeyColumn: '${r.targetKey}',");
        members.writeln("        childColumn: '${r.field}',");
        members.writeln(
          r.typed
              ? '        childForeignKeyOf: (${r.source} child) => child.${r.field}${r.nullable ? '?' : ''}.${r.targetKey},'
              : '        childForeignKeyOf: (${r.source} child) => child.${r.field},',
        );
        members.writeln('        child: () => ${r.source}.query,');
        members.writeln(
          '        store: ($className parent, core.List<${r.source}> children) =>',
        );
        members.writeln(
          '            $className._dv${_capital(r.inverse!)}Slot[parent] = children,',
        );
        members.writeln('      );');
      }
    }
    sb.writeln();
    sb.writeln('/// The typed fields of [$className] a query reads. Generated;');
    sb.writeln('/// application code reaches them through the query lambda.');
    sb.writeln('extension \$${className}Fields on DVRow<$className> {');
    sb.write(members);
    sb.writeln('}');
    // The model that other models point at: its fields, reached through the
    // relation, so `order.customer.region.equals('EU')` reads as it says.
    if (relations.any((_Relation r) => r.target == className)) {
      sb.writeln();
      sb.writeln('/// The fields of [$className], reached through a relation that points at it:');
      sb.writeln('/// `order.customer.region.equals(\'EU\')`. Generated.');
      sb.writeln('extension \$${className}Path<M extends Object> on DVBelongsTo<M, $className> {');
      sb.write(pathMembers);
      sb.writeln('}');
    }
    // A query draws itself a page at a time: `Order.where(...).List()`.
    sb.writeln();
    sb.writeln('/// A query of [$className] drawn a page at a time: `$className.where(...).List()`');
    sb.writeln('/// reads [pageSize] records, and "Load more" reads the next by cursor.');
    sb.writeln('extension \$${className}Views on DVQuery<$className> {');
    sb.writeln('  /// The records as a lazy list, a page at a time.');
    sb.writeln('  Widget List({Widget Function($className)? builder, int pageSize = 25}) =>');
    sb.writeln('      DVPagedModels<$className>(');
    sb.writeln('        query: this,');
    sb.writeln('        perPage: pageSize,');
    sb.writeln('        builder: (loaded) => $className.List(loaded, builder: builder),');
    sb.writeln('      );');
    sb.writeln();
    sb.writeln('  /// The records as a table, a page at a time.');
    sb.writeln('  Widget Table({int columns = 2, Widget Function($className)? builder, int pageSize = 25}) =>');
    sb.writeln('      DVPagedModels<$className>(');
    sb.writeln('        query: this,');
    sb.writeln('        perPage: pageSize,');
    sb.writeln('        builder: (loaded) => $className.Table(loaded, columns: columns, builder: builder),');
    sb.writeln('      );');
    sb.writeln('}');
  }

  static String? _structuredWrite(String source, String type, Map<String, List<String>> enums, Set<String> models) {
    if (enums.containsKey(type)) return '$source.name';
    if (models.contains(type)) return '$source.toJson()';
    final list = RegExp(r'^List<(.+)>$').firstMatch(type);
    if (list != null) {
      final element = _elementWrite('item', list.group(1)!.trim(), enums, models);
      return element == null ? null : '$source.map((item) => $element).toList()';
    }
    final map = RegExp(r'^Map<String,\s*(.+)>$').firstMatch(type);
    if (map != null) {
      final element = _elementWrite('value', map.group(1)!.trim(), enums, models);
      return element == null ? null : '$source.map((key, value) => MapEntry(key, $element))';
    }
    return null;
  }

  static String? _elementWrite(String source, String type, Map<String, List<String>> enums, Set<String> models) {
    if (type.endsWith('?')) {
      final inner = _structuredWrite('$source!', type.substring(0, type.length - 1), enums, models);
      return inner == null ? null : '$source == null ? null : $inner';
    }
    return _structuredWrite(source, type, enums, models);
  }

  /// How a field is read back out of a JSON map.
  ///
  /// Casting is not enough: a decoded map holds strings and numbers, so a
  /// straight `as DateTime` or `as int` throws on exactly the values
  /// `toJson` produced.
  static String _fromJsonValue(
    Map<String, String> field,
    Set<String> models, [
    Map<String, List<String>> enums = const <String, List<String>>{},
  ]) {
    final name = field['name']!;
    final type = field['type']!;
    final nullable = type.endsWith('?');
    final base = nullable ? type.substring(0, type.length - 1) : type;
    final structured = _structuredRead("json['$name']", base, models, enums);
    if (structured != null) {
      return nullable ? "json['$name'] == null ? null : ($structured)" : structured;
    }
    final read = switch (base) {
      'DateTime' => "_dvAsDateTime(json['$name'])",
      'int' => "_dvAsNum(json['$name']).toInt()",
      'double' => "_dvAsNum(json['$name']).toDouble()",
      'num' => "_dvAsNum(json['$name'])",
      'DVSceneAsset' => nullable
          ? "DVSceneAsset.fromJson(json['$name'])"
          : "DVSceneAsset.fromJson(json['$name'])!",
      _ => "json['$name'] as $type",
    };
    // A plain cast already carries the `?`; a coercion helper does not, so
    // only those need the null guard.
    if (!nullable || !read.startsWith('_dv')) return read;
    return "json['$name'] == null ? null : $read";
  }

  /// An expression reading [source] as a [type] that is a list, a map or one
  /// of this project's [models]; null for any other type, which keeps its
  /// plain cast. Lists and maps are rebuilt element by element and a nested
  /// model goes through its own parser, because the decoded JSON they arrive
  /// as is List<dynamic> / Map<String, dynamic> and a cast of that throws.
  /// [type] with every `List<` written `core.List<`, for code inside a
  /// generated model class, where a bare List is the class's List widget.
  static String _coreList(String type) =>
      type.replaceAllMapped(RegExp(r'(^|[^\w.])List<'), (m) => '${m[1]}core.List<');

  static String? _structuredRead(String source, String type, Set<String> models, [Map<String, List<String>> enums = const <String, List<String>>{}]) {
    // An enum travels as its name (see _structuredWrite); a cast of that
    // string to the enum throws.
    if (enums.containsKey(type)) return '$type.values.byName($source as String)';
    final list = RegExp(r'^List<(.+)>$').firstMatch(type);
    if (list != null) {
      return "(_dvAsJson($source) as core.List).map((item) => ${_elementRead('item', list.group(1)!.trim(), models, enums)}).toList()";
    }
    final map = RegExp(r'^Map<String,\s*(.+)>$').firstMatch(type);
    if (map != null) {
      return "(_dvAsJson($source) as Map).map((key, value) => MapEntry(key as String, ${_elementRead('value', map.group(1)!.trim(), models, enums)}))";
    }
    if (models.contains(type)) {
      return "${type}Parser.fromJson(Map<String, Object?>.from(_dvAsJson($source) as Map))";
    }
    return null;
  }

  /// One element of a list or map: [type] may itself be nullable, a
  /// collection, a model or a primitive.
  static String _elementRead(String source, String type, Set<String> models, [Map<String, List<String>> enums = const <String, List<String>>{}]) {
    if (type.endsWith('?')) {
      return "$source == null ? null : (${_elementRead(source, type.substring(0, type.length - 1), models, enums)})";
    }
    final structured = _structuredRead(source, type, models, enums);
    if (structured != null) return structured;
    return switch (type) {
      'int' => '_dvAsNum($source).toInt()',
      'double' => '_dvAsNum($source).toDouble()',
      'num' => '_dvAsNum($source)',
      'DateTime' => '_dvAsDateTime($source)',
      'dynamic' || 'Object?' || 'Object' => source,
      _ => '$source as $type',
    };
  }

  static String? _factoryAdminValue(String type, String name) {
    final baseType = type.replaceAll('?', '');
    final lowerName = name.toLowerCase();
    if (baseType == 'String') {
      if (lowerName.contains('email')) return "'admin@example.com'";
      if (lowerName.contains('name')) return "'Admin User'";
      if (lowerName.contains('role')) return "'admin'";
      if (lowerName.contains('status')) return "'active'";
    }
    if (baseType == 'bool' &&
        (lowerName.contains('admin') || lowerName.contains('active'))) {
      return 'true';
    }
    return null;
  }

  /// The models an `@DVPolicy` class anywhere under [root]'s `lib/` answers
  /// `view` for.
  static Set<String> _viewPolicyResources(String root) {
    final Directory lib = Directory(p.join(root, 'lib'));
    if (!lib.existsSync()) return const <String>{};
    final Set<String> resources = <String>{};
    for (final FileSystemEntity entity
        in lib.listSync(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final String rel =
          p.relative(entity.path, from: root).replaceAll(r'\', '/');
      if (rel.contains('dartvel_client/') || rel.endsWith('.g.dart')) continue;
      final String source = entity.readAsStringSync();
      if (!source.contains('@DVPolicy(')) continue;
      for (final DVPolicyClass policy in dvPolicyClassesIn(source, rel)) {
        if (policy.methods.any((DVPolicyMethod m) => m.action == 'view')) {
          resources.add(policy.resource);
        }
      }
    }
    return resources;
  }

  /// The field a model's records are stored and found under: `id`, else
  /// `slug`, else the first String field ([dvModelKeyField]). Throws
  /// [StateError] for a model with no String field.
  ///
  /// Not the field its page route carries ([dvModelPageField]), which
  /// prefers the slug: a model with both is found by its id, and its page
  /// looks the slug up on its own.
  static String _keyFieldOf(List<Map<String, String>> fields) {
    final String? key = dvModelKeyField(<DVPublicPagesField>[
      for (final Map<String, String> field in fields)
        (name: field['name']!, type: field['type']!),
    ]);
    if (key != null) return key;
    throw StateError(
      'A data model needs a String id, slug, or other String field to be '
      'the key its records are found by.',
    );
  }



  /// This project's own module id, when the project is a Dartvel module.
  ///
  /// `dartvel.module.id` in the module's own pubspec. A module's models are
  /// generated from the module's project, long before anybody mounts it, so
  /// the parent's data mode cannot be written into them -- they carry the id
  /// and ask at run time instead. Null for an ordinary application, which is
  /// nobody's module and reads its own tables.
  /// `all`, `find`, `save` and `destroy` for a data model that declared
  /// `offline:`.
  ///
  /// The same members any model has, read and written the same way. What
  /// differs is underneath: they go to this device's copy, a write is queued
  /// as well as written, and the runtime sends the queue when the server can
  /// be reached -- so a save in a tunnel returns at once and reaches the
  /// server later, and nothing in the application says when.
  ///
  /// A save is not checked against the version it read here: the device's
  /// copy has one writer. The check that matters is the server's, which
  /// resolves the replayed write by the strategy the model declared.
  static void _writeOfflinePersistence(
    StringBuffer sb, {
    required String className,
    required String? keyField,
    required String offlineId,
    required List<Map<String, String>> fields,
    required String Function(Map<String, String>) toParam,
    required bool semantic,
    required bool searchIndexed,
  }) {
    sb.writeln('  /// Every [$className] on this device, including writes not');
    sb.writeln('  /// yet sent.');
    sb.writeln('  static Future<core.List<$className>> all() async {');
    sb.writeln('    final records = await (await _dvOffline()).all();');
    sb.writeln('    return dvLoadEach<$className>(records, _dvLoaded);');
    sb.writeln('  }');
    sb.writeln();
    sb.writeln('  /// The [$className] on this device whose $keyField matches,');
    sb.writeln('  /// or null. Answered with no network.');
    sb.writeln('  static Future<$className?> find(String $keyField) async {');
    sb.writeln('    final record = await (await _dvOffline()).read($keyField);');
    sb.writeln('    return record == null ? null : dvLoadEach<$className>(<DVRecord>[record], _dvLoaded).firstOrNull;');
    sb.writeln('  }');
    sb.writeln();
    sb.writeln('  /// Stores [model] on this device at once and publishes the');
    sb.writeln('  /// change; it reaches the server when the server can be');
    sb.writeln('  /// reached. A write the server resolves differently comes');
    sb.writeln('  /// back as a change, and [syncState] says where it stands.');
    sb.writeln('  ///');
    sb.writeln('  /// [onConflict] is not asked: the model declared how a');
    sb.writeln('  /// replayed write is resolved, and the server applies that.');
    sb.writeln(
      '  static Future<$className> save($className model, {DVConflict onConflict = DVConflict.ask}) async {',
    );
    sb.writeln('    final store = await _dvOffline();');
    sb.writeln('    final existed = await store.read(model.$keyField) != null;');
    _writeBeforeSave(sb, className, isNew: '!existed');
    sb.writeln('    final written = await store.write(<String, Object?>{');
    for (final Map<String, String> f in fields) {
      sb.writeln("      '${f['name']}': ${toParam(f)},");
    }
    sb.writeln('    });');
    sb.writeln('    _dvRead[model] = written;');
    sb.writeln("    DVOfflineSync.written('$offlineId');");
    sb.writeln('    await DVModelSync.publish<$className>(');
    sb.writeln('      model,');
    sb.writeln(
      '      kind: existed ? DVModelChangeKind.updated : DVModelChangeKind.created,',
    );
    sb.writeln('    );');
    sb.writeln('    await DVModelObservers.afterSave<$className>(model, isNew: !existed);');
    if (semantic) sb.writeln('    await _dvSemanticIndex?.indexed(model);');
    if (searchIndexed) sb.writeln('    await _dvSearchIndex?.indexed(model);');
    sb.writeln('    return model;');
    sb.writeln('  }');
    sb.writeln();
    sb.writeln('  /// Removes [model] from this device at once and publishes');
    sb.writeln('  /// the deletion; the server is told when it can be reached.');
    sb.writeln('  static Future<void> destroy($className model) async {');
    sb.writeln('    await DVModelObservers.beforeDelete<$className>(model);');
    sb.writeln('    await (await _dvOffline()).delete(model.$keyField);');
    sb.writeln('    _dvRead[model] = null;');
    sb.writeln("    DVOfflineSync.written('$offlineId');");
    sb.writeln(
      '    await DVModelSync.publish<$className>(model, kind: DVModelChangeKind.deleted);',
    );
    sb.writeln('    await DVModelObservers.afterDelete<$className>(model);');
    if (semantic) {
      sb.writeln('    await _dvSemanticIndex?.removed(model.$keyField);');
    }
    if (searchIndexed) {
      sb.writeln('    await _dvSearchIndex?.removed(model.$keyField);');
    }
    sb.writeln('  }');
  }

  /// The `observe` member: one call registers any of the lifecycle hooks of
  /// this model, and the returned observation cancels them.
  static void _writeObserve(
    StringBuffer sb, {
    required String className,
    required bool softDelete,
  }) {
    sb.writeln('  /// Hooks into this model\'s lifecycle. `saving`, `creating` and');
    sb.writeln('  /// `updating` run before a write and may return a replacement');
    final String guards = softDelete ? 'deleting` and `restoring' : 'deleting';
    sb.writeln('  /// model (null keeps it); `$guards` run before and');
    sb.writeln('  /// can only let it go ahead. Any of them refuses by throwing');
    sb.writeln('  /// [DVModelVetoed]; nothing is written then. The past-tense hooks');
    sb.writeln('  /// run after the change is stored. With [afterCommit] they wait');
    sb.writeln('  /// for the open DV.transaction to commit and are dropped if it');
    sb.writeln('  /// rolls back. Cancel the returned observation to remove them.');
    sb.writeln('  static DVModelObservation observe({');
    for (final String hook in <String>['saving', 'creating', 'updating']) {
      sb.writeln('    FutureOr<$className?> Function($className model)? $hook,');
    }
    sb.writeln('    FutureOr<void> Function($className model)? deleting,');
    sb.writeln('    FutureOr<void> Function($className model)? restoring,');
    for (final String hook in <String>['saved', 'created', 'updated', 'deleted', 'restored']) {
      sb.writeln('    FutureOr<void> Function($className model)? $hook,');
    }
    sb.writeln('    bool afterCommit = false,');
    sb.writeln('  }) =>');
    sb.writeln('      DVModelObservers.add<$className>(');
    for (final String hook in <String>[
      'saving', 'creating', 'updating', 'deleting', 'restoring',
      'saved', 'created', 'updated', 'deleted', 'restored',
    ]) {
      sb.writeln('        $hook: $hook,');
    }
    sb.writeln('        afterCommit: afterCommit,');
    sb.writeln('      );');
    sb.writeln();
  }

  /// The start of a generated `save`: the before-hooks, and a replacement they
  /// return inheriting the version the model was read at.
  static void _writeBeforeSave(
    StringBuffer sb,
    String className, {
    required String isNew,
  }) {
    sb.writeln(
      '    final $className next = await DVModelObservers.beforeSave<$className>(model, isNew: $isNew);',
    );
    sb.writeln('    if (!identical(next, model)) {');
    sb.writeln('      _dvRead[next] = _dvRead[model];');
    sb.writeln('      model = next;');
    sb.writeln('    }');
  }

  /// Model class name to the route of the page whose `@DVPage(record: ...)`
  /// names it, from the project's pages directory. The route is the page
  /// file's, so nothing repeats it.
  static Map<String, String> _recordPages(String root) {
    String pagesDir = 'lib/pages';
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (pubspec.existsSync()) {
      final Object? loaded = loadYaml(pubspec.readAsStringSync());
      final Object? dartvel = loaded is YamlMap ? loaded['dartvel'] : null;
      final Object? named = dartvel is YamlMap ? dartvel['pagesDir'] : null;
      if (named is String && named.trim().isNotEmpty) pagesDir = named.trim();
    }
    final Map<String, String> pages = <String, String>{};
    for (final (String route, String where) in dvGeneratedPageRoutes(root, pagesDir)) {
      final String file = p.join(root, where.substring(0, where.lastIndexOf(':')));
      final String? args = dvAnnotationArgs(File(file).readAsStringSync(), 'DVPage');
      if (args == null) continue;
      for (final String arg in dvSplitArgs(args)) {
        final RegExpMatch? named =
            RegExp(r'^record\s*:\s*([A-Za-z_][A-Za-z0-9_]*)$').firstMatch(arg.trim());
        if (named == null) continue;
        final String model = named.group(1)!;
        final String? taken = pages[model];
        if (taken != null && taken != route) {
          throw StateError(
            'Dartvel: two pages say they show $model records ($taken and '
            '$route). Say record: $model on the one a record is opened at.',
          );
        }
        pages[model] = route;
      }
    }
    return pages;
  }

  /// The page [className]'s records are shown on, for its Studio spec:
  /// the page that names it, else its generated record page. Each `:param`
  /// of the route must be one of [fieldNames], or a draft could not be put
  /// at its address.
  static String? _recordPageOf(
    String className,
    Map<String, String> recordPages,
    String? generatedRoute,
    Set<String> fieldNames,
  ) {
    final String? route = recordPages[className] ?? generatedRoute;
    if (route == null) return null;
    for (final String segment in route.split('/')) {
      if (!segment.startsWith(':')) continue;
      final String name = segment.substring(1);
      if (!fieldNames.contains(name)) {
        throw StateError(
          'Dartvel: the page at $route says it shows $className records, and '
          '$className has no field named $name for its :$name. Name the page '
          'file after one of its fields, such as [id] or [slug].',
        );
      }
    }
    return route;
  }

  static String? _ownModuleId(String root) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return null;
    final Object? loaded = loadYaml(pubspec.readAsStringSync());
    if (loaded is! YamlMap) return null;
    final Object? dartvel = loaded['dartvel'];
    if (dartvel is! YamlMap) return null;
    final Object? module = dartvel['module'];
    if (module is! YamlMap) return null;
    final Object? id = module['id'];
    if (id == null) return null;
    final String value = '$id'.trim();
    return value.isEmpty ? null : value;
  }

  /// `dartvel.nativeCurrency`, upper-cased, or null.
  ///
  /// The specification: "Native prices use the nativeCurrency setting under
  /// the dartvel: pubspec key". A model declaring a price without it is
  /// refused rather than given a guessed currency, because a hundred of the
  /// wrong currency is a plausible number that nothing downstream can catch.
  static String? _nativeCurrency(String root) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return null;
    final Object? loaded = loadYaml(pubspec.readAsStringSync());
    if (loaded is! YamlMap) return null;
    final Object? dartvel = loaded['dartvel'];
    if (dartvel is! YamlMap) return null;
    final Object? currency = dartvel['nativeCurrency'];
    if (currency == null) return null;
    final String value = '$currency'.trim().toUpperCase();
    if (value.isEmpty) return null;
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(value)) {
      throw StateError(
        'Dartvel: dartvel.nativeCurrency is "$currency", which is not an ISO '
        '4217 code. It is three letters -- USD, EUR, JPY.',
      );
    }
    return value;
  }

  /// Renders `dartvel.search` from pubspec.yaml as a const DVSearchTuning.
  ///
  /// Ranking is configuration, not code, so it belongs in one declared place
  /// rather than repeated at every provider construction.
  static String _searchTuningSource(String root) {
    Object? search;
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (pubspec.existsSync()) {
      final Object? loaded = loadYaml(pubspec.readAsStringSync());
      if (loaded is YamlMap) {
        final Object? dartvel = loaded['dartvel'];
        if (dartvel is YamlMap) search = dartvel['search'];
      }
    }

    final StringBuffer synonyms = StringBuffer();
    bool typoTolerance = true;
    String pre = '<mark>';
    String post = '</mark>';

    if (search is YamlMap) {
      final Object? declared = search['synonyms'];
      if (declared is YamlMap) {
        for (final MapEntry<Object?, Object?> entry in declared.entries) {
          final Object? values = entry.value;
          if (values is! YamlList) continue;
          synonyms.write(
            "    '${esc('${entry.key}')}': <String>["
            '${values.map((Object? v) => "'${esc('$v')}'").join(', ')}'
            '],\n',
          );
        }
      }
      if (search['typoTolerance'] == false) typoTolerance = false;
      if (search['highlightPre'] is String) {
        pre = search['highlightPre'] as String;
      }
      if (search['highlightPost'] is String) {
        post = search['highlightPost'] as String;
      }
    }

    // core.List, not List. This lands inside the model's class body, which
    // holds a static List widget, and there a bare List is that member rather
    // than the type -- so every model with configured synonyms stopped
    // compiling, and nothing in the generator's own tests reads a pubspec
    // that declares any.
    final String synonymsSrc = synonyms.isEmpty
        ? 'const <String, core.List<String>>{}'
        : '<String, core.List<String>>{\n$synonyms  }';

    return 'DVSearchTuning(\n'
        '    synonyms: $synonymsSrc,\n'
        '    typoTolerance: $typoTolerance,\n'
        "    highlightPre: '${esc(pre)}',\n"
        "    highlightPost: '${esc(post)}',\n"
        '  )';
  }

}


/// A field name as a column heading.
///
/// `createdAt` reads as "Created at" rather than as the identifier, because a
/// table header is shown to a reader and announced to a screen reader.
String _columnLabel(String field) {
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < field.length; i += 1) {
    final String c = field[i];
    if (i > 0 && c.toUpperCase() == c && c.toLowerCase() != c) {
      out.write(' ');
      out.write(c.toLowerCase());
    } else {
      out.write(i == 0 ? c.toUpperCase() : c);
    }
  }
  return out.toString().replaceAll('_', ' ');
}


/// Every enum declared in [source], with its values in order.
///
/// An enhanced enum's values are the part before its first `;`, each one an
/// identifier with the arguments of its constructor after it.
Map<String, List<String>> dvStudioEnumValues(String source) {
  final Map<String, List<String>> enums = <String, List<String>>{};
  for (final RegExpMatch m in RegExp(
    r'\benum\s+([A-Za-z0-9_]+)\b[^{]*\{',
  ).allMatches(source)) {
    // The body up to the matching brace, so a value with a const map or a
    // nested brace in its arguments does not end it early.
    int depth = 1;
    int at = m.end;
    while (at < source.length && depth > 0) {
      final String c = source[at];
      if (c == '{') depth++;
      if (c == '}') depth--;
      at++;
    }
    String body = source.substring(m.end, at - 1);
    body = body.replaceAll(RegExp(r'//[^\n]*'), '');
    // The values end at the first semicolon outside parentheses.
    int parens = 0;
    int end = body.length;
    for (int i = 0; i < body.length; i++) {
      final String c = body[i];
      if (c == '(' || c == '[' || c == '{') parens++;
      if (c == ')' || c == ']' || c == '}') parens--;
      if (c == ';' && parens == 0) {
        end = i;
        break;
      }
    }
    final List<String> values = <String>[];
    parens = 0;
    final StringBuffer part = StringBuffer();
    void take() {
      final RegExpMatch? name = RegExp(r'^\s*(?:@\w+(?:\([^)]*\))?\s*)*([A-Za-z_][A-Za-z0-9_]*)')
          .firstMatch(part.toString());
      if (name != null) values.add(name.group(1)!);
      part.clear();
    }
    for (int i = 0; i < end; i++) {
      final String c = body[i];
      if (c == '(' || c == '[' || c == '{') parens++;
      if (c == ')' || c == ']' || c == '}') parens--;
      if (c == ',' && parens == 0) {
        take();
      } else {
        part.write(c);
      }
    }
    take();
    enums[m.group(1)!] = values;
  }
  return enums;
}

/// The declared model a field refers to by name: `accountId`, `accountSlug`
/// or `accountKey` of a String or int is a reference to `Account` when the
/// project declares one. Null otherwise, and never the model's own name.
String? dvStudioRelationOf(
  String field,
  String baseType,
  Set<String> models,
  String own,
) {
  if (baseType != 'String' && baseType != 'int') return null;
  final RegExpMatch? m =
      RegExp(r'^([a-z][A-Za-z0-9]*?)(Id|Slug|Key)$').firstMatch(field);
  if (m == null) return null;
  final String stem = m.group(1)!;
  final String name = '${stem[0].toUpperCase()}${stem.substring(1)}';
  if (name == own || !models.contains(name)) return null;
  return name;
}

/// [source] with the imports the rule constants need, after the framework's
/// own: the server copy keeps every import but Flutter's, so it has them too.
String _withRuleImports(String source, DVRuleConstants constants) {
  if (constants.imports.isEmpty) return source;
  const String anchor = "import 'package:dartvel_flutter/dartvel_flutter.dart';";
  final int at = source.indexOf(anchor);
  if (at < 0) return '${constants.importLines}\n$source';
  final int end = at + anchor.length;
  return '${source.substring(0, end)}\n${constants.importLines}${source.substring(end)}';
}
