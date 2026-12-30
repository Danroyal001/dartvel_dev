/// Studio served by the application's own backend.
///
/// A web-server binary carries Studio and serves it at the admin mount, to
/// the people granted it. What it served was a static manifest -- a model's
/// name and no record of it, and no page builder. This is the real Studio in
/// that place: [DVStudioScreen], with a page store that publishes to the
/// server, and sections for the records of every model, the build's routes,
/// functions and jobs, and who may open Studio.
///
/// Everything goes through a [DVStudioTransport], so the screens have no idea
/// they are in a browser. The browser's transport sends paths relative to the
/// page, which is served at the mount: `api/models` is `<mount>/api/models`
/// wherever the project mounted its admin.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart' as core
    show
        DVBackupSettings,
        DVDatabase,
        DVStudioApi,
        DVStudioModelSpec,
        Headers,
        Request,
        Response,
        dvBackupContents,
        dvBackupScheduleText,
        dvBackupSize,
        dvStudioMoment;
import 'package:dartvel_core/dartvel.dart'
    show
        DVAccess,
        DVModelAccess,
        DVStudioFieldSpec,
        DVStudioIndexSpec,
        DVStudioStatusSpec,
        DVStudioModelOrigin,
        dvStudioFieldLabel;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../../dartvel_flutter.dart';
import '../media/picked_files.dart' show dvPickArguments;
import '../accessibility/reduced_motion.dart' show dvMotionDuration;
import 'studio_first_run.dart';
import 'studio_server_transport_stub.dart'
    if (dart.library.js_interop) 'studio_server_transport_web.dart' as transport;
import 'studio_sign_in.dart';

part 'studio_data_api.dart';
part 'studio_forms.dart';
part 'studio_model_designer.dart';
part 'studio_media.dart';
part 'studio_backups_section.dart';

/// What the backend answered: a status and the decoded JSON body.
class DVStudioReply {
  const DVStudioReply(this.status, this.body);

  final int status;
  final Object? body;
}

/// Sends one request to the backend Studio is served by. [path] is relative
/// to the mount, with no leading slash.
typedef DVStudioTransport = Future<DVStudioReply> Function(
  String method,
  String path, {
  Object? body,
});

/// The browser's transport: same-origin, with the session cookie, and the
/// CSRF header every write needs.
///
/// [base] goes before every path: `<mount>/` for Studio in the application,
/// whose pages are at the application's base rather than the mount's.
DVStudioTransport dvStudioBrowserTransport({String base = ''}) {
  final math.Random random = math.Random.secure();
  const String alphabet =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  final String csrf = String.fromCharCodes(<int>[
    for (int i = 0; i < 32; i++)
      alphabet.codeUnitAt(random.nextInt(alphabet.length)),
  ]);
  return (String method, String path, {Object? body}) =>
      transport.dvStudioSend(method, '$base$path', body: body, csrf: csrf);
}

/// The page documents published on the server that served this page, from
/// its `/_dartvel/pages`. Empty when it answers anything else.
Future<List<DVPageDocument>> dvPublishedPagesFromServer() async {
  final DVStudioReply reply =
      await transport.dvStudioSend('GET', '/_dartvel/pages', csrf: '');
  final Object? body = reply.body;
  if (reply.status != 200 || body is! Map || body['pages'] is! List) {
    return const <DVPageDocument>[];
  }
  return <DVPageDocument>[
    for (final Object? page in body['pages']! as List)
      if (page is Map && page['document'] is Map)
        DVPageDocument.fromJson(
            (page['document']! as Map).cast<String, Object?>()),
  ];
}

/// A request the backend refused, with what it said.
class DVStudioRemoteError implements Exception {
  const DVStudioRemoteError(this.status, this.code, this.message,
      {this.fields = const <String, String>{}});

  final int status;
  final String code;
  final String message;

  /// What is wrong with each refused field, by field name, when the
  /// refusal is about values.
  final Map<String, String> fields;

  @override
  String toString() => message;
}

/// A page was changed in code since Studio last saved it -- on a
/// development server, where each page is also a file of the project -- and
/// Studio did not write over it.
class DVStudioChangedInCode extends DVStudioRemoteError {
  const DVStudioChangedInCode(this.path, this.inCode, String message)
      : super(409, 'changed_in_code', message);

  /// The file, relative to the project.
  final String path;

  /// The page as the file has it now.
  final DVPageDocument? inCode;
}

/// One field of a model, as the backend describes it.
class DVStudioField {
  const DVStudioField({
    required this.name,
    required this.type,
    this.sensitive = false,
    this.options,
    this.relation,
    DVStudioFieldSpec? spec,
  }) : _spec = spec;

  final DVStudioFieldSpec? _spec;

  /// The field as the backend describes it, rules included: the same
  /// description a compiled model and a designed one both have.
  DVStudioFieldSpec get spec =>
      _spec ??
      DVStudioFieldSpec(
        name: name,
        type: type,
        sensitive: sensitive,
        options: options,
        relation: relation,
      );

  factory DVStudioField.fromJson(Map<String, Object?> json) => DVStudioField(
        spec: DVStudioFieldSpec.fromJson(json),
        name: '${json['name']}',
        type: '${json['type']}',
        sensitive: json['sensitive'] == true,
        options: json['options'] is List
            ? <String>[
                for (final Object? option in json['options']! as List)
                  '$option',
              ]
            : null,
        relation: json['relation'] is String ? json['relation']! as String : null,
      );

  final String name;
  final String type;
  final bool sensitive;

  /// An enum's values, when the field is one.
  final List<String>? options;

  /// The model whose key this field holds, when it holds one.
  final String? relation;

  bool get nullable => type.endsWith('?');

  /// The type with no `?`.
  String get baseType => type.replaceAll('?', '').trim();

  /// Whether the value is a list, set or map, edited as JSON.
  bool get isCollection =>
      baseType.startsWith('List') ||
      baseType.startsWith('Set') ||
      baseType.startsWith('Map');

  /// Whether the field can be set here but never read back: a sensitive text
  /// field, drawn like a password field. Its value is never sent to Studio,
  /// so the input starts empty, and leaving it empty keeps what is stored.
  bool get writeOnly =>
      sensitive && options == null && relation == null && baseType == 'String';

  /// Whether Studio has a control for this type. Anything else is shown and
  /// left as it is.
  bool get editable =>
      !sensitive &&
      (options != null ||
          relation != null ||
          isCollection ||
          const <String>{'String', 'int', 'double', 'num', 'bool', 'DateTime'}
              .contains(baseType));
}

/// A model, as the backend describes it.
class DVStudioModel {
  const DVStudioModel({
    required this.model,
    required this.key,
    required this.fields,
    this.versioned = true,
    this.module,
    this.origin = DVStudioModelOrigin.code,
    this.softDelete = false,
    this.indexes = const <DVStudioIndexSpec>[],
    this.access,
    this.workflow = false,
    this.status,
    String? titleField,
  }) : _titleField = titleField;

  factory DVStudioModel.fromJson(Map<String, Object?> json) => DVStudioModel(
        workflow: json['workflow'] == true,
        status: DVStudioStatusSpec.tryFromJson(json['status']),
        titleField: json['titleField'] is String
            ? json['titleField']! as String
            : null,
        model: '${json['model']}',
        module: json['module'] is String ? json['module']! as String : null,
        key: '${json['key']}',
        versioned: json['versioned'] != false,
        softDelete: json['softDelete'] == true,
        origin: json['origin'] == DVStudioModelOrigin.studio.name
            ? DVStudioModelOrigin.studio
            : DVStudioModelOrigin.code,
        fields: <DVStudioField>[
          for (final Object? field in (json['fields'] as List?) ?? const <Object?>[])
            DVStudioField.fromJson((field! as Map).cast<String, Object?>()),
        ],
        indexes: <DVStudioIndexSpec>[
          for (final Object? index in (json['indexes'] as List?) ?? const <Object?>[])
            if (index is Map) DVStudioIndexSpec.fromJson(index),
        ],
        access: json['access'] is Map
            ? DVModelAccess.fromJson(json['access']! as Map)
            : null,
      );

  /// Whether the model declared `@DVModel(workflow: true)`: its records are
  /// drafted, reviewed, scheduled and published through the workflow, and
  /// never saved straight to its table.
  final bool workflow;

  /// Where the model is defined: in code, or designed in Studio.
  final DVStudioModelOrigin origin;

  /// Whether deleting a record marks it rather than removing it.
  final bool softDelete;

  /// The indexes the model asks its database for.
  final List<DVStudioIndexSpec> indexes;

  /// Who may do what through the model's data API, or null for a model
  /// whose policies are written in code.
  final DVModelAccess? access;

  /// Whether Studio designs this model, rather than showing one written in
  /// code.
  bool get designed => origin == DVStudioModelOrigin.studio;

  /// The model as its designer sends it back: key, fields with their rules,
  /// indexes and access.
  Map<String, Object?> get definition => <String, Object?>{
        'key': key,
        'fields': <Object?>[
          for (final DVStudioField field in fields) field.spec.toJson(),
        ],
        'versioned': versioned,
        'softDelete': softDelete,
        if (indexes.isNotEmpty)
          'indexes': <Object?>[
            for (final DVStudioIndexSpec index in indexes) index.toJson(),
          ],
        if (access != null) 'access': access!.toJson(),
      };

  /// The name the backend addresses the model by: `notes.Memo` for a
  /// mounted module's.
  final String model;

  /// The mounted module the model belongs to, or null.
  final String? module;
  final String key;
  final List<DVStudioField> fields;
  final bool versioned;

  /// The field that says where a record is in a review, what it holds while
  /// it waits and the one-click actions (`@DVModel.statusField`), or null.
  final DVStudioStatusSpec? status;

  /// The filter that lists this model's waiting records, or null.
  String? get waitingFilter {
    final DVStudioStatusSpec? spec = status;
    return spec == null ? null : '${spec.field}:${spec.waiting}';
  }

  /// The field the backend says a record is called by, if it said one.
  final String? _titleField;

  /// The field a record of this model is called by where Studio lists or
  /// picks one: the model's own `@DVModel.pageTitle()` (or the field its
  /// page takes its title from), or else its first text field that is not
  /// the key and not private. Null when it has none, and the key stands in.
  String? get titleField {
    final String? named = _titleField;
    if (named != null &&
        fields.any((DVStudioField f) => f.name == named && !f.sensitive)) {
      return named;
    }
    for (final DVStudioField field in fields) {
      if (!field.sensitive &&
          field.name != key &&
          field.baseType == 'String' &&
          field.options == null &&
          // Another record's id names that record, not this one.
          field.relation == null) {
        return field.name;
      }
    }
    return null;
  }

  /// What [record] is called: its [titleField], or its key when that is
  /// empty or the model has no title.
  String titleOf(DVStudioRecordData record) {
    final String? field = titleField;
    final Object? value = field == null ? null : record.values[field];
    final String title = value == null ? '' : '$value'.trim();
    return title.isEmpty ? record.key : title;
  }

  /// The fields Studio shows: every one that is not sensitive.
  List<DVStudioField> get visibleFields => <DVStudioField>[
        for (final DVStudioField field in fields)
          if (!field.sensitive) field,
      ];

  /// The number the records are ordered by (`@DVModel.sortOrder()`), or
  /// null when their order is not a person's to set.
  DVStudioField? get sortField => visibleFields
      .where((DVStudioField field) =>
          field.spec.sortOrder && field.baseType == 'int')
      .firstOrNull;

  /// The fields a record's form has a control for: the visible ones, and
  /// each sensitive one that can be written without being read.
  List<DVStudioField> get formFields => <DVStudioField>[
        for (final DVStudioField field in fields)
          if (!field.sensitive || field.writeOnly) field,
      ];
}

/// One stored record, at the version it was read.
class DVStudioRecordData {
  const DVStudioRecordData({
    required this.key,
    required this.version,
    required this.values,
  });

  factory DVStudioRecordData.fromJson(Map<String, Object?> json) =>
      DVStudioRecordData(
        key: '${json['key']}',
        version: (json['version'] as num?)?.toInt() ?? 0,
        values: ((json['values'] as Map?) ?? const <String, Object?>{})
            .cast<String, Object?>(),
      );

  final String key;
  final int version;
  final Map<String, Object?> values;
}

/// How a person is looking at a data model's records: the shared table's
/// [DVDataView], kept in the address after `<mount>/models/<Model>`.
typedef DVStudioRecordList = DVDataView;

/// One page of a data model's records, and how many match in all.
class DVStudioRecordPage {
  const DVStudioRecordPage({
    required this.records,
    required this.total,
    required this.offset,
  });

  final List<DVStudioRecordData> records;
  final int total;
  final int offset;
}

/// One action of a record's workflow, and the workflow's reason when it is
/// not allowed now.
typedef DVStudioWorkflowAction = ({bool allowed, String? reason});

/// A record of a `@DVModel(workflow: true)` model, as its workflow has it:
/// where it is, its versions newest first, every state change, and what the
/// signed-in person may do next.
class DVStudioWorkflowRecord {
  const DVStudioWorkflowRecord({
    required this.key,
    required this.state,
    required this.live,
    required this.values,
    this.versions = const <Map<String, Object?>>[],
    this.history = const <Map<String, Object?>>[],
    this.actions = const <String, DVStudioWorkflowAction>{},
    this.people = const <String, String>{},
    this.diff = const <Map<String, Object?>>[],
    this.diffAgainst = 'published',
    this.note,
    this.reviewers = const <({String id, String? email})>[],
    this.preview,
  });

  factory DVStudioWorkflowRecord.fromJson(Map<String, Object?> json) =>
      DVStudioWorkflowRecord(
        key: '${json['key']}',
        state: '${json['state'] ?? 'draft'}',
        live: json['live'] == true,
        values: ((json['values'] as Map?) ?? const <String, Object?>{})
            .cast<String, Object?>(),
        versions: <Map<String, Object?>>[
          for (final Object? v in (json['versions'] as List?) ?? const <Object?>[])
            if (v is Map) v.cast<String, Object?>(),
        ],
        history: <Map<String, Object?>>[
          for (final Object? h in (json['history'] as List?) ?? const <Object?>[])
            if (h is Map) h.cast<String, Object?>(),
        ],
        people: <String, String>{
          for (final MapEntry<Object?, Object?> entry
              in ((json['people'] as Map?) ?? const <Object?, Object?>{}).entries)
            '${entry.key}': '${entry.value}',
        },
        actions: <String, DVStudioWorkflowAction>{
          for (final MapEntry<Object?, Object?> entry
              in ((json['actions'] as Map?) ?? const <Object?, Object?>{})
                  .entries)
            if (entry.value is Map)
              '${entry.key}': (
                allowed: (entry.value! as Map)['allowed'] == true,
                reason: (entry.value! as Map)['reason'] as String?,
              ),
        },
        diff: <Map<String, Object?>>[
          for (final Object? change in (json['diff'] as List?) ?? const <Object?>[])
            if (change is Map) change.cast<String, Object?>(),
        ],
        diffAgainst: '${json['diffAgainst'] ?? 'published'}',
        note: json['note'] is Map
            ? (json['note']! as Map).cast<String, Object?>()
            : null,
        reviewers: <({String id, String? email})>[
          for (final Object? reviewer in (json['reviewers'] as List?) ?? const <Object?>[])
            if (reviewer is Map)
              (id: '${reviewer['id']}', email: reviewer['email'] as String?),
        ],
        preview: json['preview'] is Map
            ? '${(json['preview']! as Map)['url']}'
            : null,
      );

  final String key;

  /// `draft`, `review`, `approved`, `scheduled`, `published`, `withdrawn`,
  /// or `live` for a record published before its model had the workflow.
  final String state;

  /// Whether the model's table holds the record: whether it is published.
  final bool live;

  /// The open version's values, else the published ones.
  final Map<String, Object?> values;
  final List<Map<String, Object?>> versions;
  final List<Map<String, Object?>> history;
  final Map<String, DVStudioWorkflowAction> actions;

  /// The address of each account id the history names, where the server
  /// knows it.
  final Map<String, String> people;

  /// The fields the open version changes from the published record:
  /// `field`, `before`, `after`. Empty when nothing is open.
  final List<Map<String, Object?>> diff;

  /// `published`, or `nothing` for a record nobody published yet.
  final String diffAgainst;

  /// What a reviewer said when they sent the version back: `text`, `by`,
  /// `byName`. Null when nobody did.
  final Map<String, Object?>? note;

  /// Who on the Studio team a review can be asked of.
  final List<({String id, String? email})> reviewers;

  /// The preview link the last Preview issued, when this answers one.
  final String? preview;

  /// [id] as a person reads it: their address, else the id.
  String nameOf(Object? id) => people['$id'] ?? '$id';

  /// The record as the Data screen's table lists it.
  DVStudioRecordData get record =>
      DVStudioRecordData(key: key, version: 0, values: values);
}

/// A workflow state, in the words Studio shows it in.
String dvStudioWorkflowStateLabel(String state) => switch (state) {
      'draft' => 'Draft',
      'review' => 'In review',
      'approved' => 'Approved',
      'scheduled' => 'Scheduled',
      'published' => 'Published',
      'superseded' => 'Replaced',
      'withdrawn' => 'Withdrawn',
      'live' => 'Live',
      _ => state,
    };

/// Studio's calls to the backend it is served by.
class DVStudioClient {
  const DVStudioClient(this.transport);

  final DVStudioTransport transport;

  /// The signed-in account, `{userId, email}`.
  Future<Map<String, Object?>> me() async => _map(await _send('GET', 'api/me'));

  /// Ends this session on the server and clears its cookie.
  Future<void> signOut() async {
    await transport('POST', 'api/auth/sign-out');
  }

  /// Whether this caller has a granted session to open Studio.
  Future<bool> access() async {
    try {
      final DVStudioReply reply = await transport('GET', 'api/access');
      final Object? body = reply.body;
      return reply.status == 200 && body is Map && body['granted'] == true;
    } on Object {
      return false;
    }
  }

  Future<Object?> _send(String method, String path, {Object? body}) async {
    final DVStudioReply reply = await transport(method, path, body: body);
    if (reply.status >= 200 && reply.status < 300) return reply.body;
    final Object? json = reply.body;
    final Map<Object?, Object?> error =
        json is Map ? json : const <Object?, Object?>{};
    String message =
        '${error['message'] ?? 'The server answered ${reply.status}.'}';
    if (_isMarkupOrDump(message)) {
      message = 'The server answered ${reply.status}.';
    }
    if (error['error'] == 'changed_in_code') {
      final Object? inCode = error['inCode'];
      throw DVStudioChangedInCode(
        '${error['path'] ?? ''}',
        inCode is Map
            ? DVPageDocument.fromJson(inCode.cast<String, Object?>())
            : null,
        message,
      );
    }
    throw DVStudioRemoteError(
      reply.status,
      '${error['error'] ?? 'http_${reply.status}'}',
      message,
      fields: <String, String>{
        if (error['fields'] case final Map<Object?, Object?> fields)
          for (final MapEntry<Object?, Object?> field in fields.entries)
            '${field.key}': '${field.value}',
      },
    );
  }

  static bool _isMarkupOrDump(String text) {
    final String trimmed = text.trim();
    return trimmed.startsWith('<') ||
        trimmed.contains('<!DOCTYPE') ||
        trimmed.contains('<!doctype') ||
        trimmed.contains('<html') ||
        trimmed.contains('<body') ||
        trimmed.length > 200;
  }

  Map<String, Object?> _map(Object? json) =>
      json is Map ? json.cast<String, Object?>() : const <String, Object?>{};

  List<Map<String, Object?>> _list(Object? json, String key) =>
      <Map<String, Object?>>[
        for (final Object? item in (_map(json)[key] as List?) ?? const <Object?>[])
          if (item is Map) item.cast<String, Object?>(),
      ];

  static String _segment(String value) => Uri.encodeComponent(value);

  Future<List<DVStudioModel>> models() async =>
      (await modelCatalog()).models;

  /// Every data model, and whether one designed here can also be written to
  /// the project's source -- true only on a development server.
  Future<({List<DVStudioModel> models, bool sourceWritable})>
      modelCatalog() async {
    final Map<String, Object?> body = _map(await _send('GET', 'api/models'));
    return (
      models: <DVStudioModel>[
        for (final Map<String, Object?> model in _list(body, 'models'))
          DVStudioModel.fromJson(model),
      ],
      sourceWritable: body['sourceWritable'] == true,
    );
  }

  /// Stores [definition] as the model [name], designed in Studio: its key,
  /// fields and their rules, indexes and access. Answers the model as it
  /// was stored.
  Future<DVStudioModel> saveModel(
    String name,
    Map<String, Object?> definition,
  ) async =>
      DVStudioModel.fromJson(_map(await _send(
        'PUT',
        'api/models/${_segment(name)}',
        body: <String, Object?>{'definition': definition},
      )));

  /// Removes the model [name] designed in Studio. Its records are kept.
  Future<void> deleteModel(String name) =>
      _send('DELETE', 'api/models/${_segment(name)}');

