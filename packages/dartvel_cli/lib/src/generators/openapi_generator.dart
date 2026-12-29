/// The backend functions' OpenAPI document, built by the framework's one
/// OpenAPI builder (`dvOpenApiDocument` in dartvel_core), which the model
/// data API's `openapi.json` is built by too.
library;

import 'package:dartvel_core/framework.dart'
    show DVOpenApiOperation, dvEncodeOpenApiDocument, dvOpenApiDocument;

/// One backend function, as the backend generator discovered it.
typedef OpenApiOperation = DVOpenApiOperation;

/// Builds an OpenAPI 3.1 document for the discovered backend functions,
/// served under [apiBasePath].
Map<String, Object?> buildOpenApiDocument({
  required String title,
  required String version,
  required String apiBasePath,
  required List<OpenApiOperation> operations,
}) =>
    dvOpenApiDocument(
      title: title,
      version: version,
      serverUrl: apiBasePath,
      operations: operations,
    );

/// The document as pretty JSON, for writing to disk and serving.
String encodeOpenApiDocument(Map<String, Object?> document) =>
    dvEncodeOpenApiDocument(document);
