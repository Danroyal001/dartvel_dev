/// Dartvel's one OpenAPI 3.1 builder.
///
/// The backend functions' document (`dartvel build` writes it and the server
/// answers it) and the data models' document (the model data API's
/// `openapi.json`) are built here, so both describe operations, parameters
/// and Dart types the same way.
library;

import 'dart:convert';

/// One operation of a document: a backend function, or a data model's list,
/// read, create, change or delete.
class DVOpenApiOperation {
  final String method;

  /// The URL path in bracket form, e.g. `/users/[id]` or `/users/<id>`.
  final String path;

  /// The operationId. Empty derives one from the method and path.
  final String name;

  /// Parameter names, in declaration order.
  final List<String> parameterNames;

  /// Parameter Dart types, matching [parameterNames].
  final List<String> parameterTypes;

  /// The Dart return type, `Future<...>`/`Stream<...>` included.
  final String returnType;

  /// Whether [path] is a `rawPath`, served from the host root rather than
  /// under the API base path the document's servers name.
  final bool outsideApiBase;

  /// A one-line summary, when the operation has one.
  final String? summary;

  /// Parameters that are not Dart parameters, such as a list's `limit`, as
  /// OpenAPI parameter objects.
  final List<Map<String, Object?>> parameters;

  /// A JSON request body's schema. Null sends the Dart parameters a method
  /// with a body takes as form-data, as backend functions are called.
  final Map<String, Object?>? jsonBody;

  /// The responses, when the operation names its own. Null derives the
  /// success response from [returnType].
  final Map<String, Object?>? responses;

  const DVOpenApiOperation({
    this.outsideApiBase = false,
    required this.method,
    required this.path,
    required this.name,
    this.parameterNames = const <String>[],
    this.parameterTypes = const <String>[],
    this.returnType = 'void',
    this.summary,
    this.parameters = const <Map<String, Object?>>[],
    this.jsonBody,
    this.responses,
  });
}

/// Builds an OpenAPI 3.1 document of [operations], served at [serverUrl].
///
/// Everything derives from what the operations already declare: names,
/// parameter types, return types, and the transport rules Dartvel fixes
/// (form-data bodies for backend functions, SSE for streams).
Map<String, Object?> dvOpenApiDocument({
  required String title,
  required String version,
  required String serverUrl,
  required List<DVOpenApiOperation> operations,
  Map<String, Object?> schemas = const <String, Object?>{},
  Map<String, Object?> securitySchemes = const <String, Object?>{},
  List<Object?>? security,
}) {
  final paths = <String, Map<String, Object?>>{};

  for (final op in operations) {
    final pathParams = _bracketParams(op.path);
    final openApiPath = _toOpenApiPath(op.path);
    final method = op.method.toLowerCase();

    final bodyParams = <(String, String)>[];
    final queryOrPathParams = <Map<String, Object?>>[];

    for (var i = 0; i < op.parameterNames.length; i++) {
      final name = op.parameterNames[i];
      final type =
          i < op.parameterTypes.length ? op.parameterTypes[i] : 'String';
      if (pathParams.contains(name)) {
        queryOrPathParams.add(<String, Object?>{
          'name': name,
          'in': 'path',
          'required': true,
          'schema': dvOpenApiSchemaOf(type),
        });
      } else if (method == 'get' || method == 'head' || method == 'delete') {
        // Bodyless methods carry arguments in the query string.
        queryOrPathParams.add(<String, Object?>{
          'name': name,
          'in': 'query',
          'required': !type.endsWith('?'),
          'schema': dvOpenApiSchemaOf(type),
        });
      } else {
        bodyParams.add((name, type));
      }
    }

    // Path params that are not typed function parameters still exist in the
    // URL and must be declared, or the document is invalid.
    for (final param in pathParams) {
      if (!op.parameterNames.contains(param)) {
        queryOrPathParams.add(<String, Object?>{
          'name': param,
          'in': 'path',
          'required': true,
          'schema': const <String, Object?>{'type': 'string'},
        });
      }
    }

    queryOrPathParams.addAll(op.parameters);

    final isStream = op.returnType.startsWith('Stream<');
    // A DVExportResult is answered as the file: its bytes, its own content
    // type, and its name in Content-Disposition.
    final isFile = !isStream &&
        _unwrap(op.returnType).replaceAll(' ', '') == 'DVExportResult';
    final operation = <String, Object?>{
      if (op.summary != null) 'summary': op.summary,
      'operationId': op.name.isEmpty ? _fallbackId(method, op.path) : op.name,
      if (queryOrPathParams.isNotEmpty) 'parameters': queryOrPathParams,
      if (op.jsonBody case final Map<String, Object?> schema)
        'requestBody': <String, Object?>{
          'required': true,
          'content': <String, Object?>{
            'application/json': <String, Object?>{'schema': schema},
          },
        }
      else if (bodyParams.isNotEmpty)
        'requestBody': <String, Object?>{
          'required': true,
          // Dartvel transmits backend data as form-data, per the spec's
          // transport rules — not JSON.
          'content': <String, Object?>{
            'multipart/form-data': <String, Object?>{
              'schema': <String, Object?>{
                'type': 'object',
                'properties': <String, Object?>{
                  for (final (name, type) in bodyParams)
                    name: dvOpenApiSchemaOf(type),
                },
                'required': <String>[
                  for (final (name, type) in bodyParams)
                    if (!type.endsWith('?')) name,
                ],
              },
            },
          },
        },
      'responses': op.responses ?? <String, Object?>{
        '200': <String, Object?>{
          'description': isStream
              ? 'Server-sent event stream of ${_unwrap(op.returnType)}'
              : isFile
              ? 'The exported file, with the content type it was exported as'
              : 'Successful response',
          if (isFile)
            'headers': const <String, Object?>{
              'Content-Disposition': <String, Object?>{
                'description': 'attachment; filename="..."; filename*=UTF-8\'\'...',
                'schema': <String, Object?>{'type': 'string'},
              },
            },
          'content': <String, Object?>{
            if (isFile)
              'application/octet-stream': const <String, Object?>{
                'schema': <String, Object?>{'type': 'string', 'format': 'binary'},
              }
            else if (isStream)
              'text/event-stream': <String, Object?>{
                'schema': dvOpenApiSchemaOf(_unwrap(op.returnType)),
              }
            else
              'application/json': <String, Object?>{
                'schema': dvOpenApiSchemaOf(_unwrap(op.returnType)),
              },
          },
        },
      },
    };

    final Map<String, Object?> item = paths[openApiPath] ??= <String, Object?>{};
    if (op.outsideApiBase) {
      // A path-level servers entry overrides the document's, so a client
      // reading the document calls /payments/webhook and not
      // /api/payments/webhook.
      item['servers'] = const <Object?>[
        <String, Object?>{'url': '/'},
      ];
    }
    item[method] = operation;
  }

  return <String, Object?>{
    'openapi': '3.1.0',
    'info': <String, Object?>{'title': title, 'version': version},
    'servers': <Object?>[
      <String, Object?>{'url': serverUrl},
    ],
    'security': ?security,
    'paths': paths,
    if (schemas.isNotEmpty || securitySchemes.isNotEmpty)
      'components': <String, Object?>{
        if (schemas.isNotEmpty) 'schemas': schemas,
        if (securitySchemes.isNotEmpty) 'securitySchemes': securitySchemes,
      },
  };
}