  /// Writes the model [name] to the project's source, and answers the file.
  Future<String> writeModelSource(String name) async => '${_map(await _send(
        'POST',
        'api/models/${_segment(name)}/source',
      ))['source']}';

  /// Every route the site answers, compiled and stored, each marked.
  Future<List<DVStudioSitePage>> site() async => <DVStudioSitePage>[
        for (final Map<String, Object?> page
            in _list(await _send('GET', 'api/site'), 'pages'))
          DVStudioSitePage.fromJson(page),
      ];

  /// The structure the build captured for the compiled page at [route], or
  /// null when it captured none.
  Future<Object?> structure(String route) async {
    try {
      return _map(await _send(
        'GET',
        'api/site/structure?route=${Uri.encodeQueryComponent(route)}',
      ))['structure'];
    } on DVStudioRemoteError catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  Future<List<DVStudioRecordData>> records(String model) async =>
      <DVStudioRecordData>[
        for (final Map<String, Object?> record in _list(
            await _send('GET', 'api/models/${_segment(model)}/records'),
            'records'))
          DVStudioRecordData.fromJson(record),
      ];

  /// One page of [model]'s records as [list] asks for it: searched,
  /// filtered and sorted by the server, with how many match in all.
  Future<DVStudioRecordPage> recordPage(
      String model, DVStudioRecordList list) async {
    final Map<String, Object?> body = _map(await _send(
      'GET',
      'api/models/${_segment(model)}/records?${list.serverQuery}',
    ));
    final List<DVStudioRecordData> records = <DVStudioRecordData>[
      for (final Map<String, Object?> record in _list(body, 'records'))
        DVStudioRecordData.fromJson(record),
    ];
    return DVStudioRecordPage(
      records: records,
      total: (body['total'] as num?)?.toInt() ?? records.length,
      offset: (body['offset'] as num?)?.toInt() ?? list.offset,
    );
  }

  /// Deletes [chosen] at the versions they were read, in one request. Answers
  /// the keys deleted and, for each one that was not, why.
  Future<({List<String> deleted, Map<String, String> failed})> deleteRecords(
      String model, List<DVStudioRecordData> chosen) async {
    final Map<String, Object?> body = _map(await _send(
      'POST',
      'api/models/${_segment(model)}/records/delete',
      body: <String, Object?>{
        'records': <Object?>[
          for (final DVStudioRecordData record in chosen)
            <String, Object?>{'key': record.key, 'version': record.version},
        ],
      },
    ));
    return (
      deleted: <String>[
        for (final Object? key in (body['deleted'] as List?) ?? const <Object?>[])
          '$key',
      ],
      failed: <String, String>{
        for (final MapEntry<Object?, Object?> entry
            in ((body['failed'] as Map?) ?? const <Object?, Object?>{}).entries)
          '${entry.key}': '${entry.value}',
      },
    );
  }

  /// Sets [values] on every record in [chosen], each at the version it was
  /// read. Answers the keys written and, for each one that was not, why.
  Future<({List<String> updated, Map<String, String> failed})> updateRecords(
      String model,
      List<DVStudioRecordData> chosen,
      Map<String, Object?> values) async {
    final Map<String, Object?> body = _map(await _send(
      'POST',
      'api/models/${_segment(model)}/records/update',
      body: <String, Object?>{
        'records': <Object?>[
          for (final DVStudioRecordData record in chosen)
            <String, Object?>{'key': record.key, 'version': record.version},
        ],
        'values': values,
      },
    ));
    return (
      updated: <String>[
        for (final Object? key in (body['updated'] as List?) ?? const <Object?>[])
          '$key',
      ],
      failed: <String, String>{
        for (final MapEntry<Object?, Object?> entry
            in ((body['failed'] as Map?) ?? const <Object?, Object?>{}).entries)
          '${entry.key}': '${entry.value}',
      },
    );
  }

  /// [model]'s records as a CSV file: the list [view] names across every
  /// page, or only [keys] when some are given.
  Future<String> exportRecords(String model, DVDataView view,
      {List<String> keys = const <String>[]}) async {
    final String query = Uri(queryParameters: <String, Object>{
      if (view.search.trim().isNotEmpty) 'q': view.search.trim(),
      if (view.filters.isNotEmpty) 'filter': view.filters,
      if (view.sort != null) 'sort': view.sort!,
      if (view.sort != null) 'order': view.descending ? 'desc' : 'asc',
      if (keys.isNotEmpty) 'key': keys,
    }).query;
    final DVStudioReply reply = await transport(
      'GET',
      'api/models/${_segment(model)}/records/export${query.isEmpty ? '' : '?$query'}',
    );
    if (reply.status >= 400) {
      throw DVStudioRemoteError(
          reply.status, 'export_failed', 'The records could not be downloaded.');
    }
    final Object? body = reply.body;
    return body is String ? body : '${body ?? ''}';
  }

  /// What the signed-in person kept under [name], or null.
  Future<Map<String, Object?>?> preference(String name) async {
    final Object? value = _map(
        await _send('GET', 'api/preferences/${_preferenceSegment(name)}'))['value'];
    return value is Map ? value.cast<String, Object?>() : null;
  }

  /// Keeps [value] under [name] for the signed-in person.
  Future<void> savePreference(String name, Map<String, Object?> value) =>
      _send('PUT', 'api/preferences/${_preferenceSegment(name)}',
          body: <String, Object?>{'value': value});

  /// The record [key] of [model], or null when there is none.
  Future<DVStudioRecordData?> record(String model, String key) async {
    try {
      return DVStudioRecordData.fromJson(_map(await _send(
        'GET',
        'api/models/${_segment(model)}/records/${_segment(key)}',
      )));
    } on DVStudioRemoteError catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  Future<DVStudioRecordData> create(
          String model, Map<String, Object?> values) async =>
      DVStudioRecordData.fromJson(_map(await _send(
        'POST',
        'api/models/${_segment(model)}/records',
        body: <String, Object?>{'values': values},
      )));

  /// Stores [values] over [read], refused when the record has moved since.
  Future<DVStudioRecordData> update(String model, DVStudioRecordData read,
          Map<String, Object?> values) async =>
      DVStudioRecordData.fromJson(_map(await _send(
        'PUT',
        'api/models/${_segment(model)}/records/${_segment(read.key)}',
        body: <String, Object?>{'version': read.version, 'values': values},
      )));

  Future<void> delete(String model, DVStudioRecordData read) => _send(
        'DELETE',
        'api/models/${_segment(model)}/records/${_segment(read.key)}'
            '?version=${read.version}',
      );

  /// Every record of a `workflow: true` [model] the workflow knows of,
  /// drafts nobody published included, with each one's state.
  Future<List<DVStudioWorkflowRecord>> workflowRecords(String model) async =>
      <DVStudioWorkflowRecord>[
        for (final Map<String, Object?> document in _list(
            await _send('GET', 'api/models/${_segment(model)}/workflow'),
            'documents'))
          DVStudioWorkflowRecord.fromJson(document),
      ];

  /// One record's workflow: state, versions, history and allowed actions.
  Future<DVStudioWorkflowRecord> workflowRecord(String model, String key) async =>
      DVStudioWorkflowRecord.fromJson(_map(await _send('GET',
          'api/models/${_segment(model)}/workflow/${_segment(key)}')));

  /// Takes [action] -- `draft`, `submit`, `approve`, `schedule`, `publish`,
  /// `withdraw` -- on the record [key], or opens a new record's first draft
  /// when [key] is null. The workflow decides; its refusal is thrown.
  Future<DVStudioWorkflowRecord> workflowAct(
    String model,
    String? key,
    String action, {
    Map<String, Object?>? values,
    DateTime? at,
    String? reviewer,
    String? note,
  }) async =>
      DVStudioWorkflowRecord.fromJson(_map(await _send(
        'POST',
        key == null
            ? 'api/models/${_segment(model)}/workflow'
            : 'api/models/${_segment(model)}/workflow/${_segment(key)}',
        body: <String, Object?>{
          'action': action,
          'values': ?values,
          'at': ?at?.toUtc().toIso8601String(),
          'reviewer': ?reviewer,
          'note': ?note,
        },
      )));

  Future<List<DVPageDocument>> pages() async => <DVPageDocument>[
        for (final Map<String, Object?> page
            in _list(await _send('GET', 'api/pages'), 'pages'))
          if (page['document'] is Map)
            DVPageDocument.fromJson(
                (page['document']! as Map).cast<String, Object?>()),
      ];

  /// Saves [document]. On a development server, where the page is also a
  /// file of the project, a file changed in code since Studio last saved it
  /// is not written over: [DVStudioChangedInCode], unless [force].
  Future<void> savePage(DVPageDocument document, {bool force = false}) => _send(
        'PUT',
        'api/pages',
        body: <String, Object?>{
          'document': document.toJson(),
          if (force) 'force': true,
        },
      );

  Future<void> deletePage(String route) =>
      _send('DELETE', 'api/pages?route=${Uri.encodeQueryComponent(route)}');

  /// Every function built in Studio, as `{name, document}`.
  Future<List<Map<String, Object?>>> functions() async =>
      _list(await _send('GET', 'api/functions'), 'functions');

  Future<void> saveFunction(Map<String, Object?> document) => _send(
        'PUT',
        'api/functions',
        body: <String, Object?>{'document': document},
      );

  Future<void> deleteFunction(String name) => _send(
      'DELETE', 'api/functions?name=${Uri.encodeQueryComponent(name)}');

  /// The data API opened to other sites and apps: whether the project turned it on, every data model's
  /// setting and its keys (never a key's secret).
  Future<Map<String, Object?>> dataApi() async =>
      _map(await _send('GET', 'api/data-api'));

  /// Opens or closes [model] to other sites and apps.
  Future<Map<String, Object?>> saveDataApiModel(
    String model, {
    required bool enabled,
    bool public = false,
    bool writes = false,
  }) async =>
      _map(await _send(
        'PUT',
        'api/data-api/models/${Uri.encodeComponent(model)}',
        body: <String, Object?>{
          'enabled': enabled,
          'public': public,
          'writes': writes,
        },
      ));

  /// Makes a data API key and answers it with its secret, which is shown
  /// this once. No [models] covers every opened model; [ratePlan] is one of
  /// the platform API's rate plans; with [expiresInDays] the key stops
  /// working by itself that many days from now.
  Future<Map<String, Object?>> createDataApiKey({
    required String name,
    required bool write,
    List<String> models = const <String>[],
    String? ratePlan,
    int? expiresInDays,
  }) async =>
      _map(await _send('POST', 'api/data-api/keys', body: <String, Object?>{
        'name': name,
        'access': write ? 'write' : 'read',
        'models': models,
        'ratePlan': ?ratePlan,
        'expiresInDays': ?expiresInDays,
      }));

  /// The spam protection every form has: what Studio saved (`saved`, null
  /// when pubspec.yaml applies), the project's, and what is in place.
  Future<Map<String, Object?>> formsSettings() async =>
      _map(await _send('GET', 'api/forms'));

  /// Puts [settings], shaped as `dartvel.forms`, in place of the project's.
  Future<void> saveFormsSettings(Map<String, Object?> settings) =>
      _send('PUT', 'api/forms', body: settings);

  /// Puts the project's `dartvel.forms` back.
  Future<void> removeFormsSettings() => _send('DELETE', 'api/forms');

  /// Takes data API key [id] back. Its next request is refused.
  Future<void> revokeDataApiKey(String id) =>
      _send('DELETE', 'api/data-api/keys/${Uri.encodeComponent(id)}');

  Future<List<Map<String, Object?>>> grants() async =>
      _list(await _send('GET', 'api/grants'), 'grants');

  /// Lets [account], an address or an account id, open Studio.
  Future<void> grant(String account) =>
      _send('POST', 'api/grants', body: <String, Object?>{'account': account});

  /// Takes [userId]'s grant on [tenant] away. The server refuses the
  /// caller's own grant and the last one on a tenant with a 409 unless
  /// [confirm] says the person meant it.
  Future<void> revoke(String userId,
          {required String tenant, bool confirm = false}) =>
      _send(
        'DELETE',
        'api/grants?userId=${Uri.encodeQueryComponent(userId)}'
            '&tenant=${Uri.encodeQueryComponent(tenant)}'
            '${confirm ? '&confirm=true' : ''}',
      );

  /// Every queue the build declares, with its pending jobs and dead letters.
  Future<List<Map<String, Object?>>> queues() async =>
      _list(await _send('GET', 'api/queues'), 'queues');

  /// Puts a dead-lettered job back on its queue.
  Future<void> retryJob(String id) =>
      _send('POST', 'api/queues/jobs/${_segment(id)}/retry');

  /// Drops a dead-lettered job for good.
  Future<void> discardJob(String id) =>
      _send('POST', 'api/queues/jobs/${_segment(id)}/discard');

  /// The interaction counts of the last [days] days: totals, each day, the
  /// top pages and clicks, the referrers and the named events.
  /// A page of the Activity log, newest first, as [query] filters it
  /// (`who`, `kind`, `object`, `from`, `to`, `q`, `page`).
  Future<Map<String, Object?>> activity({
    Map<String, String> query = const <String, String>{},
  }) async =>
      _map(await _send(
          'GET',
          query.isEmpty
              ? 'api/activity'
              : 'api/activity?${Uri(queryParameters: query).query}'));

  /// One Activity entry.
  Future<Map<String, Object?>> activityEntry(String id) async =>
      _map(await _send('GET', 'api/activity/${_segment(id)}'));

  /// Keeps Activity entries for [days] days; the owner's to change. Answers
  /// the days now kept.
  Future<int> saveActivityRetention(int days) async =>
      ((_map(await _send('PUT', 'api/activity/settings',
                  body: <String, Object?>{'retentionDays': days}))['retentionDays'])
              as num?)
          ?.toInt() ??
      days;

  Future<Map<String, Object?>> analytics({int days = 30}) async {
    final Object? body = await _send('GET', 'api/analytics?days=$days');
    return body is Map ? body.cast<String, Object?>() : const <String, Object?>{};
  }

  /// Every cache tag, with the keys under it.
  Future<List<Map<String, Object?>>> cacheTags() async =>
      _list(await _send('GET', 'api/cache/tags'), 'tags');

  /// Drops every key under [tag], and returns the keys dropped.
  Future<List<String>> revalidateTag(String tag) async => <String>[
        for (final Object? key in (_map(await _send(
                    'POST', 'api/cache/tags/${_segment(tag)}/revalidate'))[
                'dropped'] as List?) ??
            const <Object?>[])
          '$key',
      ];

  /// What the in-memory mail and notification providers kept, newest first:
  /// `mail` and `notifications`, each with `kept` and `sent`.
  Future<Map<String, Object?>> outbox() async => _map(await _send('GET', 'api/outbox'));

  /// Who holds which entitlement under the local billing provider, and the
  /// events the local analytics providers recorded: `billing` and `events`.
  Future<Map<String, Object?>> entitlements() async =>
      _map(await _send('GET', 'api/entitlements'));

  /// Every registered policy, and the data models that sync: `policies`,
  /// `synced` and `decodable`.
  Future<Map<String, Object?>> policies() async =>
      _map(await _send('GET', 'api/policies'));

  /// The Backups screen: the backups this server keeps, the schedule, the
  /// last clean restore, and a restore waiting for the next start.
  Future<Map<String, Object?>> backups() async =>
      _map(await _send('GET', 'api/backups'));

  /// Takes a backup now, checks it restores, and returns its id.
  Future<String> backUpNow() async =>
      '${_map(await _send('POST', 'api/backups'))['id']}';

  /// Checks every byte of backup [id] and restores it into a throwaway copy.
  Future<({bool ok, List<String> problems})> verifyBackup(String id) async {
    final Map<String, Object?> body =
        _map(await _send('POST', 'api/backups/${_segment(id)}/verify'));
    return (
      ok: body['ok'] == true,
      problems: <String>[
        for (final Object? p in (body['problems'] as List?) ?? const <Object?>[]) '$p',
      ],
    );
  }

  /// Stages backup [id] to be put back when the server next starts.
  Future<Map<String, Object?>> restoreBackup(String id) async =>
      _map(await _send('POST', 'api/backups/${_segment(id)}/restore'));

  /// Saves the schedule and how many backups are kept.
  Future<Map<String, Object?>> saveBackupSettings(Map<String, Object?> settings) async =>
      _map(await _send('PUT', 'api/backups/settings', body: settings));

  /// Restarts a supervised server, which switches a staged restore in.
  Future<void> restartServer() => _send('POST', 'api/backups/restart');

  /// The project graph the build wrote beside Studio: models, routes,
  /// functions and jobs, with the file each is declared in.
  Future<Map<String, Object?>> manifest() async =>
      _map(await _send('GET', 'api/graph'));

  /// Every module the running server holds, with its state and settings,
  /// and whether this caller may change them.
  Future<({List<DVStudioModuleState> modules, bool canEdit})>
      moduleStates() async {
    final Map<String, Object?> body =
        _map(await _send('GET', 'api/modules/state'));
    return (
      modules: <DVStudioModuleState>[
        for (final Map<String, Object?> module in _list(body, 'modules'))
          DVStudioModuleState.fromJson(module),
      ],
      canEdit: body['canEdit'] == true,
    );
  }

  /// Switches the module [id] on. A refusal is a [DVStudioRemoteError]
  /// carrying the registry's reason.
  Future<DVStudioModuleState> enableModule(String id) =>
      _moduleAction(id, 'enable');

  /// Switches the module [id] off; its data stays.
  Future<DVStudioModuleState> disableModule(String id) =>
      _moduleAction(id, 'disable');

  /// Removes the module [id] and deletes the data it owns.
  Future<DVStudioModuleState> uninstallModule(String id) =>
      _moduleAction(id, 'uninstall');

  /// Saves [values] as the settings of the module [id].
  Future<DVStudioModuleState> saveModuleSettings(
    String id,
    Map<String, Object?> values,
  ) async =>
      DVStudioModuleState.fromJson(_map(_map(await _send(
        'PUT',
        'api/modules/${_segment(id)}/settings',
        body: values,
      ))['module']));

  Future<DVStudioModuleState> _moduleAction(String id, String action) async =>
      DVStudioModuleState.fromJson(_map(_map(await _send(
        'POST',
        'api/modules/${_segment(id)}/$action',
      ))['module']));

  /// The redirects kept in Studio and the ones from the project's settings
  /// (`dartvel.redirects`), as `{redirects, fromSettings}`.
  Future<Map<String, Object?>> redirects() async =>
      _map(await _send('GET', 'api/redirects'));

  /// Adds a redirect. Answers `{redirect, warnings}`; a refusal (a loop,
  /// Studio's own address) is a [DVStudioRemoteError] with the reason.
  Future<Map<String, Object?>> addRedirect(Map<String, Object?> redirect) async =>
      _map(await _send('POST', 'api/redirects', body: redirect));

  /// Changes the redirect stored for [from].
  Future<Map<String, Object?>> updateRedirect(
          String from, Map<String, Object?> redirect) async =>
      _map(await _send('PUT', 'api/redirects/${_segment(from)}', body: redirect));

  /// Removes the redirect stored for [from].
  Future<Map<String, Object?>> deleteRedirect(String from) async =>
      _map(await _send('DELETE', 'api/redirects/${_segment(from)}'));

  /// Where [path] ends up through every redirect, as
  /// `{start, end, hops, loop, gone, leavesSite, path}`.
  Future<Map<String, Object?>> traceRedirect(String path) async => _map(
      await _send('GET', 'api/redirects/test?path=${Uri.encodeQueryComponent(path)}'));

  /// The stored redirects as CSV.
  Future<String> redirectsCsv() async =>
      '${_map(await _send('GET', 'api/redirects/csv'))['csv'] ?? ''}';

  /// Saves every line of [csv]; answers `{saved, refused, warnings}`.
  Future<Map<String, Object?>> importRedirects(String csv) async => _map(
      await _send('POST', 'api/redirects/import', body: <String, Object?>{'csv': csv}));
}

/// A page store kept on the server Studio is served by.
///
/// Saving is still publishing: the document is written to the server's
/// `dartvel_pages`, the table the local [DVPageStore] reads.
class DVStudioRemotePageStore extends DVPageStore {
  const DVStudioRemotePageStore(this.client);

  final DVStudioClient client;

  @override
  Future<void> save(DVPageDocument document) => client.savePage(document);

  /// Saves [document] over a version code changed, which [save] refuses.
  Future<void> saveOverCode(DVPageDocument document) =>
      client.savePage(document, force: true);

  @override
  Future<DVPageDocument?> load(String route) async {
    for (final DVPageDocument document in await client.pages()) {
      if (document.route == route) return document;
    }
    return null;
  }

  @override
  Future<List<String>> routes() async => <String>[
        for (final DVPageDocument document in await client.pages())
          document.route,
      ]..sort();

  @override
  Future<void> delete(String route) => client.deletePage(route);
}

/// The whole of Studio, as a web-server binary serves it.
class DVStudioApp extends StatefulWidget {
  const DVStudioApp({
    super.key,
    required this.client,
    this.title = 'Studio',
    this.mount,
    this.screen,
    this.object,
    this.query = const <String, List<String>>{},
    this.location,
    this.open,
    this.openInNewTab,
    this.onSelect,
  });

  final DVStudioClient client;
  final String title;

  /// The mount Studio is served at, `/__studio`, with no trailing slash.
  ///
  /// The address alone no longer says where the mount ends: `<mount>` and
  /// `<mount>/<screen>` and `<mount>/<screen>/<object>` are all Studio,
  /// and only the route knows which part of the path the mount is. Worked
  /// out from the address when the caller does not say, which is what a
  /// build served on its own under a directory has to do.
  final String? mount;

  /// The screen the address names. Null for a caller that keeps the
  /// selection in the app rather than in the address.
  final String? screen;

  /// What the address names inside [screen]: a page's route, a model's name,
  /// a function's.
  final String? object;

  /// The rest of the address, after `?`: how a list of records is searched,
  /// filtered, sorted and paged, for the screen that shows one.
  final Map<String, List<String>> query;

  /// The address the app was opened at; the browser's by default. At
  /// `<mount>/login` the app is Studio's sign-in.
  final Uri? location;

  /// Loads a path from the server as a page; a full navigation by default.
  final void Function(String path)? open;

  /// Opens [url] in a new tab, keeping Studio where it is: a record's
  /// preview. The browser's by default.
  final void Function(String url)? openInNewTab;

  /// Called when the person chooses another screen or another object, so
  /// that the address can follow them.
  final void Function(String screen, String? object)? onSelect;

  @override
  State<DVStudioApp> createState() => _DVStudioAppState();
}

class _DVStudioAppState extends State<DVStudioApp> {
  Uri get _here => widget.location ?? Uri.base;

  bool get _signingIn =>
      _here.path.endsWith('/login') || _here.path.endsWith('/login/');

  /// The first-run setup, at `<mount>/setup`: the server serves it only while
  /// the setup is pending, and it carries no data, so it needs no session.
  bool get _settingUp =>
      _here.path.endsWith('/setup') || _here.path.endsWith('/setup/');

  /// The mount: the route's, or worked out from the address of its sign-in,
  /// its setup or a page, which is what a build served on its own has.
  /// `/__studio/login` and `/__studio/setup` are both `/__studio`.
  String get _mount => widget.mount ?? _mountFromAddress(_here.path);

  static String _mountFromAddress(String path) {
    for (final String page in const <String>[
      '/login',
      '/login/',
      '/setup',
      '/setup/',
    ]) {
      if (path.endsWith(page)) {
        return path.substring(0, path.length - page.length);
      }
    }
    if (path.endsWith('/index.html')) {
      return path.substring(0, path.length - '/index.html'.length);
    }
    if (path.endsWith('/index.html/')) {
      return path.substring(0, path.length - '/index.html/'.length);
    }
    if (path.endsWith('/')) {
      return path.substring(0, path.length - 1);
    }
    return path;
  }

  bool? _granted;

  @override
  void initState() {
    super.initState();
    if (_signingIn || _settingUp) {
      _granted = false;
    } else {
      _checkSession();
    }
  }

  @override
  void didUpdateWidget(DVStudioApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client ||
        oldWidget.location != widget.location) {
      if (_signingIn || _settingUp) {
        _granted = false;
      } else {
        _checkSession();
      }
    }
  }

  Future<void> _checkSession() async {
    final bool granted = await widget.client.access();
    if (mounted) {
      setState(() => _granted = granted);
    }
  }

  @override
  Widget build(BuildContext context) {
    // The application Studio is a route of: its page views and its look,
    // so the canvas draws a page as the site does.
    final DVStudioHost? host = DVStudioHost.maybeOf(context);
    return DVStudioFrame(
      title: widget.title,
      home: _settingUp
          ? DVStudioFirstRunScreen(
              client: widget.client,
              mount: _mount,
              title: widget.title,
              open: widget.open ?? dvOpenUrl,
            )
          : _granted == null
          // The application's splash while the grant is asked, carrying
          // on from the one the route showed while the code loaded.
          ? (host?.splash == null
              ? const Scaffold(
                  backgroundColor: DVStudioStyle.canvas,
                  body: SizedBox.shrink(),
                )
              : DVStudioSplashView(host!.splash!))
          : (_granted == true
              ? DVStudioMediaScope(
                  client: widget.client,
                  child: Material(
                  child: DVStudioScreen(
                    store: DVStudioRemotePageStore(widget.client),
                    site: DVStudioSiteSource(
                      pages: widget.client.site,
                      structure: widget.client.structure,
                      view: host?.view,
                      look: host?.look,
                    ),
                    sections: dvStudioServerSections(
                      widget.client,
                      mount: _mount,
                      open: widget.open ?? dvOpenUrl,
                      openInNewTab: widget.openInNewTab,
                    ),
                    account: DVStudioAccount(
                      client: widget.client,
                      mount: _mount,
                      open: widget.open ?? dvOpenUrl,
                    ),
                    selected: widget.screen,
                    object: widget.object,
                    query: widget.query,
                    onSelect: widget.onSelect,
                  ),
                ),
                )
              : DVStudioSignInScreen(
                  client: widget.client,
                  mount: _mount,
                  from: _here.queryParameters['from'] ??
                      (_signingIn ? null : _here.path),
                  title: widget.title,
                  open: widget.open ?? dvOpenUrl,
                )),
    );
  }
}

/// Who is signed in to Studio, and the control that signs them out: at the
/// foot of Studio's rail, always in sight.
///
/// Signing out ends the session on the server -- not only in this browser --
/// and then loads Studio's sign-in as a page, so nothing of Studio stays on
/// screen for whoever sits down next.
class DVStudioAccount extends StatefulWidget {
  const DVStudioAccount({
    super.key,
    required this.client,
    required this.mount,
    required this.open,
  });

  final DVStudioClient client;

  /// The admin mount, with no trailing slash.
  final String mount;

  /// Loads a path from the server as a page.
  final void Function(String path) open;

  @override
  State<DVStudioAccount> createState() => _DVStudioAccountState();
}

class _DVStudioAccountState extends State<DVStudioAccount> {
  String? _email;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    widget.client.me().then((Map<String, Object?> me) {
      if (!mounted) return;
      final Object? email = me['email'] ?? me['userId'];
      setState(() => _email = email is String ? email : null);
    }, onError: (Object _) {});
  }

  Future<void> _signOut() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    try {
      await widget.client.signOut();
    } on Object {
      // Away to the sign-in regardless: the server refuses Studio to a
      // session it no longer has, and one it still has is asked again there.
    }
    widget.open('${widget.mount}/login');
  }

  @override
  Widget build(BuildContext context) {
    final String who = _email ?? '';
    final String initial = who.isEmpty ? '?' : who.substring(0, 1).toUpperCase();
    return Semantics(
      container: true,
      label: who.isEmpty ? 'Signed in' : 'Signed in as $who',
      child: Container(
        key: const ValueKey<String>('dv-studio-account'),
        width: 72,
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Tooltip(
              message: who.isEmpty ? 'Signed in' : 'Signed in as $who',
              child: Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: DVStudioStyle.accent,
                  shape: BoxShape.circle,
                ),
                child: Text(initial,
                    style: const TextStyle(
                        color: Color(0xFFFFFFFF),
                        fontSize: 12,
                        fontWeight: FontWeight.w600)),
              ),
            ),
            const SizedBox(height: 4),
            if (who.isNotEmpty)
              Text(
                who,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10, color: DVStudioStyle.railInk),
              ),
            const SizedBox(height: 4),
            Semantics(
              button: true,
              label: 'Sign out',
              excludeSemantics: true,
              child: GestureDetector(
                key: const ValueKey<String>('dv-studio-sign-out'),
                behavior: HitTestBehavior.opaque,
                onTap: _leaving ? null : _signOut,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(Icons.logout, size: 18, color: DVStudioStyle.railInk),
                        const SizedBox(height: 2),
                        Text(_leaving ? 'Signing out' : 'Sign out',
                            style: const TextStyle(
                                fontSize: 11, color: DVStudioStyle.railInk)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The functions built in Studio, kept on the server that served it.
///
/// The builder runs in a browser, which has no database of its own, and a
/// function belongs to the project rather than to the browser that built it.
class DVStudioRemoteFunctionStore implements DVFunctionStore {
  const DVStudioRemoteFunctionStore(this.client);

  final DVStudioClient client;

  Future<List<DVWorkflowDocument>> _all() async => <DVWorkflowDocument>[
        for (final Map<String, Object?> row in await client.functions())
          if (row['document'] is Map)
            DVWorkflowDocument.fromJson(
                (row['document']! as Map).cast<String, Object?>()),
      ];

  @override
  Future<List<String>> names({DVWorkflowSide? side}) async => <String>[
        for (final DVWorkflowDocument document in await _all())
          if (side == null || document.side == side) document.name,
      ]..sort();

  @override
  Future<DVWorkflowDocument?> load(String name) async {
    for (final DVWorkflowDocument document in await _all()) {
      if (document.name == name) return document;
    }
    return null;
  }

  @override
  Future<void> save(DVWorkflowDocument document) =>
      client.saveFunction(document.toJson());

  @override
  Future<void> delete(String name) => client.deleteFunction(name);
}

/// The sections Studio has on a server, named for someone who has never
/// written code: the app's data, its site map, its backend logic, background
/// tasks and their queue, the modules it mounts, the cache, and the team who
/// may open Studio.
List<DVStudioSection> dvStudioServerSections(
  DVStudioClient client, {
  String? mount,
  void Function(String path)? open,
  void Function(String url)? openInNewTab,
}) =>
    <DVStudioSection>[
      dvStudioDataSection(client, openInNewTab: openInNewTab),
      dvStudioSiteMapSection(client),
      DVStudioSection.opening(
        id: 'media',
        label: 'Media',
        icon: Icons.photo_library_outlined,
        build: (BuildContext context, DVStudioSelection selection) =>
            DVStudioMediaSection(
          client: client,
          file: selection.object,
          onSelect: (String? key) => selection.select?.call(key),
        ),
      ),
      // The builders, not a list: a page is of little use if a button
      // cannot be made to do anything. A backend function written in code
      // is in the site map's own listing.
      ...dvFunctionStudioSections(
        store: DVStudioRemoteFunctionStore(client),
        written: () async {
          final Map<String, Object?> graph = await client.manifest();
          return <Map<String, Object?>>[
            for (final Object? entry
                in (graph['functions'] as List?) ?? const <Object?>[])
              if (entry is Map) entry.cast<String, Object?>(),
          ];
        },
      ),
      DVStudioSection(
        id: 'analytics',
        label: 'Analytics',
        icon: Icons.insights_outlined,
        build: (BuildContext context) =>
            _DVStudioAnalyticsSection(client: client),
      ),
      DVStudioSection.opening(
        id: 'redirects',
        label: 'Redirects',
        icon: Icons.alt_route_outlined,
        build: (BuildContext context, DVStudioSelection selection) =>
            DVStudioRedirectsSection(
          client: client,
          redirect: selection.object,
          onSelect: (String? from) => selection.select?.call(from),
        ),
      ),
      DVStudioSection.opening(
        id: 'translations',
        label: 'Translations',
        icon: Icons.translate,
        build: (BuildContext context, DVStudioSelection selection) =>
            DVStudioTranslationsSection(
          client: client,
          object: selection.object,
          onSelect: (String? object) => selection.select?.call(object),
        ),
      ),
      DVStudioSection.opening(
        id: 'modules',
        label: 'Modules',
        icon: Icons.extension_outlined,
        build: (BuildContext context, DVStudioSelection selection) =>
            DVStudioModulesSection(
          manifest: client.manifest,
          client: client,
          module: selection.object,
          onSelect: (String id) => selection.select?.call(id),
        ),
      ),
      DVStudioSection.opening(
        id: 'jobs',
        label: 'Tasks',
        icon: Icons.work_history_outlined,
        build: (BuildContext context, DVStudioSelection selection) =>
            _DVStudioManifestSection(
          client: client,
          kind: 'jobs',
          name: 'job',
          title: 'Background tasks',
          columns: const <List<String>>[
            <String>['name', 'Task'],
            <String>['queue', 'Queue'],
            <String>['source', 'File'],
          ],
          object: selection.object,
          onSelect: (String name) => selection.select?.call(name),
        ),
      ),
      DVStudioSection.opening(
        id: 'queues',
        label: 'Queue',
        icon: Icons.inbox_outlined,
        build: (BuildContext context, DVStudioSelection selection) =>
            _DVStudioQueuesSection(
          client: client,
          queue: selection.object,
          onSelect: (String name) => selection.select?.call(name),
        ),
      ),
      DVStudioSection(
        id: 'cache',
        label: 'Cache',
        icon: Icons.bolt_outlined,
        build: (BuildContext context) => _DVStudioCacheSection(client: client),
      ),
      DVStudioSection(
        id: 'outbox',
        label: 'Outbox',
        icon: Icons.outbox_outlined,
        build: (BuildContext context) => _DVStudioOutboxSection(client: client),
      ),
      DVStudioSection(
        id: 'policies',
        label: 'Policies',
        icon: Icons.policy_outlined,
        build: (BuildContext context) =>
            _DVStudioPoliciesSection(client: client),
      ),
      DVStudioSection(
        id: 'entitlements',
        label: 'Entitlements',
        icon: Icons.workspace_premium_outlined,
        build: (BuildContext context) =>
            _DVStudioEntitlementsSection(client: client),
      ),
      DVStudioSection.opening(
        id: 'backups',
        label: 'Backups',
        icon: Icons.backup_outlined,
        build: (BuildContext context, DVStudioSelection selection) =>
            _DVStudioBackupsSection(
          client: client,
          backup: selection.object,
          onSelect: (String id) => selection.select?.call(id),
        ),
      ),
      DVStudioSection.opening(
        id: 'platforms',
        label: 'Platforms',
        icon: Icons.devices_outlined,
        build: (BuildContext context, DVStudioSelection selection) =>
            DVStudioPlatformsSection(
          client: client,
          platform: selection.object,
          onSelect: (String id) => selection.select?.call(id),
        ),
      ),
      DVStudioSection(
        id: 'repository',
        label: 'GitHub',
        icon: Icons.cloud_upload_outlined,
        build: (BuildContext context) =>
            DVStudioRepositorySection(client: client),
      ),
      DVStudioSection(
        id: 'forms',
        label: 'Forms',
        icon: Icons.verified_user_outlined,
        build: (BuildContext context) => _DVStudioFormsSection(client: client),
      ),
      DVStudioSection(
        id: 'api-keys',
        label: 'API',
        icon: Icons.key_outlined,
        build: (BuildContext context) =>
            _DVStudioDataApiSection(client: client),
      ),
      DVStudioSection(
        id: 'access',
        label: 'Team',
        icon: Icons.admin_panel_settings_outlined,
        build: (BuildContext context) => _DVStudioAccessSection(client: client),
      ),
      DVStudioSection.opening(
        id: 'activity',
        label: 'Activity',
        icon: Icons.history,
        build: (BuildContext context, DVStudioSelection selection) =>
            DVStudioActivitySection(
          client: client,
          object: selection.object,
          onSelect: selection.select,
          mount: mount,
          open: open,
        ),
      ),
    ];

/// Data: every data model, compiled or designed in Studio, its records, and
/// the designer that makes and changes one.
DVStudioSection dvStudioDataSection(
  DVStudioClient client, {
  void Function(String url)? openInNewTab,
}) =>
    DVStudioSection.opening(
      id: 'models',
      label: 'Data',
      icon: Icons.table_chart_outlined,
      build: (BuildContext context, DVStudioSelection selection) =>
          DVStudioModelsSection(
        client: client,
        model: selection.object?.split('/').first,
        record: selection.object?.contains('/') == true
            ? selection.object!.substring(selection.object!.indexOf('/') + 1)
            : null,
        list: DVStudioRecordList.fromAddress(selection.query),
        onSelect: (String model) => selection.select?.call(model),
        openInNewTab: openInNewTab,
      ),
    );

/// Site map: every route the site answers, compiled and stored -- the list
/// Pages opens them from.
DVStudioSection dvStudioSiteMapSection(DVStudioClient client) =>
    DVStudioSection(
      id: 'routes',
      label: 'Site map',
      icon: Icons.alt_route,
      build: (BuildContext context) => _DVStudioSiteMapSection(client: client),
    );

/// A transport that answers from a [core.DVStudioApi] in this process: the
/// Studio an application carries inside itself, on a phone, a desktop, a TV
/// or the web, reading and writing its own database through the same API a
/// server answers Studio with.
DVStudioTransport dvStudioInProcessTransport(core.DVStudioApi api) {
  const String csrf = 'in-process-studio-request';
  return (String method, String path, {Object? body}) async {
    final Uri uri = Uri.parse('http://studio.invalid/$path');
    if (!uri.path.startsWith('/api/')) {
      return const DVStudioReply(404, <String, Object?>{
        'error': 'not_found',
        'message': 'This Studio runs inside the application, which has no '
            'build manifest beside it.',
      });
    }
    final core.Response response = await api.respond(
      core.Request(
        method: method,
        url: uri,
        headers: core.Headers(<String, String>{
          'x-dartvel-csrf-token': csrf,
          if (body != null) 'content-type': 'application/json',
        }),
        bodyStream: body == null
            ? const Stream<List<int>>.empty()
            : Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
      ),
      uri.path.substring('/api/'.length),
    );
    final List<int> bytes = await response.body?.bytes() ?? const <int>[];
    Object? decoded;
    try {
      decoded = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    } on FormatException {
      decoded = null;
    }
    return DVStudioReply(response.status, decoded);
  };
}

/// Studio inside the application it manages, on whatever it runs on.
///
/// `dartvel admin generate` opens this behind the `viewAdmin` policy. The
/// pages are the application's own: [routes] is the generated route
/// manifest, so every compiled page is listed and a page added later is
/// listed the next build, and [preview] draws a compiled page as its route
/// draws it. The data models are [models], the generated specs, with any
/// model designed in Studio beside them. Both are read through
/// [core.DVStudioApi] in this process over `DV.Database`, the same API and
/// the same merge a server answers Studio with -- only where things are
/// stored differs.
class DVStudioInApp extends StatelessWidget {
  const DVStudioInApp({
    super.key,
    this.routes = const <DVRouteInfo>[],
    this.models = const <core.DVStudioModelSpec>[],
    this.store = const DVPageStore(),
    this.preview,
  });

  /// The generated route manifest, `dartvelRouteManifest`.
  final List<DVRouteInfo> routes;

  /// The generated model specs, `dartvelStudioModels`.
  final List<core.DVStudioModelSpec> models;

  /// Where page documents are read from and published to.
  final DVPageStore store;

  /// A compiled page as its route builds it, `dartvelPagePreview`.
  final Widget? Function(String path)? preview;

  @override
  Widget build(BuildContext context) {
    final core.DVStudioApi api = core.DVStudioApi(
      models: models,
      // Null when the application configured none: Pages still lists every
      // compiled route, and Data says there is nothing to read.
      database: const core.DVDatabase().configuredAdapter,
      compiledRoutes: () => <Map<String, Object?>>[
        for (final DVRouteInfo route in routes)
          if (route.isLocal) dvStudioRouteInfoJson(route),
      ],
    );
    final DVStudioClient client =
        DVStudioClient(dvStudioInProcessTransport(api));
    return DVStudioScreen(
      store: store,
      site: DVStudioSiteSource(
        pages: client.site,
        structure: client.structure,
        preview: preview,
        // Studio here is a page of the application, so the look in force
        // is the application's.
        look: DVStudioAppLook.capture(context),
      ),
      sections: <DVStudioSection>[
        dvStudioDataSection(client),
        dvStudioSiteMapSection(client),
      ],
    );
  }
}

/// Something loaded from the server, drawn when it arrives.
Widget _loading<T>(
  Future<T> future,
  Widget Function(T value) build, {
  String waiting = 'Loading…',
}) {
  return FutureBuilder<T>(
    future: future,
    builder: (BuildContext context, AsyncSnapshot<T> snapshot) {
      if (snapshot.hasError) {
        return DVStudioStyle.emptyState(
          icon: Icons.cloud_off_outlined,
          title: 'The server did not answer',
          message: '${snapshot.error}',
        );
      }
      if (!snapshot.hasData) return DVStudioStyle.placeholder(waiting);
      return build(snapshot.data as T);
    },
  );
}

/// A cell's text: a value as the table shows it.
/// `joinedAt` → `Joined at`: a field as someone editing the record reads it.
String _fieldLabel(String name) => dvStudioFieldLabel(name);

String _cell(Object? value) => value == null ? 'None' : '$value';

/// A field's value as the table shows it: a moment as a date, whether the
/// model keeps it as a `DateTime` or, as most do, as epoch milliseconds in an
/// `int` named for a moment.
String _cellText(DVStudioField field, Object? value) {
  if (value is List || value is Map) return jsonEncode(value);
  final DateTime? moment = _moment(field, value);
  return moment == null ? _cell(value) : _formatMoment(moment);
}

/// The moment [value] holds, or null when [field] is not one.
DateTime? _moment(DVStudioField field, Object? value) {
  if (value == null) return null;
  if (field.baseType == 'DateTime') {
    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true);
    }
    return DateTime.tryParse('$value')?.toUtc();
  }
  if (field.baseType != 'int' && field.baseType != 'num') return null;
  // By name as well as size: a price in cents is never 13 digits, but a
  // counter could be, and one named for a moment is the model saying so.
  if (!_momentName.hasMatch(field.name)) return null;
  final num? number = value is num ? value : num.tryParse('$value');
  // Milliseconds between 1973 and 5138.
  if (number == null || number < 1e11 || number > 1e14) return null;
  return DateTime.fromMillisecondsSinceEpoch(number.toInt(), isUtc: true);
}

final RegExp _momentName =
    RegExp(r'(At|On|Date|Time|Timestamp)$|^(date|time|timestamp)$');

/// `2026-09-17 13:00 UTC`.
String _formatMoment(DateTime moment) => core.dvStudioMoment(moment);

/// A plain table in Studio's style.
class _DVStudioTable extends StatelessWidget {
  const _DVStudioTable({
    required this.headers,
    required this.rows,
    this.rowKeys,
    this.onTap,
    this.selected,
    this.trailing,
    this.fitColumns = const <int>{},
  });

  final List<String> headers;
  final List<List<String>> rows;

  /// Columns drawn as wide as their widest cell, never cut short: a time,
  /// a date or a size, which says nothing once an ellipsis takes its end.
  /// The other columns share what is left, down to [minColumnWidth].
  final Set<int> fitColumns;

  /// A widget at the end of each row, such as the row's action.
  final List<Widget>? trailing;

  static const double trailingWidth = 40;
  final List<Key>? rowKeys;
  final void Function(int index)? onTap;
  final int? selected;

  /// The narrowest a column is drawn. Below it the table scrolls sideways
  /// rather than squeezing a heading until it breaks mid-word.
  static const double minColumnWidth = 112;

  @override
  Widget build(BuildContext context) {
    final Map<int, double> fit = _fitWidths(
      MediaQuery.textScalerOf(context),
      DefaultTextStyle.of(context).style,
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final double needed = fit.values.fold<double>(0, (double a, double b) => a + b) +
            (headers.length - fit.length) * minColumnWidth;
        if (!box.maxWidth.isFinite || box.maxWidth >= needed) {
          return _table(fit);
        }
        return _DVStudioSidewaysScroll(
          child: SizedBox(width: needed, child: _table(fit)),
        );
      },
    );
  }

  static const TextStyle _headerStyle = TextStyle(
    fontSize: 11,
    color: DVStudioStyle.muted,
    fontWeight: .w600,
  );
  static const TextStyle _cellStyle =
      TextStyle(fontSize: 13, color: DVStudioStyle.ink);

  /// The width each of [fitColumns] needs for its widest cell, heading
  /// included, measured with the style and text scale it is drawn in.
  Map<int, double> _fitWidths(TextScaler scaler, TextStyle inherited) {
    // Measured as the cell draws it: a Text merges its style over the
    // ambient one, so the font and spacing come from there too.
    double measure(String text, TextStyle style) {
      final TextPainter painter = TextPainter(
        text: TextSpan(text: text, style: inherited.merge(style)),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final double width = painter.width;
      painter.dispose();
      return width;
    }

    return <int, double>{
      for (final int column in fitColumns)
        if (column >= 0 && column < headers.length)
          column: <double>[
                measure(headers[column].toUpperCase(), _headerStyle),
                for (final List<String> row in rows)
                  if (column < row.length) measure(row[column], _cellStyle),
              ].reduce((double a, double b) => a > b ? a : b).ceilToDouble() +
              2 * DVStudioStyle.space3 +
              1,
    };
  }

  Widget _table(Map<int, double> fit) {
    Widget column(int index, Widget child) => fit.containsKey(index)
        ? SizedBox(width: fit[index], child: child)
        : Expanded(child: child);
    Widget cell(String text, {bool header = false}) => Padding(
          padding: const .symmetric(
              horizontal: DVStudioStyle.space3, vertical: 9),
          // One line, both kinds: a heading that wraps breaks a word in two.
          child: Text(
            header ? text.toUpperCase() : text,
            maxLines: 1,
            softWrap: false,
            overflow: .ellipsis,
            style: header ? _headerStyle : _cellStyle,
          ),
        );
    return DVStudioStyle.card(
      padding: .zero,
      child: Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          Container(
            decoration: const BoxDecoration(
              color: DVStudioStyle.canvas,
              border: Border(bottom: BorderSide(color: DVStudioStyle.line)),
            ),
            child: Row(children: <Widget>[
              for (int c = 0; c < headers.length; c++)
                column(
                  c,
                  KeyedSubtree(
                    key: ValueKey<String>('dv-studio-table-header-$c'),
                    child: cell(headers[c], header: true),
                  ),
                ),
              // The trailing column is a fixed width in the header and the
              // rows alike, so the headings sit over their cells.
              if (trailing != null)
                const SizedBox(width: trailingWidth + DVStudioStyle.space2),
            ]),
          ),
          for (int i = 0; i < rows.length; i++)
            MouseRegion(
              cursor: onTap == null
                  ? SystemMouseCursors.basic
                  : SystemMouseCursors.click,
              child: GestureDetector(
                key: rowKeys?[i],
                behavior: .opaque,
                onTap: onTap == null ? null : () => onTap!(i),
                child: Container(
                  decoration: BoxDecoration(
                    color: selected == i ? DVStudioStyle.selected : null,
                    border: i == rows.length - 1
                        ? null
                        : const Border(
                            bottom: BorderSide(color: DVStudioStyle.line)),
                  ),
                  child: Row(children: <Widget>[
                    for (int c = 0; c < rows[i].length; c++)
                      column(c, cell(rows[i][c])),
                    if (trailing != null)
                      Padding(
                        padding: const .only(
                            right: DVStudioStyle.space2),
                        child: SizedBox(
                          width: trailingWidth,
                          child: Center(child: trailing![i]),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Every model the backend declares, a model's records, and a record's form.
class DVStudioModelsSection extends StatefulWidget {
  const DVStudioModelsSection({
    super.key,
    required this.client,
    this.model,
    this.onSelect,
    this.record,
    this.list = const DVStudioRecordList(),
    this.openInNewTab,
  });

  final DVStudioClient client;

  /// Opens a record's preview in a new tab; the browser's by default.
  final void Function(String url)? openInNewTab;

  /// The model the address names, opened once the catalog is read: a model
  /// cannot be found before the list of them is known.
  final String? model;

  /// The record named by a deep link, opened after its model is loaded.
  final String? record;

  /// How the address says the records are searched, filtered, sorted and
  /// paged.
  final DVStudioRecordList list;

  /// Called with the model a person chose, so the address can follow: the
  /// model, then `/` and a record when one is open, then `?` and the list
  /// when it is not the plain one -- `User/ada?sort=name&order=asc`.
  final void Function(String model)? onSelect;

  @override
  State<DVStudioModelsSection> createState() => _DVStudioModelsSectionState();
}

class _DVStudioModelsSectionState extends State<DVStudioModelsSection> {
  List<DVStudioModel>? _models;

  /// How many records of each model with a status field wait, by model.
  Map<String, int> _waiting = const <String, int>{};

  /// Counts the waiting records of every model in [models] that has a
  /// status field: one record asked for, the total read.
  Future<void> _countWaiting(List<DVStudioModel> models) async {
    final Map<String, int> counts = <String, int>{};
    for (final DVStudioModel model in models) {
      final String? filter = model.waitingFilter;
      if (filter == null || model.workflow) continue;
      try {
        counts[model.model] = (await widget.client.recordPage(model.model,
                DVStudioRecordList(filters: <String>[filter], perPage: 1)))
            .total;
      } on Object {
        continue;
      }
    }
    if (mounted) setState(() => _waiting = counts);
  }

  /// [field] set to [value] on [record], from one click on its row.
  Future<String?> _setOne(DVStudioModel model, DVStudioRecordData record,
      String field, String value, String label) async {
    final String? said = await _setChosen(
        model, <DVStudioRecordData>[record], field, value);
    unawaited(_countWaiting(_models ?? const <DVStudioModel>[]));
    return said == null || said.contains('could not')
        ? said
        : '${model.titleOf(record)}: $field is now $value.';
  }
  DVStudioModel? _model;
  List<DVStudioRecordData>? _records;

  /// What each record a reference of [_model] points at is called, by field
  /// and then by key: the related model's titles, read once when the model
  /// is opened, so the table shows `Ada` where the record holds `ada`.
  Map<String, Map<String, String>> _relationTitles =
      const <String, Map<String, String>>{};

  /// [field] of [record] as the table shows it: a reference by the title of
  /// the record it points at, the key when that record is not there (or
  /// the titles are still being read), and any other value as it is.
  String _tableCell(DVStudioModel model, DVStudioField field, DVStudioRecordData record) {
    final Object? value = record.values[field.name];
    if (field.relation != null && value is String) {
      final String? title = _relationTitles[field.name]?[value];
      if (title != null && title.isNotEmpty) return title;
    }
    return _cellText(field, value);
  }

  /// Reads the titles of the records each reference of [model] can point
  /// at, and draws them when [model] is still the one open.
  Future<void> _readRelationTitles(DVStudioModel model) async {
    final Map<String, Map<String, String>> titles = <String, Map<String, String>>{};
    for (final DVStudioField field in model.visibleFields) {
      final String? relation = field.relation;
      if (relation == null) continue;
      try {
        final List<_DVStudioRelationOption> options = await _dvStudioRelationOptions(
          widget.client,
          model.module == null ? relation : '${model.module}.$relation',
          relation,
          models: _models,
        );
        titles[field.name] = <String, String>{
          for (final _DVStudioRelationOption option in options) option.key: option.title,
        };
      } on Object {
        continue;
      }
    }
    if (!mounted || _model != model || titles.isEmpty) return;
    setState(() => _relationTitles = titles);
  }

  /// Each record's workflow state, for a `workflow: true` model.
  Map<String, String> _states = const <String, String>{};
  Object? _error;

  /// Whether a model designed here can also be written to the project's
  /// source: only on a development server.
  bool _sourceWritable = false;

  /// The designer is open: on [_model], or on a new model when that is
  /// null.
  bool _designing = false;

  /// The record open in the form, or null. A record with an empty key is a
  /// new one.
  DVStudioRecordData? _editing;

  @override
  void initState() {
    super.initState();
    unawaited(_loadModels(select: widget.model));
  }

  @override
  void didUpdateWidget(DVStudioModelsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The address moved to another model. Read again rather than opening
    // from the list already held: a model published since this section was
    // built is not in it, and the address is not the thing to argue with.
    if (widget.model != oldWidget.model || widget.record != oldWidget.record) {
      unawaited(_loadModels(select: widget.model));
      return;
    }
    // The address moved to another list of the same model: Back after a
    // sort, or a link pasted over this one. A list this section has just
    // reported is already the one drawn, so it is not read twice.
    final DVStudioModel? model = _model;
    if (widget.list != oldWidget.list && widget.list != _list && model != null) {
      setState(() => _list = widget.list);
      unawaited(_readPage(model));
    }
  }

  /// The list as it is drawn: the address's when there is one, and the
  /// person's own when Studio keeps no address.
  late DVStudioRecordList _list = widget.list;

  /// How many records match the list, across every page.
  int _total = 0;

  /// [list] as it is read and drawn for [model]: a model whose records have
  /// an order is listed in it unless the person sorted by something else.
  DVStudioRecordList _ordered(DVStudioModel model, DVStudioRecordList list) {
    final DVStudioField? field = model.sortField;
    return field == null || list.sort != null
        ? list
        : list.copyWith(sort: field.name);
  }

  /// [model]'s page put in the order a person dragged it to: the numbers
  /// already on the page handed out again in the new order
  /// ([dvReorderPositions]), and only the records whose number changed are
  /// written.
  Future<String?> _reorder(
      DVStudioModel model, DVStudioField field, List<DVStudioRecordData> next) async {
    final List<DVStudioRecordData> drawn = <DVStudioRecordData>[...?_records];
    int position(DVStudioRecordData record) =>
        (record.values[field.name] as num?)?.toInt() ?? 0;
    final List<int> numbers = dvReorderPositions(
      <int>[for (final DVStudioRecordData record in drawn) position(record)],
      <int>[
        for (final DVStudioRecordData record in next)
          drawn.indexWhere((DVStudioRecordData r) => r.key == record.key),
      ],
    );
    final List<DVStudioRecordData> written = <DVStudioRecordData>[];
    for (int i = 0; i < next.length; i++) {
      written.add(position(next[i]) == numbers[i]
          ? next[i]
          : await widget.client.update(
              model.model, next[i], <String, Object?>{field.name: numbers[i]}));
    }
    if (mounted && _model == model) {
      setState(() {
        _records = written;
        final DVStudioRecordData? editing = _editing;
        if (editing != null) {
          _editing = written
                  .where((DVStudioRecordData r) => r.key == editing.key)
                  .firstOrNull ??
              editing;
        }
      });
    }
    return null;
  }

  /// [object] with the list after it, for the address.
  String _withList(String object) {
    final String query = Uri(queryParameters: _list.address).query;
    return query.isEmpty ? object : '$object?$query';
  }

  /// Draws [next] and reads its page from the server, and puts it in the
  /// address. What was ticked is let go: it was ticked on another list.
  void _show(DVStudioRecordList next) {
    final DVStudioModel? model = _model;
    if (model == null || next == _list) return;
    setState(() => _list = next);
    widget.onSelect?.call(_withList(
        _editing == null || _editing!.key.isEmpty
            ? model.model
            : '${model.model}/${_editing!.key}'));
    unawaited(_readPage(model));
  }

  /// Reads the page [_list] names, and draws it when it is still the list
  /// asked for by the time the server answers.
  Future<void> _readPage(DVStudioModel model) async {
    final DVStudioRecordList asked = _list;
    try {
      final DVStudioRecordPage page =
          await widget.client.recordPage(model.model, _ordered(model, asked));
      if (!mounted || _model != model || _list != asked) return;
      setState(() {
        _records = page.records;
        _total = page.total;
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  /// Every record ticked in the table, deleted, each at the version it was
  /// read.
  Future<String?> _deleteChosen(
      DVStudioModel model, List<DVStudioRecordData> chosen) async {
    final ({List<String> deleted, Map<String, String> failed}) result =
        await widget.client.deleteRecords(model.model, chosen);
    if (!mounted) return null;
    if (result.deleted.contains(_editing?.key)) {
      setState(() => _editing = null);
    }
    return result.failed.isEmpty
        ? 'Deleted ${_recordCount(result.deleted.length)}.'
        : '${_recordCount(result.failed.length)} could not be deleted: '
            '${result.failed.entries.map((e) => '${e.key} (${e.value})').join('; ')}';
  }

  /// [field] set to [value] on every record ticked.
  Future<String?> _setChosen(DVStudioModel model,
      List<DVStudioRecordData> chosen, String field, Object? value) async {
    final ({List<String> updated, Map<String, String> failed}) result =
        await widget.client
            .updateRecords(model.model, chosen, <String, Object?>{field: value});
    if (!mounted) return null;
    final DVStudioRecordData? editing = _editing;
    if (editing != null && result.updated.contains(editing.key)) {
      final DVStudioRecordData? fresh =
          await widget.client.record(model.model, editing.key);
      if (mounted) setState(() => _editing = fresh);
    }
    return result.failed.isEmpty
        ? 'Changed ${_recordCount(result.updated.length)}.'
        : '${_recordCount(result.failed.length)} could not be changed: '
            '${result.failed.entries.map((e) => '${e.key} (${e.value})').join('; ')}';
  }

  /// The ticked records, or the whole list when none is, saved as a
  /// spreadsheet file.
  Future<String?> _download(
      DVStudioModel model, List<DVStudioRecordData> chosen) async {
    final String csv = await widget.client.exportRecords(model.model, _list,
        keys: <String>[for (final DVStudioRecordData r in chosen) r.key]);
    await dvDataTableSaveCsv('${model.model}.csv', csv);
    return chosen.isEmpty
        ? 'Downloaded every ${model.model} record in this list.'
        : 'Downloaded ${_recordCount(chosen.length)}.';
  }

  /// The actions the table offers on the ticked records of [model]: delete,
  /// download, and for each field with a fixed set of values -- a yes or no,
  /// a choice of words -- setting it. A yes-or-no field named `published`
  /// is Publish and Unpublish.
  List<DVDataAction<DVStudioRecordData>> _actions(DVStudioModel model) {
    final List<DVDataAction<DVStudioRecordData>> actions =
        <DVDataAction<DVStudioRecordData>>[
      DVDataAction<DVStudioRecordData>(
        id: 'delete',
        label: 'Delete',
        icon: Icons.delete_outline,
        destructive: true,
        confirm: (int count) =>
            'The ${model.model} ${count == 1 ? 'record' : 'records'} '
            'ticked on this page ${count == 1 ? 'goes' : 'go'} for good. '
            'Nothing else is touched.',
        run: (List<DVStudioRecordData> rows) => _deleteChosen(model, rows),
      ),
      DVDataAction<DVStudioRecordData>(
        id: 'export',
        label: 'Download',
        icon: Icons.download_outlined,
        wholeList: true,
        run: (List<DVStudioRecordData> rows) => _download(model, rows),
      ),
    ];
    // A status field's own actions, on every record ticked as on one row.
    if (model.status case final DVStudioStatusSpec status) {
      for (final MapEntry<String, String> action in status.actions.entries) {
        actions.add(DVDataAction<DVStudioRecordData>(
          id: 'status-${_actionId(action.key)}',
          label: action.key,
          icon: Icons.task_alt_outlined,
          run: (List<DVStudioRecordData> rows) async {
            final String? said =
                await _setChosen(model, rows, status.field, action.value);
            unawaited(_countWaiting(_models ?? const <DVStudioModel>[]));
            return said;
          },
        ));
      }
    }
    for (final DVStudioField field in model.visibleFields) {
      if (field.sensitive || field.isCollection || field.name == model.key) {
        continue;
      }
      if (field.baseType == 'bool') {
        final bool published = field.name == 'published';
        for (final bool value in <bool>[true, false]) {
          actions.add(DVDataAction<DVStudioRecordData>(
            id: 'set-${field.name}-$value',
            label: published
                ? (value ? 'Publish' : 'Unpublish')
                : 'Set ${_fieldLabel(field.name)} to ${value ? 'yes' : 'no'} on',
            icon: published
                ? (value ? Icons.public : Icons.public_off)
                : Icons.edit_outlined,
            run: (List<DVStudioRecordData> rows) =>
                _setChosen(model, rows, field.name, value),
          ));
        }
      } else if (field.options case final List<String> options
          when options.isNotEmpty && options.length <= 6) {
        for (final String value in options) {
          actions.add(DVDataAction<DVStudioRecordData>(
            id: 'set-${field.name}-$value',
            label: 'Set ${_fieldLabel(field.name)} to $value on',
            icon: Icons.edit_outlined,
            run: (List<DVStudioRecordData> rows) =>
                _setChosen(model, rows, field.name, value),
          ));
        }
      }
    }
    return actions;
  }

  /// [select] is the model to open once the catalog is read: named by the
  /// address, or the one already open. A name the catalog does not have
  /// falls back to the first model there is, which is what a person who
  /// asked for a model this project does not have is shown.
  Future<void> _loadModels({String? select}) async {
    try {
      final ({List<DVStudioModel> models, bool sourceWritable}) catalog =
          await widget.client.modelCatalog();
      if (!mounted) return;
      final List<DVStudioModel> models = catalog.models;
      setState(() {
        _models = models;
        _sourceWritable = catalog.sourceWritable;
      });
      unawaited(_countWaiting(models));
      final DVStudioModel? chosen = models
              .where((DVStudioModel m) => m.model == (select ?? _model?.model))
              .firstOrNull ??
          (select == null ? models.firstOrNull : null);
      if (chosen == null && select != null) {
        setState(() {
          _model = null;
          _editing = null;
          _error = 'Data model not found.';
        });
      }
      if (chosen != null) await _open(chosen);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  void _design({required bool fresh}) => setState(() {
        _designing = true;
        _phoneDetail = true;
        _editing = null;
        if (fresh) _model = null;
      });

  Future<void> _open(DVStudioModel model, {bool userChose = false}) async {
    if (userChose) widget.onSelect?.call(model.model);
    // A model chosen from the list starts on its plain list; one the
    // address names opens on the list the address names with it.
    final DVStudioRecordList list =
        userChose ? const DVStudioRecordList() : widget.list;
    setState(() {
      _model = model;
      _relationTitles = const <String, Map<String, String>>{};
      _records = null;
      _editing = null;
      _error = null;
      _designing = false;
      _list = list;
      _total = 0;
    });
    if (userChose) setState(() => _phoneDetail = true);
    unawaited(_readRelationTitles(model));
    try {
      if (model.workflow) {
        // A workflow model's records are the workflow's documents: a draft
        // nobody published is not in the table, and is opened from here.
        final List<DVStudioWorkflowRecord> documents =
            await widget.client.workflowRecords(model.model);
        if (!mounted || _model != model) return;
        final List<DVStudioRecordData> records = <DVStudioRecordData>[
          for (final DVStudioWorkflowRecord d in documents) d.record,
        ];
        setState(() {
          _states = <String, String>{
            for (final DVStudioWorkflowRecord d in documents) d.key: d.state,
          };
          _records = records;
          _total = records.length;
          _editing = records.where((r) => r.key == widget.record).firstOrNull;
          if (widget.model != null) _phoneDetail = true;
        });
        return;
      }
      final DVStudioRecordPage page =
          await widget.client.recordPage(model.model, _ordered(model, list));
      if (!mounted || _model != model) return;
      final String? named = widget.record;
      // A record the address names may be on another page of the list, so
      // it is read on its own when this page does not have it.
      DVStudioRecordData? editing =
          page.records.where((r) => r.key == named).firstOrNull;
      if (named != null && editing == null) {
        editing = await widget.client.record(model.model, named);
        if (!mounted || _model != model) return;
      }
      setState(() {
        _records = page.records;
        _total = page.total;
        _editing = editing;
        if (widget.model != null) _phoneDetail = true;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<DVStudioModel>? models = _models;
    if (models == null) {
      return _error == null
          ? DVStudioStyle.placeholder('Loading models…')
          : DVStudioStyle.emptyState(
              icon: Icons.cloud_off_outlined,
              title: 'The server did not answer',
              message: '$_error',
            );
    }
    if (models.isEmpty && !_designing) {
      return Column(
        mainAxisAlignment: .center,
        children: <Widget>[
          DVStudioStyle.emptyState(
            icon: Icons.table_chart_outlined,
            title: 'No data models yet',
            message: 'A data model is a kind of record: articles, products, '
                'bookings. Make one here, with its fields and rules, and add '
                'records to it straight away.',
          ),
          const SizedBox(height: DVStudioStyle.space4),
          DVStudioControl(
            key: const ValueKey<String>('dv-studio-model-new'),
            label: 'New data model',
            enabled: true,
            onTap: () => _design(fresh: true),
            primary: true,
            icon: Icons.add,
          ),
        ],
      );
    }
    final Widget list = Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          DVStudioStyle.panelHeader(
            title: 'Data',
            subtitle: '${models.length}',
            actions: <Widget>[
              DVStudioIconButton(
                key: const ValueKey<String>('dv-studio-model-new'),
                icon: Icons.add,
                tooltip: 'New data model',
                onTap: () => _design(fresh: true),
              ),
            ],
          ),
          const SizedBox(height: DVStudioStyle.space2),
          for (final DVStudioModel model in models)
            DVStudioListRow(
              key: ValueKey<String>('dv-studio-model-${model.model}'),
              title: model.model,
              subtitle: model.module == null
                  ? '${model.visibleFields.length} fields'
                  : '${model.module} module · '
                      '${model.visibleFields.length} fields',
              icon: Icons.table_rows_outlined,
              selected: model == _model && !(_designing && _model == null),
              // What waits for someone, counted in the badge's place, so a
              // queue is seen from the list of models.
              trailingLabel: (_waiting[model.model] ?? 0) > 0
                  ? '${_waiting[model.model]} waiting'
                  : null,
              trailing: (_waiting[model.model] ?? 0) > 0
                  ? DVStudioStyle.badge('${_waiting[model.model]} waiting')
                  : DVStudioStyle.badge(
                      model.designed ? 'Studio' : 'Code',
                      tone: model.designed
                          ? DVStudioStyle.success
                          : DVStudioStyle.muted,
                    ),
              onTap: () => unawaited(_open(model, userChose: true)),
            ),
        ],
      );
    final Widget detail = _designing
          ? _DVStudioModelDesigner(
              key: ValueKey<String>('dv-studio-designer-${_model?.model}'),
              client: widget.client,
              model: _model,
              models: models,
              sourceWritable: _sourceWritable,
              onClose: () => setState(() => _designing = false),
              onSaved: (DVStudioModel saved) =>
                  unawaited(_loadModels(select: saved.model)),
              onDeleted: (String name) {
                setState(() => _model = null);
                unawaited(_loadModels());
              },
            )
          : _detail();
    // On a phone the list beside the records left them a strip too narrow
    // to read, so the section shows one at a time: the models, then the one
    // chosen, with the way back above it.
    final bool phone =
        (MediaQuery.maybeSizeOf(context)?.width ?? 1440) < dvStudioPhoneWidth;
    if (phone) {
      if (!_phoneDetail) return SingleChildScrollView(child: list);
      return Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          DVStudioListRow(
            key: const ValueKey<String>('dv-studio-models-back'),
            title: 'All data models',
            icon: Icons.arrow_back,
            onTap: () => setState(() {
              _phoneDetail = false;
              _designing = false;
            }),
          ),
          Expanded(child: detail),
        ],
      );
    }
    return DVStudioStyle.panes(listWidth: 220, list: list, detail: detail);
  }

  /// The list of [model]'s records: the search and the filter over it, the
  /// table with a box to tick each row and a header that sorts each column,
  /// and where this page is in the whole with the way to the next.
  Widget _recordList(
    DVStudioModel model,
    List<DVStudioRecordData> records,
    DVStudioRecordData? editing,
  ) {
    final DVStudioRecordList drawn = _ordered(model, _list);
    final DVStudioField? order = model.sortField;
    return DVDataTable<DVStudioRecordData>(
      name: model.model,
      noun: model.model,
      keyPrefix: 'dv-studio-records',
      rowKeyPrefix: 'dv-studio-record',
      columns: <DVDataColumn<DVStudioRecordData>>[
        for (final DVStudioField f in model.visibleFields)
          DVDataColumn<DVStudioRecordData>(
            name: f.name,
            label: _fieldLabel(f.name),
            cell: (DVStudioRecordData r) => _tableCell(model, f, r),
            sortable: !f.sensitive && !f.isCollection,
            filterable: !f.sensitive && !f.isCollection,
            values: f.options ??
                (f.baseType == 'bool' ? const <String>['true', 'false'] : null),
            operators: _filterOperators(f),
          ),
      ],
      view: drawn,
      onViewChanged: _show,
      // Dragged into order only while it is listed in that order.
      reorder: order == null || drawn.sort != order.name || drawn.descending
          ? null
          : DVDataReorder<DVStudioRecordData>(
              label: (DVStudioRecordData record) => _rowName(model, record),
              onReorder: (List<DVStudioRecordData> next) =>
                  _reorder(model, order, next),
            ),
      rows: records,
      total: _total,
      keyOf: (DVStudioRecordData r) => r.key,
      selectedKey: editing?.key,
      onOpen: (DVStudioRecordData record) {
        setState(() => _editing = record);
        widget.onSelect?.call(_withList('${model.model}/${record.key}'));
      },
      actions: _actions(model),
      rowName: model.titleOf,
      rowActions: <DVDataRowAction<DVStudioRecordData>>[
        if (model.status case final DVStudioStatusSpec status)
          for (final MapEntry<String, String> action in status.actions.entries)
            DVDataRowAction<DVStudioRecordData>(
              id: _actionId(action.key),
              label: action.key,
              appliesTo: (DVStudioRecordData r) =>
                  '${r.values[status.field]}' != action.value,
              run: (DVStudioRecordData r) =>
                  _setOne(model, r, status.field, action.value, action.key),
            ),
      ],
      quickFilters: <DVDataQuickFilter>[
        if (model.waitingFilter != null)
          DVDataQuickFilter(
            id: 'waiting',
            label: 'Waiting',
            filter: model.waitingFilter!,
            count: _waiting[model.model],
          ),
      ],
      preferences: _DVStudioTablePreferences(widget.client),
      onChanged: () => unawaited(_readPage(model)),
    );
  }

  /// How a filter may compare [field], by its type: a number is more or
  /// less than another, a yes or no is only yes or no, a date is before or
  /// after, and words are matched or contained.
  static List<DVDataFilterOp>? _filterOperators(DVStudioField field) {
    if (field.options != null) return null;
    return switch (field.baseType) {
      'int' || 'double' || 'num' => const <DVDataFilterOp>[
          DVDataFilterOp.isEqual,
          DVDataFilterOp.isNot,
          DVDataFilterOp.lessThan,
          DVDataFilterOp.moreThan,
          DVDataFilterOp.oneOf,
        ],
      'bool' => const <DVDataFilterOp>[DVDataFilterOp.isEqual, DVDataFilterOp.isNot],
      'DateTime' => const <DVDataFilterOp>[
          DVDataFilterOp.isEqual,
          DVDataFilterOp.isNot,
          DVDataFilterOp.lessThan,
          DVDataFilterOp.moreThan,
        ],
      _ => const <DVDataFilterOp>[
          DVDataFilterOp.isEqual,
          DVDataFilterOp.isNot,
          DVDataFilterOp.contains,
          DVDataFilterOp.oneOf,
        ],
    };
  }

  /// What is typed in a workflow model's search.
  String _query = '';

  /// A workflow model's records: every document, searched here, with the
  /// state each is in. Its records are written through the workflow, never
  /// in bulk, so it keeps a table of its own rather than the shared one.
  Widget _workflowList(
    DVStudioModel model,
    List<DVStudioRecordData> records,
    DVStudioRecordData? editing,
  ) {
    final List<DVStudioField> fields = model.visibleFields;
    // The records any of whose values contain what is typed in the search,
    // as the table shows them.
    final String query = _query.trim().toLowerCase();
    final List<DVStudioRecordData> shown = <DVStudioRecordData>[
      for (final DVStudioRecordData record in records)
        if (query.isEmpty ||
            fields.any((DVStudioField f) =>
                _tableCell(model, f, record).toLowerCase().contains(query)))
          record,
    ];
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        if (records.length > 1) ...<Widget>[
          DVStudioTextInput(
            key: const ValueKey<String>('dv-studio-records-search'),
            value: _query,
            placeholder: 'Search ${records.length} records',
            icon: Icons.search,
            onChanged: (String value) => setState(() => _query = value),
          ),
          const SizedBox(height: DVStudioStyle.space3),
        ],
        _DVStudioTable(
          // The state first: on a phone the table scrolls sideways, and the
          // one thing every row has to say is where it is.
          headers: <String>[
            'State',
            for (final DVStudioField f in fields) _fieldLabel(f.name),
          ],
          rows: <List<String>>[
            for (final DVStudioRecordData record in shown)
              <String>[
                dvStudioWorkflowStateLabel(_states[record.key] ?? 'draft'),
                for (final DVStudioField f in fields)
                  _tableCell(model, f, record),
              ],
          ],
          rowKeys: <Key>[
            for (final DVStudioRecordData record in shown)
              ValueKey<String>('dv-studio-record-${record.key}'),
          ],
          selected: editing == null
              ? null
              : shown.indexWhere((DVStudioRecordData r) => r.key == editing.key),
          onTap: (int index) {
            setState(() => _editing = shown[index]);
            widget.onSelect?.call('${model.model}/${shown[index].key}');
          },
        ),
      ],
    );
  }

  /// On a phone, whether the chosen model is on screen rather than the list.
  bool _phoneDetail = false;

  Widget _detail() {
    final DVStudioModel? model = _model;
    if (model == null) {
      return DVStudioStyle.placeholder(_error?.toString() ?? 'Choose a model.');
    }
    final List<DVStudioRecordData>? records = _records;
    final DVStudioRecordData? editing = _editing;
    final bool phone =
        (MediaQuery.maybeSizeOf(context)?.width ?? 1440) < dvStudioPhoneWidth;
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        if (widget.record != null && records != null && editing == null)
          DVStudioStyle.body('Record not found.'),
        DVStudioStyle.panelHeader(
          title: model.model,
          subtitle: records == null ? null : _recordCount(_total),
          actions: <Widget>[
            DVStudioControl(
              key: const ValueKey<String>('dv-studio-model-design'),
              label: model.designed ? 'Design' : 'Fields',
              enabled: true,
              onTap: () => _design(fresh: false),
              icon: Icons.schema_outlined,
            ),
            const SizedBox(width: DVStudioStyle.space2),
            DVStudioControl(
              key: const ValueKey<String>('dv-studio-record-new'),
              label: 'New record',
              enabled: true,
              onTap: () => setState(() => _editing = const DVStudioRecordData(
                  key: '', version: 0, values: <String, Object?>{})),
              primary: true,
              icon: Icons.add,
            ),
          ],
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: .stretch,
            children: <Widget>[
              // On a phone the form takes the width the table had.
              if (editing == null || !phone)
                Expanded(
                  child: records == null
                      ? (_error == null
                          ? DVStudioStyle.placeholder('Loading records…')
                          : DVStudioStyle.emptyState(
                              icon: Icons.error_outline,
                              title: 'Records could not be read',
                              message: '$_error',
                            ))
                      : records.isEmpty &&
                              (model.workflow || _list == const DVStudioRecordList())
                          ? DVStudioStyle.emptyState(
                              icon: Icons.inbox_outlined,
                              title: 'No ${model.model} records yet',
                              message: 'New record adds the first one.',
                            )
                          : SingleChildScrollView(
                              padding: const .all(DVStudioStyle.space5),
                              child: model.workflow
                                  ? _workflowList(model, records, editing)
                                  : _recordList(model, records, editing),
                            ),
                ),
              if (editing != null)
                Container(
                  width: phone ? MediaQuery.sizeOf(context).width : 360,
                  decoration: const BoxDecoration(
                    color: DVStudioStyle.surface,
                    border:
                        Border(left: BorderSide(color: DVStudioStyle.line)),
                  ),
                  child: _DVStudioRecordForm(
                    key: ValueKey<String>(
                        'dv-studio-form-${model.model}-${editing.key}-${editing.version}'),
                    client: widget.client,
                    model: model,
                    record: editing,
                    onClose: () {
                      setState(() => _editing = null);
                      widget.onSelect?.call(_withList(model.model));
                    },
                    onSaved: (DVStudioRecordData saved) {
                      setState(() {
                        final List<DVStudioRecordData> next =
                            <DVStudioRecordData>[...?_records];
                        final int at = next.indexWhere(
                            (DVStudioRecordData r) => r.key == saved.key);
                        if (at == -1) {
                          next.add(saved);
                          _total++;
                        } else {
                          next[at] = saved;
                        }
                        _records = next;
                        _editing = saved;
                      });
                      widget.onSelect
                          ?.call(_withList('${model.model}/${saved.key}'));
                    },
                    onDeleted: (String key) {
                      setState(() {
                      _records = <DVStudioRecordData>[
                        for (final DVStudioRecordData r in _records ?? const <DVStudioRecordData>[])
                          if (r.key != key) r,
                      ];
                      _editing = null;
                      _total = math.max(0, _total - 1);
                      });
                      widget.onSelect?.call(_withList(model.model));
                    },
                    onReload: () => unawaited(_open(model)),
                    onWorkflowState: (String key, String state) => setState(
                        () => _states = <String, String>{..._states, key: state}),
                    openInNewTab: widget.openInNewTab,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What a record is called on its handle: its first text field that is not
/// the key and has words in it, else its key.
String _rowName(DVStudioModel model, DVStudioRecordData record) {
  // Words a person reads: not the record a row points at (every photo of an
  // album shares it) and not a file's address.
  for (final DVStudioField field in model.visibleFields) {
    if (field.name == model.key || field.baseType != 'String' || field.relation != null) continue;
    final String text = '${record.values[field.name] ?? ''}'.trim();
    if (text.isEmpty || dvStudioFieldHoldsFile(field.name)) continue;
    if (text.startsWith('/') || text.startsWith('http://') || text.startsWith('https://')) continue;
    return text;
  }
  return record.key;
}

/// An action's label as a key: `Mark as spam` is `mark-as-spam`.
String _actionId(String label) => label
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

/// `1 record`, `2 records`.
String _recordCount(int count) => count == 1 ? '1 record' : '$count records';

/// A Studio list's choices, kept on the server for the person signed in.
class _DVStudioTablePreferences implements DVDataTablePreferences {
  const _DVStudioTablePreferences(this.client);

  final DVStudioClient client;

  @override
  Future<Map<String, Object?>?> read(String name) => client.preference(name);

  @override
  Future<void> write(String name, Map<String, Object?> value) =>
      client.savePreference(name, value);
}

/// The form for one record: a control per field the backend can store.
class _DVStudioRecordForm extends StatefulWidget {
  const _DVStudioRecordForm({
    super.key,
    required this.client,
    required this.model,
    required this.record,
    required this.onClose,
    required this.onSaved,
    required this.onDeleted,
    required this.onReload,
    this.onWorkflowState,
    this.openInNewTab,
  });

  final DVStudioClient client;
  final DVStudioModel model;
  final DVStudioRecordData record;
  final VoidCallback onClose;
  final ValueChanged<DVStudioRecordData> onSaved;
  final ValueChanged<String> onDeleted;
  final VoidCallback onReload;

  /// Told a record's new workflow state, so the table shows it.
  final void Function(String key, String state)? onWorkflowState;

  /// Opens a preview in a new tab; the browser's by default.
  final void Function(String url)? openInNewTab;

  @override
  State<_DVStudioRecordForm> createState() => _DVStudioRecordFormState();
}

class _DVStudioRecordFormState extends State<_DVStudioRecordForm> {
  /// What the form holds, as typed: text for a text control, a bool for a
  /// switch, JSON text for a list or map, a value for a choice.
  late final Map<String, Object?> _draft = <String, Object?>{
    for (final DVStudioField field in widget.model.formFields)
      // A write-only field starts empty whatever the record holds.
      field.name: field.writeOnly
          ? ''
          : _initial(field, widget.record.values[field.name]),
  };

  /// The nullable fields set to empty, whatever their control holds.
  late final Set<String> _empty = <String>{
    if (!_isNew)
      for (final DVStudioField field in widget.model.visibleFields)
        if (field.nullable &&
            field.baseType != 'bool' &&
            widget.record.values.containsKey(field.name) &&
            widget.record.values[field.name] == null)
          field.name,
  };

  bool _saving = false;
  String? _error;
  bool _conflict = false;

  /// What the server said is wrong with each field it refused, shown under
  /// the field.
  Map<String, String> _fieldProblems = const <String, String>{};

  /// How many times each field was filled from the Media library, so its
  /// text field is drawn afresh with the chosen address.
  final Map<String, int> _mediaPicks = <String, int>{};

  bool get _isNew => widget.record.key.isEmpty;

  /// The record's workflow, for a `workflow: true` model: read when the form
  /// opens and replaced by the answer to every action.
  DVStudioWorkflowRecord? _workflow;

  /// The moment picked for Schedule, in the person's own time zone.
  DateTime? _scheduleAt;

  /// Who the author asked to review, by account id; null asks the team.
  String? _reviewer;

  /// What the reviewer types when they send a version back.
  String _changesNote = '';

  @override
  void initState() {
    super.initState();
    if (widget.model.workflow && !_isNew) unawaited(_loadWorkflow());
  }

  Future<void> _loadWorkflow() async {
    try {
      final DVStudioWorkflowRecord read =
          await widget.client.workflowRecord(widget.model.model, widget.record.key);
      if (mounted) setState(() => _workflow = read);
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  /// The workflow actions, in the order a record moves through them.
  static const List<(String, String, IconData)> _workflowActions =
      <(String, String, IconData)>[
    ('draft', 'Save draft', Icons.save_outlined),
    ('preview', 'Preview', Icons.visibility_outlined),
    ('submit', 'Submit for review', Icons.rate_review_outlined),
    ('requestChanges', 'Request changes', Icons.undo),
    ('approve', 'Approve', Icons.check_circle_outline),
    ('schedule', 'Schedule', Icons.event_outlined),
    ('cancelSchedule', 'Cancel schedule', Icons.event_busy_outlined),
    ('publish', 'Publish', Icons.publish_outlined),
    ('withdraw', 'Withdraw', Icons.unpublished_outlined),
  ];

  Future<void> _act(String action) async {
    setState(() {
      _saving = true;
      _error = null;
      _fieldProblems = const <String, String>{};
    });
    try {
      DateTime? at;
      if (action == 'schedule') {
        at = _scheduleAt;
        if (at == null) {
          throw const _DVStudioFormProblem(
              'Pick the date and time to publish at, then press Schedule.');
        }
      }
      if (action == 'requestChanges' && _changesNote.trim().isEmpty) {
        throw const _DVStudioFormProblem(
            'Say what should change, so the author knows what to do.');
      }
      final DVStudioWorkflowRecord next = await widget.client.workflowAct(
        widget.model.model,
        _isNew ? null : widget.record.key,
        action,
        values: action == 'draft' ? _changes() : null,
        at: at,
        reviewer: action == 'submit' ? _reviewer : null,
        note: action == 'requestChanges' ? _changesNote.trim() : null,
      );
      if (!mounted) return;
      setState(() {
        _workflow = next;
        if (action == 'requestChanges') _changesNote = '';
        if (action == 'schedule' || action == 'cancelSchedule') _scheduleAt = null;
      });
      final String? preview = next.preview;
      if (action == 'preview' && preview != null) {
        (widget.openInNewTab ??
            (String url) => dvOpenUrl(url, newTab: true))(preview);
        return;
      }
      widget.onWorkflowState?.call(next.key, next.state);
      widget.onSaved(next.record);
    } on _DVStudioFormProblem catch (problem) {
      if (mounted) setState(() => _error = problem.message);
    } on DVStudioRemoteError catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _fieldProblems = error.fields;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// The person's time zone as Studio names it beside a time:
  /// `UTC+01:00 (CET)`.
  static String _zoneOf(DateTime at) {
    final Duration offset = at.timeZoneOffset;
    final String sign = offset.isNegative ? '-' : '+';
    final String hours = offset.inHours.abs().toString().padLeft(2, '0');
    final String minutes =
        (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    final String name = at.timeZoneName;
    return 'UTC$sign$hours:$minutes'
        '${name.isEmpty || name.startsWith('UTC') || name.startsWith('GMT') ? '' : ' ($name)'}';
  }

  static const List<String> _months = <String>[
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// [at] as a person reads it: `30 Dec 2026, 09:00`.
  static String _momentOf(DateTime at) =>
      '${at.day} ${_months[at.month - 1]} ${at.year}, '
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

  /// [stamp], an instant the server sent, in the person's own time zone.
  static String _localMoment(Object? stamp) {
    final DateTime? at = DateTime.tryParse('${stamp ?? ''}')?.toLocal();
    return at == null ? '$stamp' : '${_momentOf(at)} ${_zoneOf(at)}';
  }

  /// The date, then the time, from the platform's own pickers: a calendar
  /// that is keyboard-usable and can switch to typed entry, then a clock
  /// that can too. Nothing is sent until Schedule is pressed.
  Future<void> _pickScheduleAt() async {
    final DateTime now = DateTime.now();
    final DateTime start = _scheduleAt ?? now.add(const Duration(days: 1));
    final DateTime? day = await showDatePicker(
      context: context,
      initialDate: start,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
      helpText: 'Publish on',
    );
    if (day == null || !mounted) return;
    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: _scheduleAt == null
          ? const TimeOfDay(hour: 9, minute: 0)
          : TimeOfDay.fromDateTime(_scheduleAt!),
      helpText: 'Publish at, your time: ${_zoneOf(day)}',
    );
    if (time == null || !mounted) return;
    setState(() => _scheduleAt =
        DateTime(day.year, day.month, day.day, time.hour, time.minute));
  }

  /// The record's state, the note a reviewer left, what the open version
  /// changes: what the workflow says about this record.
  List<Widget> _workflowPanel() {
    final DVStudioWorkflowRecord? record = _workflow;
    if (_isNew) {
      return <Widget>[
        DVStudioStyle.caption(
          'A new ${widget.model.model} starts as a draft. Nothing is published '
          'until it is reviewed and approved.',
        ),
        const SizedBox(height: DVStudioStyle.space3),
      ];
    }
    if (record == null) {
      return <Widget>[DVStudioStyle.caption('Reading the workflow…')];
    }
    final Map<String, Object?>? current = record.versions.firstOrNull;
    final Map<String, Object?>? note = record.note;
    return <Widget>[
      Row(
        key: const ValueKey<String>('dv-studio-workflow-state'),
        children: <Widget>[
          DVStudioStyle.overline('State'),
          const SizedBox(width: DVStudioStyle.space2),
          DVStudioStyle.badge(
            dvStudioWorkflowStateLabel(record.state),
            tone: record.live ? DVStudioStyle.success : DVStudioStyle.muted,
          ),
        ],
      ),
      const SizedBox(height: DVStudioStyle.space1),
      DVStudioStyle.caption(record.live
          ? 'Published: this is what visitors see.'
          : 'Not published: visitors do not see this record.'),
      if (current?['scheduledAt'] != null)
        DVStudioStyle.caption(
            'Publishes at ${_localMoment(current!['scheduledAt'])}.'),
      if (current?['reviewer'] != null && record.state == 'review')
        DVStudioStyle.caption(current!['reviewer'] == 'studio'
            ? 'Waiting for anyone on the team to review it.'
            : 'Waiting for ${record.nameOf(current['reviewer'])} to review it.'),
      if (note != null) ...<Widget>[
        const SizedBox(height: DVStudioStyle.space3),
        Semantics(
          container: true,
          child: Container(
            key: const ValueKey<String>('dv-studio-workflow-note'),
            padding: const .all(DVStudioStyle.space3),
            decoration: BoxDecoration(
              color: DVStudioStyle.canvas,
              border: Border.all(color: DVStudioStyle.warning),
              borderRadius: .circular(DVStudioStyle.radiusSmall),
            ),
            child: Column(
              crossAxisAlignment: .stretch,
              children: <Widget>[
                DVStudioStyle.overline('Changes requested'),
                DVStudioStyle.caption(
                    'by ${note['byName'] ?? note['by'] ?? 'a reviewer'}'),
                const SizedBox(height: DVStudioStyle.space1),
                DVStudioStyle.body('${note['text']}'),
              ],
            ),
          ),
        ),
      ],
      if (record.diff.isNotEmpty) ...<Widget>[
        const SizedBox(height: DVStudioStyle.space3),
        _workflowDiff(record),
      ],
      const SizedBox(height: DVStudioStyle.space3),
    ];
  }

  /// What the open version changes, field by field: the value before and
  /// after, each read as one sentence by a screen reader.
  Widget _workflowDiff(DVStudioWorkflowRecord record) {
    String shown(Object? value) => value == null
        ? '(empty)'
        : value is String
            ? (value.isEmpty ? '(empty)' : value)
            : jsonEncode(value);
    final bool fresh = record.diffAgainst == 'nothing';
    return Column(
      key: const ValueKey<String>('dv-studio-workflow-diff'),
      crossAxisAlignment: .stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: DVStudioStyle.heading(fresh
              ? 'Not published yet: every value is new'
              : 'Changes from the published version'),
        ),
        const SizedBox(height: DVStudioStyle.space2),
        for (final Map<String, Object?> change in record.diff)
          Padding(
            padding: const .only(bottom: DVStudioStyle.space2),
            child: Semantics(
              container: true,
              label: fresh
                  ? '${_fieldLabel('${change['field']}')}: "${shown(change['after'])}"'
                  : '${_fieldLabel('${change['field']}')}: was "${shown(change['before'])}", '
                      'now "${shown(change['after'])}"',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: .stretch,
                children: <Widget>[
                  DVStudioStyle.overline(_fieldLabel('${change['field']}')),
                  if (!fresh)
                    DVStudioStyle.body('Before: ${shown(change['before'])}',
                        color: DVStudioStyle.danger),
                  DVStudioStyle.body(
                      '${fresh ? 'Value' : 'After'}: ${shown(change['after'])}',
                      color: DVStudioStyle.success),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// What the workflow lets the signed-in person do with this record now.
  DVStudioWorkflowAction _choice(String name) => _isNew
      ? (allowed: name == 'draft', reason: null)
      : _workflow?.actions[name] ??
          (allowed: false, reason: 'Reading the workflow…');

  /// Steps that belong to one moment only -- sending a version back,
  /// cancelling a schedule -- shown only then, rather than greyed out
  /// through every other state.
  static const Set<String> _hiddenUnlessAllowed = <String>{
    'requestChanges',
    'cancelSchedule',
  };

  List<(String, String, IconData)> get _shownActions =>
      _isNew ? _workflowActions.sublist(0, 1) : _workflowActions;

  /// The reviewer, the note for sending a version back, the schedule's date
  /// and time, and why each step that is not available now is not: in the
  /// form, where it scrolls with the record.
  List<Widget> _workflowSteps() {
    if (_isNew) return const <Widget>[];
    final DVStudioWorkflowRecord? record = _workflow;
    final List<Widget> reasons = <Widget>[
      for (final (String name, String label, IconData _) in _shownActions)
        if (!_choice(name).allowed && _choice(name).reason != null &&
            !_hiddenUnlessAllowed.contains(name))
          DVStudioStyle.caption('$label: ${_choice(name).reason}'),
    ];
    final DateTime? at = _scheduleAt;
    final String zone = _zoneOf(at ?? DateTime.now());
    const String anyone = 'Anyone on the team';
    final Map<String, String> reviewers = <String, String>{
      for (final ({String id, String? email}) r
          in record?.reviewers ?? const <({String id, String? email})>[])
        r.email ?? r.id: r.id,
    };
    String? reviewerLabel() {
      for (final MapEntry<String, String> entry in reviewers.entries) {
        if (entry.value == _reviewer) return entry.key;
      }
      return null;
    }

    return <Widget>[
      if (_choice('submit').allowed) ...<Widget>[
        const SizedBox(height: DVStudioStyle.space2),
        DVStudioStyle.overline('Reviewer'),
        const SizedBox(height: DVStudioStyle.space1),
        _DVStudioSelect(
          key: const ValueKey<String>('dv-studio-workflow-reviewer'),
          value: reviewerLabel() ?? anyone,
          options: <String>[anyone, ...reviewers.keys],
          semanticLabel: 'Reviewer',
          onChanged: (String picked) =>
              setState(() => _reviewer = reviewers[picked]),
        ),
        const SizedBox(height: DVStudioStyle.space1),
        DVStudioStyle.caption(
            'They are notified when you submit it for review.',
            color: DVStudioStyle.faint),
      ],
      if (_choice('requestChanges').allowed) ...<Widget>[
        const SizedBox(height: DVStudioStyle.space2),
        DVStudioStyle.overline('What should change'),
        const SizedBox(height: DVStudioStyle.space1),
        KeyedSubtree(
          key: const ValueKey<String>('dv-studio-workflow-note-input'),
          child: DVStudioTextInput(
            value: _changesNote,
            placeholder: 'Tell the author what to change',
            semanticLabel: 'What should change',
            icon: Icons.notes,
            onChanged: (String value) => _changesNote = value,
          ),
        ),
        const SizedBox(height: DVStudioStyle.space1),
        DVStudioStyle.caption(
            'Request changes sends it back to draft with this note.',
            color: DVStudioStyle.faint),
      ],
      if (_choice('schedule').allowed) ...<Widget>[
        const SizedBox(height: DVStudioStyle.space2),
        DVStudioStyle.overline('Schedule for'),
        const SizedBox(height: DVStudioStyle.space1),
        DVStudioControl(
          key: const ValueKey<String>('dv-studio-workflow-at'),
          label: at == null
              ? 'Pick date and time'
              : '${_momentOf(at)} $zone',
          icon: Icons.event_outlined,
          enabled: !_saving,
          onTap: () => unawaited(_pickScheduleAt()),
        ),
        const SizedBox(height: DVStudioStyle.space1),
        DVStudioStyle.caption('Times are in your time zone, $zone.',
            color: DVStudioStyle.faint),
      ],
      if (record?.preview case final String link) ...<Widget>[
        const SizedBox(height: DVStudioStyle.space2),
        DVStudioStyle.caption(
            'Preview opened in a new tab, for the next hour: $link'),
      ],
      if (reasons.isNotEmpty) ...<Widget>[
        const SizedBox(height: DVStudioStyle.space3),
        DVStudioStyle.overline('Not available now'),
        const SizedBox(height: DVStudioStyle.space1),
        ...reasons,
      ],
    ];
  }

  /// The workflow's steps, as the form's buttons: the ones the person can
  /// take now, and the rest beside them, disabled with their reason above.
  List<Widget> _workflowFooter() => <Widget>[
        Wrap(
          spacing: DVStudioStyle.space2,
          runSpacing: DVStudioStyle.space2,
          children: <Widget>[
            for (final (String name, String label, IconData icon)
                in _shownActions)
              if (_choice(name).allowed || !_hiddenUnlessAllowed.contains(name))
                DVStudioControl(
                  key: ValueKey<String>('dv-studio-workflow-$name'),
                  label: label,
                  icon: icon,
                  primary: name == 'publish' || (name == 'draft' && _isNew),
                  enabled: !_saving && _choice(name).allowed,
                  onTap: () => unawaited(_act(name)),
                ),
          ],
        ),
      ];

  Widget _workflowHistory() {
    final DVStudioWorkflowRecord? record = _workflow;
    if (record == null) return const SizedBox.shrink();
    return Column(
      key: const ValueKey<String>('dv-studio-workflow-history'),
      crossAxisAlignment: .stretch,
      children: <Widget>[
        const SizedBox(height: DVStudioStyle.space4),
        DVStudioStyle.heading('Version history'),
        const SizedBox(height: DVStudioStyle.space2),
        for (final Map<String, Object?> version in record.versions)
          Padding(
            padding: const .only(bottom: DVStudioStyle.space2),
            child: Column(
              crossAxisAlignment: .stretch,
              children: <Widget>[
                DVStudioStyle.body(
                  'Version ${version['number']} · '
                  '${dvStudioWorkflowStateLabel('${version['state']}')} · '
                  'by ${record.nameOf(version['author'])}',
                ),
                if (version['approvedBy'] != null)
                  DVStudioStyle.caption('Approved by ${record.nameOf(version['approvedBy'])}'),
                if (version['publishedAt'] != null)
                  DVStudioStyle.caption(
                      'Published ${version['publishedAt']} by ${record.nameOf(version['publishedBy'])}'),
              ],
            ),
          ),
        const SizedBox(height: DVStudioStyle.space2),
        DVStudioStyle.overline('Changes'),
        const SizedBox(height: DVStudioStyle.space1),
        for (final Map<String, Object?> move in record.history.reversed)
          DVStudioStyle.caption(
            'Version ${move['version']}: '
            '${dvStudioWorkflowStateLabel('${move['to']}')}'
            '${move['actor'] == null ? '' : ' by ${record.nameOf(move['actor'])}'} · ${move['at']}',
          ),
      ],
    );
  }

  static Object? _initial(DVStudioField field, Object? value) {
    if (field.baseType == 'bool') return value == true;
    if (value == null) return field.isCollection ? '' : null;
    if (field.isCollection) {
      return const JsonEncoder.withIndent('  ').convert(value);
    }
    return '$value';
  }

  /// The draft as values the backend stores, only for fields that changed
  /// -- or every filled field, for a new record.
  Map<String, Object?> _changes() {
    final Map<String, Object?> changes = <String, Object?>{};
    for (final DVStudioField field in widget.model.formFields) {
      if (field.writeOnly) {
        // Sent only when something was typed: empty keeps what is stored.
        final String typed = '${_draft[field.name] ?? ''}';
        if (typed.isNotEmpty) changes[field.name] = typed;
        continue;
      }
      if (!field.editable) continue;
      if (!_isNew && field.name == widget.model.key) continue;
      final Object? typed = _typed(field, _draft[field.name]);
      final Object? before = widget.record.values[field.name];
      if (_isNew) {
        if (typed != null) changes[field.name] = typed;
      } else if (jsonEncode(typed) != jsonEncode(before) &&
          '$typed' != '$before') {
        changes[field.name] = typed;
      }
    }
    return changes;
  }

  Object? _typed(DVStudioField field, Object? draft) {
    if (_empty.contains(field.name)) return null;
    if (field.baseType == 'bool') return draft == true;
    final String text = '${draft ?? ''}'.trim();
    if (field.isCollection) {
      if (text.isEmpty) return field.nullable ? null : (field.baseType.startsWith('Map') ? <String, Object?>{} : <Object?>[]);
      try {
        return jsonDecode(text);
      } on FormatException {
        throw _DVStudioFormProblem('${_fieldLabel(field.name)} is not valid JSON.');
      }
    }
    if (text.isEmpty) return field.baseType == 'String' && !field.nullable ? '' : null;
    switch (field.baseType) {
      case 'int':
        return int.tryParse(text) ?? text;
      case 'double':
      case 'num':
        return num.tryParse(text) ?? text;
    }
    return '${draft ?? ''}';
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
      _fieldProblems = const <String, String>{};
      _conflict = false;
    });
    try {
      final DVStudioRecordData saved = _isNew
          ? await widget.client.create(widget.model.model, _changes())
          : await widget.client
              .update(widget.model.model, widget.record, _changes());
      widget.onSaved(saved);
    } on _DVStudioFormProblem catch (problem) {
      // Caught before anything is sent: a value the form cannot read is not
      // the server's to refuse.
      if (mounted) setState(() => _error = problem.message);
    } on DVStudioRemoteError catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _fieldProblems = error.fields;
          _conflict = error.status == 409;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    try {
      await widget.client.delete(widget.model.model, widget.record);
      widget.onDeleted(widget.record.key);
    } on DVStudioRemoteError catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _conflict = error.status == 409;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.panelHeader(
          title: _isNew ? 'New ${widget.model.model}' : widget.record.key,
          subtitle: _isNew || widget.model.workflow
              ? null
              : 'version ${widget.record.version}',
          actions: <Widget>[
            DVStudioIconButton(
              icon: Icons.close,
              tooltip: 'Close',
              onTap: widget.onClose,
            ),
          ],
        ),
        Expanded(
          child: ListView(
            padding: const .all(DVStudioStyle.space4),
            children: <Widget>[
              if (widget.model.workflow) ..._workflowPanel(),
              for (final DVStudioField field in widget.model.formFields)
                Padding(
                  padding: const .only(bottom: DVStudioStyle.space3),
                  child: Column(
                    crossAxisAlignment: .stretch,
                    children: <Widget>[
                      Row(children: <Widget>[
                        Expanded(child: DVStudioStyle.overline(_fieldLabel(field.name))),
                        if (field.nullable &&
                            field.editable &&
                            field.baseType != 'bool' &&
                            !(!_isNew && field.name == widget.model.key)) ...<Widget>[
                          GestureDetector(
                            key: ValueKey<String>(
                                'dv-studio-field-${field.name}-empty'),
                            onTap: () => setState(() {
                              if (!_empty.remove(field.name)) {
                                _empty.add(field.name);
                              }
                            }),
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: Row(children: <Widget>[
                                Icon(
                                  _empty.contains(field.name)
                                      ? Icons.check_box
                                      : Icons.check_box_outline_blank,
                                  size: 14,
                                  color: _empty.contains(field.name)
                                      ? DVStudioStyle.accent
                                      : DVStudioStyle.faint,
                                ),
                                const SizedBox(width: 3),
                                DVStudioStyle.caption('Empty',
                                    color: DVStudioStyle.muted),
                              ]),
                            ),
                          ),
                          const SizedBox(width: DVStudioStyle.space2),
                        ],
                        Flexible(
                          child: Text(
                            // What the field holds, as the designer names it:
                            // Text, Whole number, Choice. A person who never
                            // wrote a type reads "String?" as a typo.
                            _dvStudioFieldCaption(field),
                            maxLines: 1,
                            softWrap: false,
                            overflow: .ellipsis,
                            style: const TextStyle(
                                fontSize: 12, color: DVStudioStyle.faint),
                          ),
                        ),
                      ]),
                      const SizedBox(height: DVStudioStyle.space1),
                      _control(field),
                      if (_fieldProblems[field.name] case final String problem)
                        Padding(
                          key: ValueKey<String>('dv-studio-field-${field.name}-problem'),
                          padding: const .only(top: DVStudioStyle.space1),
                          child: DVStudioStyle.caption(problem,
                              color: DVStudioStyle.danger),
                        ),
                    ],
                  ),
                ),
              if (widget.model.fields
                  .any((DVStudioField f) => f.sensitive && !f.writeOnly))
                DVStudioStyle.caption(
                  'Some sensitive fields are not shown or written here.',
                  color: DVStudioStyle.faint,
                ),
              if (_error != null && _conflict) ...<Widget>[
                const SizedBox(height: DVStudioStyle.space3),
                if (_conflict)
                  Padding(
                    padding: const .only(top: DVStudioStyle.space2),
                    child: DVStudioControl(
                      label: 'Reload records',
                      enabled: true,
                      onTap: widget.onReload,
                      icon: Icons.refresh,
                    ),
                  ),
              ],
              if (widget.model.workflow) ..._workflowSteps(),
              if (widget.model.workflow) _workflowHistory(),
            ],
          ),
        ),
        Container(
          padding: const .all(DVStudioStyle.space3),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: DVStudioStyle.line)),
          ),
          child: widget.model.workflow
              ? Column(
                  crossAxisAlignment: .stretch,
                  mainAxisSize: .min,
                  children: <Widget>[
                    ?_problem(),
                    ..._workflowFooter(),
                  ],
                )
              : Column(
                  crossAxisAlignment: .stretch,
                  mainAxisSize: .min,
                  children: <Widget>[
                    ?_problem(),
                    Row(
            children: <Widget>[
              if (!_isNew)
                DVStudioControl(
                  key: const ValueKey<String>('dv-studio-record-delete'),
                  label: 'Delete',
                  enabled: true,
                  onTap: () => unawaited(_delete()),
                  icon: Icons.delete_outline,
                ),
              const Spacer(),
              DVStudioControl(
                key: const ValueKey<String>('dv-studio-record-save'),
                label: _saving ? 'Saving…' : (_isNew ? 'Create' : 'Save'),
                enabled: !_saving,
                onTap: _saving ? null : () => unawaited(_save()),
                primary: true,
              ),
            ],
          ),
                  ],
                ),
        ),
      ],
    );
  }

  /// Why the last save or step was refused, beside the buttons that were
  /// pressed -- not at the end of a long form, out of sight -- and read out
  /// by a screen reader the moment it appears.
  Widget? _problem() {
    final String? problem = _error;
    if (problem == null) return null;
    return Padding(
      key: const ValueKey<String>('dv-studio-form-problem'),
      padding: const .only(bottom: DVStudioStyle.space2),
      child: Semantics(
        liveRegion: true,
        container: true,
        label: problem,
        excludeSemantics: true,
        child: DVStudioStyle.body(problem, color: DVStudioStyle.danger),
      ),
    );
  }

  Widget _control(DVStudioField field) {
    final Key key = ValueKey<String>('dv-studio-field-${field.name}');
    if (field.writeOnly) {
      return Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          KeyedSubtree(
            key: key,
            child: DVStudioTextInput(
              obscureText: true,
              onChanged: (String value) => _draft[field.name] = value,
            ),
          ),
          if (!_isNew) ...<Widget>[
            const SizedBox(height: DVStudioStyle.space1),
            DVStudioStyle.caption('Leave empty to keep the current value',
                color: DVStudioStyle.faint),
          ],
        ],
      );
    }
    final bool locked =
        !field.editable || (!_isNew && field.name == widget.model.key);
    if (!locked && _empty.contains(field.name)) {
      return _readOnly(key, 'empty');
    }
    if (field.baseType == 'bool' && !locked) {
      return Align(
        alignment: .centerLeft,
        child: Switch(
          key: key,
          value: _draft[field.name] == true,
          activeThumbColor: DVStudioStyle.accent,
          onChanged: (bool value) =>
              setState(() => _draft[field.name] = value),
        ),
      );
    }
    if (locked) {
      return _readOnly(
          key, _cellText(field, widget.record.values[field.name]));
    }
    final List<String>? options = field.options;
    if (options != null) {
      return _DVStudioSelect(
        key: key,
        value: _draft[field.name] as String?,
        options: options,
        onChanged: (String value) =>
            setState(() => _draft[field.name] = value),
      );
    }
    final String? relation = field.relation;
    if (relation != null) {
      return _DVStudioRelationSelect(
        key: key,
        client: widget.client,
        model: widget.model.module == null
            ? relation
            : '${widget.model.module}.$relation',
        fallbackModel: relation,
        value: _draft[field.name] as String?,
        onChanged: (String value) =>
            setState(() => _draft[field.name] = value),
      );
    }
    if (field.baseType == 'String' && dvStudioFieldHoldsFile(field.name)) {
      // A text field that holds a picture or a file by its address: chosen
      // from the Media library as well as typed.
      return Row(
        key: key,
        children: <Widget>[
          Expanded(
            child: DVStudioTextInput(
              key: ValueKey<String>(
                  'dv-studio-field-${field.name}-text-${_mediaPicks[field.name] ?? 0}'),
              value: '${_draft[field.name] ?? ''}',
              placeholder: field.nullable ? 'empty' : null,
              onChanged: (String value) => _draft[field.name] = value,
            ),
          ),
          const SizedBox(width: DVStudioStyle.space1),
          DVStudioMediaChooseButton(
            key: ValueKey<String>('dv-studio-field-${field.name}-media'),
            imagesOnly: false,
            // The address, and the picture's width and height from the file
            // where the record keeps them (dvStudioMediaPickValues).
            onChosen: (DVStudioMediaItem file) => setState(() {
              final Map<String, Object?> picked =
                  dvStudioMediaPickValues(widget.model.formFields, field.name, file);
              for (final MapEntry<String, Object?> entry in picked.entries) {
                _draft[entry.key] = entry.key == field.name ? entry.value : '${entry.value}';
                _empty.remove(entry.key);
                _mediaPicks[entry.key] = (_mediaPicks[entry.key] ?? 0) + 1;
              }
            }),
          ),
        ],
      );
    }
    if (field.isCollection) {
      return KeyedSubtree(
        key: key,
        child: TextFormField(
          initialValue: '${_draft[field.name] ?? ''}',
          minLines: 3,
          maxLines: 10,
          style: const TextStyle(
              fontSize: 12, fontFamily: 'monospace', color: DVStudioStyle.ink),
          decoration: InputDecoration(
            isDense: true,
            hintText: field.baseType.startsWith('Map') ? '{ }' : '[ ]',
            contentPadding: const .all(10),
            border: OutlineInputBorder(
              borderRadius: .circular(DVStudioStyle.radiusSmall),
              borderSide: const BorderSide(color: DVStudioStyle.lineStrong),
            ),
          ),
          onChanged: (String value) => _draft[field.name] = value,
        ),
      );
    }
    return KeyedSubtree(
      key: key,
      child: DVStudioTextInput(
        // Drawn afresh when a picture chosen from Media filled it.
        key: ValueKey<int>(_mediaPicks[field.name] ?? 0),
        value: '${_draft[field.name] ?? ''}',
        placeholder: field.baseType == 'DateTime'
            ? '2026-09-17T10:00:00Z'
            : field.nullable
                ? 'empty'
                : null,
        onChanged: (String value) => _draft[field.name] = value,
      ),
    );
  }

  Widget _readOnly(Key key, String text) => Container(
        key: key,
        height: 32,
        alignment: .centerLeft,
        padding: const .symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: DVStudioStyle.canvas,
          border: Border.all(color: DVStudioStyle.line),
          borderRadius: .circular(DVStudioStyle.radiusSmall),
        ),
        child: DVStudioStyle.body(text, color: DVStudioStyle.muted),
      );
}

/// What [field] holds, in the words the designer offers it in, and
/// whether it may be left empty.
String _dvStudioFieldCaption(DVStudioField field) {
  final String kind = field.options != null
      ? 'Choice'
      : field.relation != null
          ? 'Refers to ${field.relation}'
          : _dvStudioKindLabel(field.baseType);
  return field.nullable ? '$kind, optional' : kind;
}

/// A value the form could not turn into what the field holds.
class _DVStudioFormProblem implements Exception {
  const _DVStudioFormProblem(this.message);

  final String message;
}

/// A value chosen from a list, in a menu: reached with Tab, opened with
/// Enter or Space as a menu button is, ringed while it has the focus, and
/// named for a screen reader.
class _DVStudioSelect extends StatefulWidget {
  const _DVStudioSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.placeholder = 'Choose…',
    this.semanticLabel,
  });

  final String? value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final String placeholder;

  /// What the choice is, for a screen reader and the tooltip.
  final String? semanticLabel;

  @override
  State<_DVStudioSelect> createState() => _DVStudioSelectState();
}

class _DVStudioSelectState extends State<_DVStudioSelect> {
  bool _focused = false;

  Future<void> _open() async {
    final RenderObject? box = context.findRenderObject();
    final OverlayState? overlay = Overlay.maybeOf(context);
    final RenderObject? overlayBox = overlay?.context.findRenderObject();
    if (box is! RenderBox || overlayBox is! RenderBox) return;
    final Offset origin = box.localToGlobal(Offset.zero, ancestor: overlayBox);
    final String? picked = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        origin & box.size,
        Offset.zero & overlayBox.size,
      ),
      items: <PopupMenuItem<String>>[
        for (final String option in widget.options)
          PopupMenuItem<String>(value: option, child: Text(option)),
      ],
    );
    if (picked != null) widget.onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final String shown = widget.value ?? widget.placeholder;
    final String name = widget.semanticLabel == null
        ? shown
        : '${widget.semanticLabel}: $shown';
    // The name and the button go on the focus node itself, so the one node a
    // screen reader lands on is focusable, a button, and says what it picks.
    return DVStudioStyle.tooltip(
      name,
      FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowFocusHighlight: (bool on) => setState(() => _focused = on),
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (ActivateIntent _) {
                unawaited(_open());
                return null;
              },
            ),
          },
          child: Semantics(
            button: true,
            label: name,
            excludeSemantics: true,
            onTap: () => unawaited(_open()),
            child: GestureDetector(
            onTap: () => unawaited(_open()),
            child: Container(
              height: 32,
              padding: const .symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: DVStudioStyle.surface,
                border: Border.all(
                  color: _focused ? DVStudioStyle.accent : DVStudioStyle.lineStrong,
                  width: _focused ? 2 : 1,
                ),
                borderRadius: .circular(DVStudioStyle.radiusSmall),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: DVStudioStyle.body(
                      shown,
                      color: widget.value == null
                          ? DVStudioStyle.faint
                          : DVStudioStyle.ink,
                    ),
                  ),
                  const Icon(Icons.expand_more,
                      size: 16, color: DVStudioStyle.muted),
                ],
              ),
            ),
          ),
          ),
        ),
    );
  }
}

/// A reference, chosen from the related model's records by what each is
/// called -- its title -- with its key beside it, and searched by either.
///
/// Generic for every model: the title is the related model's own
/// [DVStudioModel.titleField], so `GalleryPhoto.album` lists albums by their
/// names and `Order.userSlug` lists users by theirs.
class _DVStudioRelationSelect extends StatefulWidget {
  const _DVStudioRelationSelect({
    super.key,
    required this.client,
    required this.model,
    required this.fallbackModel,
    required this.value,
    required this.onChanged,
  });

  final DVStudioClient client;

  /// The related model as a module's model names it, then as the
  /// application's.
  final String model;
  final String fallbackModel;
  final String? value;
  final ValueChanged<String> onChanged;

  @override
  State<_DVStudioRelationSelect> createState() =>
      _DVStudioRelationSelectState();
}

/// One record a reference can point at: its key and what it is called.
typedef _DVStudioRelationOption = ({String key, String title});
/// The related model [model] (as a module's model names it, then
/// [fallbackModel], as the application's) names, as the records a
/// reference can point at: each record's key and its title, the related
/// model's own [DVStudioModel.titleField], or its key when it has none.
/// Empty when neither name is a model this Studio may read.
///
/// One answer for the relation picker and the records table, so a
/// reference reads the same in the form and in the row.
Future<List<_DVStudioRelationOption>> _dvStudioRelationOptions(
  DVStudioClient client,
  String model,
  String fallbackModel, {
  List<DVStudioModel>? models,
}) async {
  List<DVStudioRecordData> records = const <DVStudioRecordData>[];
  String? read;
  for (final String name in <String>{model, fallbackModel}) {
    try {
      records = await client.records(name);
      read = name;
      break;
    } on DVStudioRemoteError {
      continue;
    }
  }
  // The related model's own description says which field is its title.
  DVStudioModel? related;
  if (read != null) {
    try {
      related = (models ?? await client.models())
          .where((DVStudioModel m) => m.model == read)
          .firstOrNull;
    } on Object {
      related = null;
    }
  }
  return <_DVStudioRelationOption>[
    for (final DVStudioRecordData record in records)
      (key: record.key, title: related?.titleOf(record) ?? record.key),
  ];
}

class _DVStudioRelationSelectState extends State<_DVStudioRelationSelect> {
  List<_DVStudioRelationOption>? _options;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final List<_DVStudioRelationOption> loaded =
        await _dvStudioRelationOptions(widget.client, widget.model, widget.fallbackModel);
    if (!mounted) return;
    final List<_DVStudioRelationOption> options = <_DVStudioRelationOption>[
      ...loaded,
    ]..sort((_DVStudioRelationOption a, _DVStudioRelationOption b) {
        final int byTitle =
            a.title.toLowerCase().compareTo(b.title.toLowerCase());
        return byTitle != 0 ? byTitle : a.key.compareTo(b.key);
      });
    setState(() => _options = options);
  }

  Future<void> _pick() async {
    final List<_DVStudioRelationOption> options =
        _options ?? const <_DVStudioRelationOption>[];
    final String? picked = await showDialog<String>(
      context: context,
      builder: (BuildContext dialog) => Dialog(
        backgroundColor: DVStudioStyle.surface,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
          child: _DVStudioRelationPicker(
            key: const ValueKey<String>('dv-studio-relation-picker'),
            noun: widget.fallbackModel,
            options: options,
            value: widget.value,
            onChoose: (String key) => Navigator.of(dialog).pop(key),
          ),
        ),
      ),
    );
    if (picked != null) widget.onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final String? value = widget.value;
    final String? title = value == null
        ? null
        : _options
            ?.where((_DVStudioRelationOption o) => o.key == value)
            .firstOrNull
            ?.title;
    final String label = value == null
        ? (_options == null ? 'Loading…' : 'Choose a ${widget.fallbackModel}')
        : (title ?? value);
    final String name = value == null
        ? 'Choose a ${widget.fallbackModel}'
        : 'Change the ${widget.fallbackModel}: now $label';
    return Semantics(
      button: true,
      label: name,
      excludeSemantics: true,
      child: Tooltip(
        message: name,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) => unawaited(_pick())),
          },
          child: GestureDetector(
            onTap: () => unawaited(_pick()),
            child: Container(
              height: 32,
              padding: const .symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: DVStudioStyle.surface,
                border: Border.all(color: DVStudioStyle.lineStrong),
                borderRadius: .circular(DVStudioStyle.radiusSmall),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: DVStudioStyle.body(
                      label,
                      color: value == null
                          ? DVStudioStyle.faint
                          : DVStudioStyle.ink,
                    ),
                  ),
                  // The key, quietly, when the title is not the key itself.
                  if (value != null && title != null && title != value)
                    Flexible(
                      child: Padding(
                        padding: const .only(left: DVStudioStyle.space2),
                        child: DVStudioStyle.caption(value),
                      ),
                    ),
                  const Icon(Icons.unfold_more,
                      size: 16, color: DVStudioStyle.muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The list a reference is chosen from: a search over titles and keys, then
/// a row per record, its title over its key.
class _DVStudioRelationPicker extends StatefulWidget {
  const _DVStudioRelationPicker({
    super.key,
    required this.noun,
    required this.options,
    required this.value,
    required this.onChoose,
  });

  final String noun;
  final List<_DVStudioRelationOption> options;
  final String? value;
  final ValueChanged<String> onChoose;

  @override
  State<_DVStudioRelationPicker> createState() =>
      _DVStudioRelationPickerState();
}

class _DVStudioRelationPickerState extends State<_DVStudioRelationPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final String query = _query.trim().toLowerCase();
    final List<_DVStudioRelationOption> shown = <_DVStudioRelationOption>[
      for (final _DVStudioRelationOption option in widget.options)
        if (query.isEmpty ||
            option.title.toLowerCase().contains(query) ||
            option.key.toLowerCase().contains(query))
          option,
    ];
    return Padding(
      padding: const .all(DVStudioStyle.space4),
      child: Column(
        mainAxisSize: .min,
        crossAxisAlignment: .stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: DVStudioStyle.body('Choose a ${widget.noun}'),
          ),
          const SizedBox(height: DVStudioStyle.space3),
          DVStudioTextInput(
            key: const ValueKey<String>('dv-studio-relation-search'),
            value: _query,
            placeholder: 'Search ${widget.options.length} ${widget.noun} records',
            semanticLabel: 'Search ${widget.noun} records by name or id',
            icon: Icons.search,
            onChanged: (String typed) => setState(() => _query = typed),
            onSubmitted: (_) {
              if (shown.length == 1) widget.onChoose(shown.single.key);
            },
          ),
          const SizedBox(height: DVStudioStyle.space3),
          Flexible(
            child: shown.isEmpty
                ? DVStudioStyle.caption(widget.options.isEmpty
                    ? 'No ${widget.noun} records yet.'
                    : 'No ${widget.noun} matches “${_query.trim()}”.')
                : ListView(
                    shrinkWrap: true,
                    children: <Widget>[
                      for (final _DVStudioRelationOption option in shown)
                        DVStudioListRow(
                          key: ValueKey<String>(
                              'dv-studio-relation-option-${option.key}'),
                          title: option.title,
                          // The id, second: there to tell two of the same
                          // name apart, not to read first.
                          subtitle: option.title == option.key
                              ? null
                              : option.key,
                          selected: option.key == widget.value,
                          onTap: () => widget.onChoose(option.key),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// One kind of node from the build's project graph, as a table.
class _DVStudioManifestSection extends StatefulWidget {
  const _DVStudioManifestSection({
    required this.client,
    required this.kind,
    required this.name,
    required this.title,
    required this.columns,
    this.object,
    this.onSelect,
  });

  final DVStudioClient client;
  final String kind;
  final String title;

  /// What a row of this screen is called in a URL: `<mount>/jobs/<name>` and
  /// `<mount>/queues/<name>` both name the thing, so a row's key and the
  /// address are the same word. Read off the first column, which is its name.
  final String name;

  /// Each column's key in the graph and its heading.
  final List<List<String>> columns;

  /// The row the address names, marked in the list.
  final String? object;

  /// Called with the row a person chose, so the address can follow.
  final void Function(String name)? onSelect;

  @override
  State<_DVStudioManifestSection> createState() =>
      _DVStudioManifestSectionState();
}

class _DVStudioManifestSectionState extends State<_DVStudioManifestSection> {
  late final Future<Map<String, Object?>> _manifest = widget.client.manifest();

  @override
  Widget build(BuildContext context) {
    return _loading<Map<String, Object?>>(_manifest,
        (Map<String, Object?> graph) {
      final List<Map<String, Object?>> rows = <Map<String, Object?>>[
        for (final Object? row
            in (graph[widget.kind] as List?) ?? const <Object?>[])
          if (row is Map) row.cast<String, Object?>(),
      ];
      return Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          DVStudioStyle.panelHeader(
            title: widget.title,
            subtitle: '${rows.length} in this build',
          ),
          Expanded(
            child: rows.isEmpty
                ? DVStudioStyle.emptyState(
                    icon: Icons.inbox_outlined,
                    title: 'No ${widget.title.toLowerCase()} in this build',
                  )
                : SingleChildScrollView(
                    padding: const .all(DVStudioStyle.space5),
                    child: _DVStudioTable(
                      headers: <String>[
                        for (final List<String> c in widget.columns) c[1],
                      ],
                      rows: <List<String>>[
                        for (final Map<String, Object?> row in rows)
                          <String>[
                            for (final List<String> c in widget.columns)
                              _cell(row[c[0]]),
                          ],
                      ],
                      rowKeys: <Key>[
                        for (final Map<String, Object?> row in rows)
                          ValueKey<String>(
                            'dv-studio-${widget.name}-${row['name']}'),
                      ],
                      // A row the address names is marked, and every row can
                      // be tapped to put itself in the address, so a task is
                      // linkable the same way a page and a model are.
                      selected: widget.object == null
                          ? null
                          : rows.indexWhere(
                              (Map<String, Object?> row) =>
                                  row['name'] == widget.object),
                      onTap: widget.onSelect == null
                          ? null
                          : (int index) => widget.onSelect!(
                              '${rows[index]['name']}'),
                    ),
                  ),
          ),
        ],
      );
    }, waiting: 'Loading the build manifest…');
  }
}

/// Every route the site answers, compiled and stored, as a table.
class _DVStudioSiteMapSection extends StatefulWidget {
  const _DVStudioSiteMapSection({required this.client});

  final DVStudioClient client;

  @override
  State<_DVStudioSiteMapSection> createState() =>
      _DVStudioSiteMapSectionState();
}

class _DVStudioSiteMapSectionState extends State<_DVStudioSiteMapSection> {
  late final Future<List<DVStudioSitePage>> _site = widget.client.site();

  @override
  Widget build(BuildContext context) {
    return _loading<List<DVStudioSitePage>>(_site,
        (List<DVStudioSitePage> pages) {
      final int compiled =
          pages.where((DVStudioSitePage p) => p.isCompiled).length;
      return Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          DVStudioStyle.panelHeader(
            title: 'Site map',
            subtitle: pages.length == 1
                ? '1 page'
                : '${pages.length} pages · $compiled in code',
          ),
          Expanded(
            child: pages.isEmpty
                ? DVStudioStyle.emptyState(
                    icon: Icons.inbox_outlined,
                    title: 'No pages yet',
                    message: 'A page written in lib/pages, or one made in '
                        'Pages, is listed here.',
                  )
                : SingleChildScrollView(
                    padding: const .all(DVStudioStyle.space5),
                    child: _DVStudioTable(
                      headers: const <String>[
                        'Address',
                        'Kind',
                        'Page',
                        'File',
                      ],
                      rowKeys: <Key>[
                        for (final DVStudioSitePage page in pages)
                          ValueKey<String>('dv-studio-sitemap-${page.path}'),
                      ],
                      rows: <List<String>>[
                        for (final DVStudioSitePage page in pages)
                          <String>[
                            page.path,
                            dvStudioPageKindLabel(page),
                            page.title ?? page.page ?? 'No title',
                            page.source ?? 'Stored in Studio',
                          ],
                      ],
                    ),
                  ),
          ),
        ],
      );
    }, waiting: 'Loading the site…');
  }
}

/// The build's queues: what waits, what died and why, and the two things an
/// operator can do about a dead letter.
class _DVStudioQueuesSection extends StatefulWidget {
  const _DVStudioQueuesSection({
    required this.client,
    this.queue,
    this.onSelect,
  });

  final DVStudioClient client;

  /// The queue the address names, opened once the list is read.
  final String? queue;

  /// Called with the queue a person chose, so the address can follow.
  final void Function(String name)? onSelect;

  @override
  State<_DVStudioQueuesSection> createState() => _DVStudioQueuesSectionState();
}

class _DVStudioQueuesSectionState extends State<_DVStudioQueuesSection> {
  List<Map<String, Object?>>? _queues;
  String? _open;
  String? _error;
  String? _notice;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(_DVStudioQueuesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The address moved to another queue: open it rather than keep the one
    // the person was already reading.
    if (widget.queue != oldWidget.queue && widget.queue != null) {
      _open = widget.queue;
    }
  }

  Future<void> _load() async {
    try {
      final List<Map<String, Object?>> queues = await widget.client.queues();
      if (!mounted) return;
      setState(() {
        _queues = queues;
        _error = null;
        // The queue the address names, or the first queue with something
        // dead in it, which is what somebody opening this is most likely here
        // for. A queue this build has no list of yet still keeps its address:
        // the detail pane says it is not here rather than the screen changing.
        final Map<String, Object?>? named = widget.queue == null
            ? null
            : queues
                .where((Map<String, Object?> q) => q['name'] == widget.queue)
                .firstOrNull;
        final String? here = named == null ? null : '${named['name']}';
        _open ??= here ??
            (queues.firstWhere(
              (Map<String, Object?> q) => _jobs(q, 'deadLetters').isNotEmpty,
              orElse: () => queues.isEmpty
                  ? const <String, Object?>{}
                  : queues.first,
            )['name'] as String?);
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  static List<Map<String, Object?>> _jobs(Map<String, Object?> queue, String kind) =>
      <Map<String, Object?>>[
        for (final Object? job in (queue[kind] as List?) ?? const <Object?>[])
          if (job is Map) job.cast<String, Object?>(),
      ];

  Future<void> _act(String id, {required bool retry}) async {
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      if (retry) {
        await widget.client.retryJob(id);
      } else {
        await widget.client.discardJob(id);
      }
      if (mounted) {
        setState(() => _notice = retry
            ? 'Job $id is back on its queue.'
            : 'Job $id was discarded.');
      }
      await _load();
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _notice = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, Object?>>? queues = _queues;
    if (queues == null) {
      return _error == null
          ? DVStudioStyle.placeholder('Loading queues…')
          : DVStudioStyle.emptyState(
              icon: Icons.cloud_off_outlined,
              title: 'The server did not answer',
              message: '$_error',
            );
    }
    final Map<String, Object?>? open = queues
        .where((Map<String, Object?> q) => q['name'] == _open)
        .firstOrNull;
    return DVStudioStyle.panes(
      listWidth: 220,
      list: Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          DVStudioStyle.panelHeader(
              title: 'Queue', subtitle: '${queues.length}'),
          const SizedBox(height: DVStudioStyle.space2),
          for (final Map<String, Object?> queue in queues)
            DVStudioListRow(
              key: ValueKey<String>('dv-studio-queue-${queue['name']}'),
              title: '${queue['name']}',
              subtitle: '${_jobs(queue, 'pending').length} waiting · '
                  '${_jobs(queue, 'deadLetters').length} failed',
              icon: Icons.inbox_outlined,
              selected: queue['name'] == _open,
              trailing: _jobs(queue, 'deadLetters').isEmpty
                  ? null
                  : DVStudioStyle.dot(DVStudioStyle.danger),
              onTap: () {
                setState(() => _open = '${queue['name']}');
                widget.onSelect?.call('${queue['name']}');
              },
            ),
        ],
      ),
      detail: open == null
          ? DVStudioStyle.placeholder('Choose a queue.')
          : _detail(open),
    );
  }

  Widget _detail(Map<String, Object?> queue) {
    final List<Map<String, Object?>> pending = _jobs(queue, 'pending');
    final List<Map<String, Object?>> dead = _jobs(queue, 'deadLetters');
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.panelHeader(
          title: '${queue['name']}',
          subtitle: '${pending.length} waiting, ${dead.length} failed',
          actions: <Widget>[
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-queues-refresh'),
              icon: Icons.refresh,
              tooltip: 'Refresh',
              onTap: () => unawaited(_load()),
            ),
          ],
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const .all(DVStudioStyle.space5),
            child: Column(
              crossAxisAlignment: .stretch,
              children: <Widget>[
                if (queue['unreadable'] != null) ...<Widget>[
                  DVStudioStyle.body(
                      'This queue\'s broker cannot list its jobs: '
                      '${queue['unreadable']}',
                      color: DVStudioStyle.warning),
                  const SizedBox(height: DVStudioStyle.space4),
                ],
                if (_notice != null) ...<Widget>[
                  DVStudioStyle.body(_notice!, color: DVStudioStyle.muted),
                  const SizedBox(height: DVStudioStyle.space4),
                ],
                DVStudioStyle.overline('Failed'),
                const SizedBox(height: DVStudioStyle.space2),
                if (dead.isEmpty)
                  DVStudioStyle.caption('No failed jobs.')
                else
                  for (final Map<String, Object?> job in dead)
                    Padding(
                      padding:
                          const EdgeInsets.only(bottom: DVStudioStyle.space3),
                      child: _deadLetter(job),
                    ),
                const SizedBox(height: DVStudioStyle.space5),
                DVStudioStyle.overline('Waiting'),
                const SizedBox(height: DVStudioStyle.space2),
                if (pending.isEmpty)
                  DVStudioStyle.caption('Nothing waiting.')
                else
                  _DVStudioTable(
                    headers: const <String>[
                      'Job',
                      'Type',
                      'Attempts',
                      'Queued',
                    ],
                    fitColumns: const <int>{2, 3},
                    rows: <List<String>>[
                      for (final Map<String, Object?> job in pending)
                        <String>[
                          _cell(job['id']),
                          _cell(job['type']),
                          '${job['attempts']}/${job['maxAttempts']}',
                          _momentText(job['createdAt']),
                        ],
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _deadLetter(Map<String, Object?> job) {
    final String id = '${job['id']}';
    return DVStudioStyle.card(
      child: Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.error_outline,
                  size: 16, color: DVStudioStyle.danger),
              const SizedBox(width: DVStudioStyle.space2),
              Expanded(
                child: Column(
                  crossAxisAlignment: .start,
                  children: <Widget>[
                    DVStudioStyle.body(id),
                    DVStudioStyle.caption(
                      '${_cell(job['type'])} · gave up after '
                      '${job['attempts']} of ${job['maxAttempts']} · '
                      '${_momentText(job['createdAt'])}',
                    ),
                  ],
                ),
              ),
              DVStudioControl(
                key: ValueKey<String>('dv-studio-job-discard-$id'),
                label: 'Discard',
                enabled: !_busy,
                onTap: _busy ? null : () => unawaited(_act(id, retry: false)),
                icon: Icons.delete_outline,
              ),
              const SizedBox(width: DVStudioStyle.space2),
              DVStudioControl(
                key: ValueKey<String>('dv-studio-job-retry-$id'),
                label: 'Retry',
                enabled: !_busy,
                onTap: _busy ? null : () => unawaited(_act(id, retry: true)),
                primary: true,
                icon: Icons.replay,
              ),
            ],
          ),
          const SizedBox(height: DVStudioStyle.space2),
          // Why it died is why anybody is here: retrying blind is guessing.
          DVStudioStyle.body(
            '${job['lastError'] ?? 'Failed with no recorded error.'}',
            color: DVStudioStyle.danger,
          ),
        ],
      ),
    );
  }
}

/// A moment the server sent as ISO 8601, as tables show one.
String _momentText(Object? value) {
  final DateTime? at = DateTime.tryParse('${value ?? ''}');
  return at == null ? _cell(value) : _formatMoment(at);
}

/// The cache tags the backend holds, what each covers, and revalidation.
class _DVStudioCacheSection extends StatefulWidget {
  const _DVStudioCacheSection({required this.client});

  final DVStudioClient client;

  @override
  State<_DVStudioCacheSection> createState() => _DVStudioCacheSectionState();
}

class _DVStudioCacheSectionState extends State<_DVStudioCacheSection> {
  List<Map<String, Object?>>? _tags;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final List<Map<String, Object?>> tags = await widget.client.cacheTags();
      if (mounted) {
        setState(() {
          _tags = tags;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _revalidate(String tag) async {
    try {
      final List<String> dropped = await widget.client.revalidateTag(tag);
      if (!mounted) return;
      // The count is the point: revalidating a tag that covered nothing looks
      // the same as one that cleared a hundred entries.
      setState(() => _notice = 'Revalidated $tag: ${dropped.length} '
          '${dropped.length == 1 ? 'key' : 'keys'} dropped.');
      await _load();
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _notice = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, Object?>>? tags = _tags;
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.panelHeader(
          title: 'Cache tags',
          subtitle: tags == null ? null : '${tags.length} on this server',
          actions: <Widget>[
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-cache-refresh'),
              icon: Icons.refresh,
              tooltip: 'Refresh',
              onTap: () => unawaited(_load()),
            ),
          ],
        ),
        Expanded(
          child: tags == null
              ? (_error == null
                  ? DVStudioStyle.placeholder('Loading cache tags…')
                  : DVStudioStyle.emptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'The server did not answer',
                      message: '$_error',
                    ))
              : SingleChildScrollView(
                  padding: const .all(DVStudioStyle.space5),
                  child: Column(
                    crossAxisAlignment: .stretch,
                    children: <Widget>[
                      if (_notice != null) ...<Widget>[
                        DVStudioStyle.body(_notice!,
                            color: DVStudioStyle.success),
                        const SizedBox(height: DVStudioStyle.space4),
                      ],
                      if (tags.isEmpty)
                        DVStudioStyle.body('Nothing is kept in the cache under '
                            'a tag right now. When the app keeps something in '
                            'its cache under a tag, the tag is listed here, '
                            'and clearing it makes the app work it out afresh.')
                      else
                        _DVStudioTable(
                          headers: const <String>['Tag', 'Keys', 'Covers'],
                          rows: <List<String>>[
                            for (final Map<String, Object?> tag in tags)
                              <String>[
                                _cell(tag['tag']),
                                '${((tag['keys'] as List?) ?? const <Object?>[]).length}',
                                ((tag['keys'] as List?) ?? const <Object?>[])
                                    .join(', '),
                              ],
                          ],
                          trailing: <Widget>[
                            for (final Map<String, Object?> tag in tags)
                              DVStudioIconButton(
                                key: ValueKey<String>(
                                    'dv-studio-cache-revalidate-${tag['tag']}'),
                                icon: Icons.refresh,
                                tooltip: 'Revalidate',
                                onTap: () =>
                                    unawaited(_revalidate('${tag['tag']}')),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// Outbox: the mail and notifications the in-memory providers kept, newest
/// first, so "did it send, and to whom" has an answer. A provider that sends
/// from someone else's infrastructure keeps no record here, and the screen
/// says so rather than showing an empty list that reads as nothing sent.
class _DVStudioOutboxSection extends StatefulWidget {
  const _DVStudioOutboxSection({required this.client});

  final DVStudioClient client;

  @override
  State<_DVStudioOutboxSection> createState() => _DVStudioOutboxSectionState();
}

class _DVStudioOutboxSectionState extends State<_DVStudioOutboxSection> {
  Map<String, Object?>? _outbox;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final Map<String, Object?> outbox = await widget.client.outbox();
      if (mounted) {
        setState(() {
          _outbox = outbox;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  List<Widget> _channel({
    required String title,
    required Object? entry,
    required String nothing,
    required String noRecord,
    required List<String> headers,
    required List<String> Function(Map<String, Object?> sent) row,
  }) {
    final Map<String, Object?> channel = entry is Map
        ? entry.cast<String, Object?>()
        : const <String, Object?>{};
    final List<Map<String, Object?>> sent = <Map<String, Object?>>[
      for (final Object? item in (channel['sent'] as List?) ?? const <Object?>[])
        if (item is Map) item.cast<String, Object?>(),
    ];
    return <Widget>[
      DVStudioStyle.heading('$title (${sent.length})'),
      const SizedBox(height: DVStudioStyle.space3),
      if (channel['kept'] != true)
        DVStudioStyle.body(noRecord)
      else if (sent.isEmpty)
        DVStudioStyle.body(nothing)
      else
        _DVStudioTable(
          headers: headers,
          rows: <List<String>>[for (final Map<String, Object?> s in sent) row(s)],
        ),
      const SizedBox(height: DVStudioStyle.space5),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, Object?>? outbox = _outbox;
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.panelHeader(
          title: 'Outbox',
          subtitle: 'What this application sent, and to whom',
          actions: <Widget>[
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-outbox-refresh'),
              icon: Icons.refresh,
              tooltip: 'Refresh',
              onTap: () => unawaited(_load()),
            ),
          ],
        ),
        Expanded(
          child: outbox == null
              ? (_error == null
                  ? DVStudioStyle.placeholder('Loading the outbox…')
                  : DVStudioStyle.emptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'The server did not answer',
                      message: '$_error',
                    ))
              : SingleChildScrollView(
                  padding: const .all(DVStudioStyle.space5),
                  child: Column(
                    crossAxisAlignment: .stretch,
                    children: <Widget>[
                      ..._channel(
                        title: 'Mail',
                        entry: outbox['mail'],
                        nothing: 'No mail has been sent since the app started.',
                        noRecord: 'Mail goes through a provider that sends from '
                            'its own servers, and it keeps no record here to '
                            'read. Its own dashboard says what it delivered.',
                        headers: const <String>['Subject', 'To'],
                        row: (Map<String, Object?> s) => <String>[
                          _cell(s['subject']),
                          ((s['to'] as List?) ?? const <Object?>[]).join(', '),
                        ],
                      ),
                      ..._channel(
                        title: 'Notifications',
                        entry: outbox['notifications'],
                        nothing: 'No notification has been sent since the app '
                            'started.',
                        noRecord: 'Notifications go through a provider that '
                            'keeps no record here to read.',
                        headers: const <String>['Title', 'To'],
                        row: (Map<String, Object?> s) =>
                            <String>[_cell(s['title']), _cell(s['to'])],
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// Policies: every permission rule the application registered, and the data
/// models that sync. A rule that was never registered refuses exactly like
/// one that said no, and a model with no codec drops what arrives exactly
/// like one whose updates have not come; the lists tell them apart.
class _DVStudioPoliciesSection extends StatefulWidget {
  const _DVStudioPoliciesSection({required this.client});

  final DVStudioClient client;

  @override
  State<_DVStudioPoliciesSection> createState() =>
      _DVStudioPoliciesSectionState();
}

class _DVStudioPoliciesSectionState extends State<_DVStudioPoliciesSection> {
  Map<String, Object?>? _answer;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final Map<String, Object?> answer = await widget.client.policies();
      if (mounted) {
        setState(() {
          _answer = answer;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  List<String> _names(String key) => <String>[
        for (final Object? name in (_answer?[key] as List?) ?? const <Object?>[])
          '$name',
      ];

  @override
  Widget build(BuildContext context) {
    final List<String> policies = _names('policies');
    final List<String> synced = _names('synced');
    final List<String> decodable = _names('decodable');
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.panelHeader(
          title: 'Policies',
          subtitle: _answer == null ? null : '${policies.length} permission rules',
          actions: <Widget>[
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-policies-refresh'),
              icon: Icons.refresh,
              tooltip: 'Refresh',
              onTap: () => unawaited(_load()),
            ),
          ],
        ),
        Expanded(
          child: _answer == null
              ? (_error == null
                  ? DVStudioStyle.placeholder('Loading the permission rules…')
                  : DVStudioStyle.emptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'The server did not answer',
                      message: '$_error',
                    ))
              : SingleChildScrollView(
                  padding: const .all(DVStudioStyle.space5),
                  child: Column(
                    crossAxisAlignment: .stretch,
                    children: <Widget>[
                      DVStudioStyle.heading('Permission rules'),
                      const SizedBox(height: DVStudioStyle.space3),
                      if (policies.isEmpty)
                        DVStudioStyle.body('No permission rule is registered, '
                            'so every check that asks for one is refused.')
                      else
                        _DVStudioTable(
                          headers: const <String>['Rule'],
                          rows: <List<String>>[
                            for (final String policy in policies) <String>[policy],
                          ],
                        ),
                      const SizedBox(height: DVStudioStyle.space5),
                      DVStudioStyle.heading('Data models that sync'),
                      const SizedBox(height: DVStudioStyle.space3),
                      if (synced.isEmpty)
                        DVStudioStyle.body('No data model syncs right now.')
                      else
                        _DVStudioTable(
                          headers: const <String>['Data model'],
                          rows: <List<String>>[
                            for (final String model in synced) <String>[model],
                          ],
                        ),
                      const SizedBox(height: DVStudioStyle.space3),
                      DVStudioStyle.body(decodable.isEmpty
                          ? 'No data model can be read from a sync message, so '
                              'incoming changes are dropped.'
                          : 'Read from sync messages: ${decodable.join(', ')}.'),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}


/// Entitlements: who holds which paid feature under the local billing
/// provider, and the events the local analytics provider recorded, newest
/// first. A hosted provider keeps its records on its own infrastructure, and
/// the screen says so rather than show an empty list that reads as nobody
/// having paid.
class _DVStudioEntitlementsSection extends StatefulWidget {
  const _DVStudioEntitlementsSection({required this.client});

  final DVStudioClient client;

  @override
  State<_DVStudioEntitlementsSection> createState() =>
      _DVStudioEntitlementsSectionState();
}

class _DVStudioEntitlementsSectionState
    extends State<_DVStudioEntitlementsSection> {
  Map<String, Object?>? _answer;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final Map<String, Object?> answer = await widget.client.entitlements();
      if (mounted) {
        setState(() {
          _answer = answer;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Map<String, Object?> _part(String key) {
    final Object? part = _answer?[key];
    return part is Map ? part.cast<String, Object?>() : const <String, Object?>{};
  }

  List<Map<String, Object?>> _rows(Map<String, Object?> part, String key) =>
      <Map<String, Object?>>[
        for (final Object? row in (part[key] as List?) ?? const <Object?>[])
          if (row is Map) row.cast<String, Object?>(),
      ];

  @override
  Widget build(BuildContext context) {
    final Map<String, Object?> billing = _part('billing');
    final Map<String, Object?> events = _part('events');
    final List<Map<String, Object?>> customers = _rows(billing, 'customers');
    final List<Map<String, Object?>> recorded = _rows(events, 'recorded');
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.panelHeader(
          title: 'Entitlements',
          subtitle: 'Paid features and recorded events',
          actions: <Widget>[
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-entitlements-refresh'),
              icon: Icons.refresh,
              tooltip: 'Refresh',
              onTap: () => unawaited(_load()),
            ),
          ],
        ),
        Expanded(
          child: _answer == null
              ? (_error == null
                  ? DVStudioStyle.placeholder('Loading entitlements…')
                  : DVStudioStyle.emptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'The server did not answer',
                      message: '$_error',
                    ))
              : SingleChildScrollView(
                  padding: const .all(DVStudioStyle.space5),
                  child: Column(
                    crossAxisAlignment: .stretch,
                    children: <Widget>[
                      DVStudioStyle.heading('Entitlements (${customers.length} customers)'),
                      const SizedBox(height: DVStudioStyle.space3),
                      if (billing['kept'] != true)
                        DVStudioStyle.body('No local billing provider is in use. '
                            'A hosted provider such as Stripe or Paddle keeps who '
                            'paid for what in its own dashboard.')
                      else if (customers.isEmpty)
                        DVStudioStyle.body('Nobody holds an entitlement.')
                      else
                        _DVStudioTable(
                          headers: const <String>['Customer', 'Holds'],
                          rows: <List<String>>[
                            for (final Map<String, Object?> c in customers)
                              <String>[
                                _cell(c['customer']),
                                ((c['entitlements'] as List?) ?? const <Object?>[])
                                    .join(', '),
                              ],
                          ],
                        ),
                      const SizedBox(height: DVStudioStyle.space5),
                      DVStudioStyle.heading('Recorded events (${events['total'] ?? recorded.length})'),
                      const SizedBox(height: DVStudioStyle.space3),
                      if (events['kept'] != true)
                        DVStudioStyle.body('No local analytics provider is in use. '
                            'A hosted analytics backend keeps its events on its own '
                            'servers. Page views and clicks are on the Analytics screen.')
                      else if (recorded.isEmpty)
                        DVStudioStyle.body('No events recorded since the app started.')
                      else
                        _DVStudioTable(
                          headers: const <String>['Event', 'When', 'Details'],
                          rows: <List<String>>[
                            for (final Map<String, Object?> event in recorded)
                              <String>[
                                _cell(event['name']),
                                _momentText(event['at']),
                                ((event['parameters'] as Map?) ?? const <Object?, Object?>{})
                                    .entries
                                    .map((MapEntry<Object?, Object?> parameter) => '${parameter.key}=${parameter.value}')
                                    .join(', '),
                              ],
                          ],
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// Analytics: what `dartvel.analytics.interactions` counted -- visits, page
/// views, clicks and named events, the top pages and clicks, and where
/// visitors came from -- for the last 7, 30 or 90 days. The same numbers the
/// server writes into this screen's document, so find and a screen reader
/// reach them before the app has painted.
class _DVStudioAnalyticsSection extends StatefulWidget {
  const _DVStudioAnalyticsSection({required this.client});

  final DVStudioClient client;

  @override
  State<_DVStudioAnalyticsSection> createState() =>
      _DVStudioAnalyticsSectionState();
}

class _DVStudioAnalyticsSectionState extends State<_DVStudioAnalyticsSection> {
  Map<String, Object?>? _report;
  String? _error;
  int _days = 30;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final Map<String, Object?> report =
          await widget.client.analytics(days: _days);
      if (mounted) {
        setState(() {
          _report = report;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  List<Map<String, Object?>> _list(String key) => <Map<String, Object?>>[
        for (final Object? e in (_report?[key] as List?) ?? const <Object?>[])
          if (e is Map) e.cast<String, Object?>(),
      ];

  static String _n(Object? value) => '${value ?? 0}';

  Widget _table(String title, List<String> headers, List<List<String>> rows) =>
      Column(
        crossAxisAlignment: .stretch,
        children: <Widget>[
          const SizedBox(height: DVStudioStyle.space5),
          DVStudioStyle.heading(title),
          const SizedBox(height: DVStudioStyle.space3),
          if (rows.isEmpty)
            DVStudioStyle.body('Nothing counted here yet.')
          else
            _DVStudioTable(headers: headers, rows: rows),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final Map<String, Object?>? report = _report;
    final Map<Object?, Object?> totals =
        (report?['totals'] as Map?) ?? const <Object?, Object?>{};
    final Object? visits = totals['visits'];
    String perHundred(Object? count) {
      final num? c = count is num ? count : null;
      final num? v = visits is num ? visits : null;
      if (c == null || v == null || v == 0) return '';
      return (c * 100 / v).toStringAsFixed(1);
    }

    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.panelHeader(
          title: 'Analytics',
          subtitle: report == null
              ? null
              : 'Last $_days days, ${report['from']} to ${report['to']}',
          actions: <Widget>[
            for (final int days in const <int>[7, 30, 90])
              DVStudioIconButton(
                key: ValueKey<String>('dv-studio-analytics-$days'),
                icon: days == _days
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                tooltip: 'Last $days days',
                onTap: () {
                  setState(() => _days = days);
                  unawaited(_load());
                },
              ),
            DVStudioIconButton(
              key: const ValueKey<String>('dv-studio-analytics-refresh'),
              icon: Icons.refresh,
              tooltip: 'Refresh',
              onTap: () => unawaited(_load()),
            ),
          ],
        ),
        Expanded(
          child: report == null
              ? (_error == null
                  ? DVStudioStyle.placeholder('Loading the counts…')
                  : DVStudioStyle.emptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'The server did not answer',
                      message: '$_error',
                    ))
              : SingleChildScrollView(
                  padding: const .all(DVStudioStyle.space5),
                  child: Column(
                    crossAxisAlignment: .stretch,
                    children: <Widget>[
                      DVStudioStyle.body(
                          'Counted only for visitors who accepted measurement '
                          'in the consent banner. Rolled up per day; nothing '
                          'about any one visitor is kept.'),
                      _table('Totals', const <String>['Measure', 'Count'],
                          <List<String>>[
                            <String>['Visits', _n(totals['visits'])],
                            <String>['Page views', _n(totals['pageViews'])],
                            <String>['Clicks', _n(totals['clicks'])],
                            <String>['Named events', _n(totals['events'])],
                          ]),
                      _table('Named events',
                          const <String>['Event', 'Count', 'Per 100 visits'],
                          <List<String>>[
                            for (final Map<String, Object?> e in _list('events'))
                              <String>[_cell(e['name']), _n(e['count']), perHundred(e['count'])],
                          ]),
                      _table('Top pages', const <String>['Page', 'Views'],
                          <List<String>>[
                            for (final Map<String, Object?> e in _list('topPages'))
                              <String>[_cell(e['route']), _n(e['count'])],
                          ]),
                      _table(
                          'Top clicks',
                          const <String>['Link or button', 'On page', 'Goes to', 'Count'],
                          <List<String>>[
                            for (final Map<String, Object?> e in _list('topClicks'))
                              <String>[
                                e['event'] == null
                                    ? _cell(e['name'])
                                    : '${_cell(e['name'])} (${_cell(e['event'])})',
                                _cell(e['route']),
                                e['destination'] == null ? '' : _cell(e['destination']),
                                _n(e['count']),
                              ],
                          ]),
                      _table('Where visitors came from',
                          const <String>['Referrer', 'Campaign', 'Visits'],
                          <List<String>>[
                            for (final Map<String, Object?> e in _list('referrers'))
                              <String>[
                                _cell(e['referrer']),
                                <Object?>[e['source'], e['medium'], e['campaign']]
                                    .whereType<String>()
                                    .join(' / '),
                                _n(e['count']),
                              ],
                          ]),
                      _table(
                          'By day',
                          const <String>['Day', 'Visits', 'Page views', 'Clicks', 'Named events'],
                          <List<String>>[
                            for (final Map<String, Object?> d in _list('byDay').reversed)
                              <String>[
                                _cell(d['day']),
                                _n(d['visits']),
                                _n(d['pageViews']),
                                _n(d['clicks']),
                                _n(d['events']),
                              ],
                          ]),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// Who may open Studio, and how that changes.
class _DVStudioAccessSection extends StatefulWidget {
  const _DVStudioAccessSection({required this.client});

  final DVStudioClient client;

  @override
  State<_DVStudioAccessSection> createState() => _DVStudioAccessSectionState();
}

class _DVStudioAccessSectionState extends State<_DVStudioAccessSection> {
  late Future<List<Map<String, Object?>>> _grants = widget.client.grants();
  String _account = '';
  int _field = 0;
  bool _busy = false;
  String? _error;

  /// The grant waiting for a yes, with the server's reason for asking.
  ({String userId, String tenant, String message})? _confirming;

  void _reload() {
    setState(() {
      _grants = widget.client.grants();
    });
  }

  Future<void> _grant() async {
    final String account = _account.trim();
    if (account.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.client.grant(account);
      if (!mounted) return;
      setState(() {
        _account = '';
        // A fresh field, so the address granted does not stay typed in it.
        _field += 1;
      });
      _reload();
    } on DVStudioRemoteError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(String userId, String tenant,
      {bool confirm = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.client.revoke(userId, tenant: tenant, confirm: confirm);
      if (!mounted) return;
      setState(() => _confirming = null);
      _reload();
    } on DVStudioRemoteError catch (error) {
      if (!mounted) return;
      setState(() {
        if (error.status == 409 && !confirm) {
          _confirming =
              (userId: userId, tenant: tenant, message: error.message);
        } else {
          _error = error.message;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ({String userId, String tenant, String message})? confirming =
        _confirming;
    return Column(
      crossAxisAlignment: .stretch,
      children: <Widget>[
        DVStudioStyle.panelHeader(
          title: 'Team',
          subtitle: 'Who may open Studio',
        ),
        Expanded(
          child: _loading<List<Map<String, Object?>>>(_grants,
              (List<Map<String, Object?>> grants) {
            return SingleChildScrollView(
              padding: const .all(DVStudioStyle.space5),
              child: Column(
                crossAxisAlignment: .stretch,
                children: <Widget>[
                  DVStudioStyle.overline('Grant access'),
                  const SizedBox(height: DVStudioStyle.space2),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: KeyedSubtree(
                          key: const ValueKey<String>(
                              'dv-studio-grant-account'),
                          child: DVStudioTextInput(
                            key: ValueKey<int>(_field),
                            placeholder: 'Their sign-in address, or account id',
                            icon: Icons.person_add_alt_1_outlined,
                            onChanged: (String value) => _account = value,
                            onSubmitted: (_) => unawaited(_grant()),
                          ),
                        ),
                      ),
                      const SizedBox(width: DVStudioStyle.space2),
                      DVStudioControl(
                        key: const ValueKey<String>('dv-studio-grant'),
                        label: 'Grant',
                        enabled: !_busy,
                        onTap: _busy ? null : () => unawaited(_grant()),
                        primary: true,
                        icon: Icons.add,
                      ),
                    ],
                  ),
                  const SizedBox(height: DVStudioStyle.space2),
                  DVStudioStyle.caption(
                    'The person signs up to the application first. A grant '
                    'lets them open Studio; it gives them nothing else.',
                  ),
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: DVStudioStyle.space3),
                    DVStudioStyle.body(_error!, color: DVStudioStyle.danger),
                  ],
                  if (confirming != null) ...<Widget>[
                    const SizedBox(height: DVStudioStyle.space4),
                    Container(
                      padding: const .all(DVStudioStyle.space3),
                      decoration: BoxDecoration(
                        color: Color.alphaBlend(
                          DVStudioStyle.warning.withValues(alpha: 0.1),
                          DVStudioStyle.surface,
                        ),
                        border: Border.all(
                            color:
                                DVStudioStyle.warning.withValues(alpha: 0.4)),
                        borderRadius:
                            BorderRadius.circular(DVStudioStyle.radiusSmall),
                      ),
                      child: Row(
                        children: <Widget>[
                          const Icon(Icons.warning_amber_rounded,
                              size: 18, color: DVStudioStyle.warning),
                          const SizedBox(width: DVStudioStyle.space2),
                          Expanded(
                              child: DVStudioStyle.body(confirming.message)),
                          const SizedBox(width: DVStudioStyle.space2),
                          DVStudioControl(
                            key: const ValueKey<String>(
                                'dv-studio-revoke-cancel'),
                            label: 'Keep it',
                            enabled: true,
                            onTap: () => setState(() => _confirming = null),
                          ),
                          const SizedBox(width: DVStudioStyle.space2),
                          DVStudioControl(
                            key: const ValueKey<String>(
                                'dv-studio-revoke-confirm'),
                            label: 'Revoke anyway',
                            enabled: !_busy,
                            onTap: _busy
                                ? null
                                : () => unawaited(_revoke(
                                    confirming.userId, confirming.tenant,
                                    confirm: true)),
                            primary: true,
                            icon: Icons.remove_circle_outline,
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: DVStudioStyle.space5),
                  if (grants.isEmpty)
                    DVStudioStyle.body('Nobody holds a grant. This Studio is '
                        'open because the application answers Studio.access '
                        'itself, or because this is a development build.')
                  else
                    _DVStudioTable(
                      headers: const <String>[
                        'Email',
                        'Account',
                        'Tenant',
                        'Granted',
                      ],
                      fitColumns: const <int>{3},
                      rows: <List<String>>[
                        for (final Map<String, Object?> grant in grants)
                          <String>[
                            _cell(grant['email']),
                            _cell(grant['userId']),
                            _cell(grant['tenant']),
                            _grantedAt(grant['grantedAt']),
                          ],
                      ],
                      // The caller's own grant, highlighted: the one to
                      // think twice about.
                      selected: grants.indexWhere(
                          (Map<String, Object?> g) => g['you'] == true),
                      trailing: <Widget>[
                        for (final Map<String, Object?> grant in grants)
                          DVStudioIconButton(
                            key: ValueKey<String>(
                                'dv-studio-revoke-${grant['userId']}'),
                            icon: Icons.person_remove_outlined,
                            tooltip: 'Revoke',
                            onTap: _busy
                                ? null
                                : () => unawaited(_revoke(
                                    '${grant['userId']}',
                                    '${grant['tenant'] ?? 'default'}')),
                          ),
                      ],
                    ),
                  const SizedBox(height: DVStudioStyle.space4),
                  DVStudioStyle.caption(
                    'On the server, dartvel admin grant <user-id> and '
                    'dartvel admin revoke <user-id> do the same, pointed at '
                    'this deployment\'s database with --database.',
                  ),
                ],
              ),
            );
          }),
        ),
      ],
    );
  }

  static String _grantedAt(Object? value) {
    final DateTime? at = DateTime.tryParse('${value ?? ''}');
    return at == null ? _cell(value) : _formatMoment(at);
  }
}

/// A table too wide for its space, scrolled sideways with a scrollbar that
/// knows which scroll view it belongs to.
///
/// The scrollbar had no controller of its own, and a sideways scroll view is
/// never the primary one, so the first narrow table -- the model table beside
/// an open record -- failed an assertion: "A ScrollController is required
/// when the scrollbar is interactive".
class _DVStudioSidewaysScroll extends StatefulWidget {
  const _DVStudioSidewaysScroll({required this.child});

  final Widget child;

  @override
  State<_DVStudioSidewaysScroll> createState() => _DVStudioSidewaysScrollState();
}

class _DVStudioSidewaysScrollState extends State<_DVStudioSidewaysScroll> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
        controller: _controller,
        child: SingleChildScrollView(
          controller: _controller,
          scrollDirection: .horizontal,
          // Room under the rows for the bar, so it never lies over the last.
          child: Padding(
            padding: const .only(bottom: DVStudioStyle.space3),
            child: widget.child,
          ),
        ),
      );
}

/// A preference's name as one segment of the address: `table:Post` stays as
/// it is, and anything that could end the segment early becomes `_`.
String _preferenceSegment(String name) =>
    name.replaceAll(RegExp(r'[^A-Za-z0-9:._-]'), '_');