/// The document as pretty JSON, for writing to disk and serving.
String dvEncodeOpenApiDocument(Map<String, Object?> document) =>
    '${const JsonEncoder.withIndent('  ').convert(document)}\n';
/// Parameter segments in a route path. Both spellings occur: `[id]` in file
/// names and `<id>` (optionally `<name|regex>`) in the resolved routes.
final _paramSegment = RegExp(r'[\[<]([A-Za-z0-9_]+)(?:\|[^\]>]*)?[\]>]');

Set<String> _bracketParams(String path) =>
    _paramSegment.allMatches(path).map((Match m) => m.group(1)!).toSet();

/// `/users/[id]` or `/users/<id>` → `/users/{id}`, the OpenAPI form.
String _toOpenApiPath(String path) =>
    path.replaceAllMapped(_paramSegment, (Match m) => '{${m.group(1)}}');

String _fallbackId(String method, String path) {
  final cleaned = path.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
  return '$method$cleaned';
}

/// Unwraps `Future<T>`/`Stream<T>` to `T`.
String _unwrap(String type) {
  final match = RegExp(r'^(?:Future|Stream)<(.+)>$').firstMatch(type.trim());
  return match?.group(1) ?? type.trim();
}

/// Maps a Dart type to an OpenAPI schema.
///
/// A type nothing here can expand -- a model a backend function returns, of
/// which the generator sees only the name -- becomes an object carrying the
/// Dart type name, which is still enough for a client generator to key on.
/// A nullable type admits null the 3.1 way, in its `type`.
Map<String, Object?> dvOpenApiSchemaOf(String dartType) {
  var type = dartType.trim();
  final nullable = type.endsWith('?');
  if (nullable) type = type.substring(0, type.length - 1).trim();
  type = _unwrap(type);

  Map<String, Object?> base;
  final listMatch = RegExp(r'^List<(.+)>$').firstMatch(type);
  final mapMatch = RegExp(r'^Map<.+>$').firstMatch(type);
  if (listMatch != null) {
    base = <String, Object?>{
      'type': 'array',
      'items': dvOpenApiSchemaOf(listMatch.group(1)!),
    };
  } else if (mapMatch != null) {
    base = const <String, Object?>{'type': 'object'};
  } else {
    base = switch (type) {
      'String' => const <String, Object?>{'type': 'string'},
      'int' => const <String, Object?>{'type': 'integer'},
      'double' ||
      'num' =>
        const <String, Object?>{'type': 'number'},
      'bool' => const <String, Object?>{'type': 'boolean'},
      'DateTime' =>
        const <String, Object?>{'type': 'string', 'format': 'date-time'},
      'void' || 'Null' || '' || 'dynamic' || 'Object' || 'Object?' =>
        const <String, Object?>{},
      _ => <String, Object?>{
          'type': 'object',
          'x-dart-type': type,
        },
    };
  }

  if (!nullable || base.isEmpty) return base;
  final Object? declared = base['type'];
  return declared is String
      ? <String, Object?>{...base, 'type': <String>[declared, 'null']}
      : <String, Object?>{
          'anyOf': <Object?>[base, const <String, Object?>{'type': 'null'}],
        };
}
