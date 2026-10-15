import 'dart:io';

import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'generated_router.dart';

void main() {
  test('typed export results are downloads rather than JSON objects', () async {
    final root=await _createProject();
    addTearDown(()=>root.deleteSync(recursive:true));
    File(p.join(root.path,'lib/backend/functions/export.get.dart')).writeAsStringSync("import 'package:dartvel_core/dartvel.dart'; @DVBackendFunction() Future<DVExportResult> _export() async => const DVExportResult(fileName:'rows.csv',contentType:'text/csv',bytes:[]);");
    await _generate(root);
    final output=File(p.join(root.path,'.dart_tool/dartvel_backend_routes.g.dart')).readAsStringSync();
    expect(output,contains('if (result is core.DVExportResult) return _dvExportResponse(result);'));
    expect(output,contains('content-disposition'));
  });

  test('normal page hooks compose with model page fallback', () async {
    final root = await _createProject();
    addTearDown(() => root.deleteSync(recursive: true));
    Directory(p.join(root.path, 'lib/backend/page_data'))
        .createSync(recursive: true);
    File(p.join(root.path, 'lib/backend/page_data/index.dart'))
        .writeAsStringSync(
          "import 'package:dartvel_core/dartvel.dart'; const dartvelRoutePageData = <String, DVPageDataResolver>{};",
        );
    await _generate(root);
    final server = File(
      p.join(root.path, '.dart_tool/dartvel_backend_routes.g.dart'),
    ).readAsStringSync();
    expect(
      server,
      contains(
        "import 'package:middleware_app/backend/page_data/index.dart' as appPageData;",
      ),
    );
    expect(
      server,
      contains(
        'core.dvRoutePageResolver(appPageData.dartvelRoutePageData, fallback:',
      ),
    );
  });
}

Future<Directory> _createProject() async {
  final root = await Directory.systemTemp.createTemp(
    'dartvel_middleware_test_',
  );
  Directory(p.join(root.path, '.dart_tool')).createSync();
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'backend', 'functions'))
      .createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'pages')).createSync(recursive: true);
  return root;
}

Future<void> _generate(Directory root) {
  return BackendGenerator.generate(
    root: root.path,
    backendDir: 'lib/backend',
    pkgName: 'middleware_app',
    buildId: 'test-build',
    backendHost: '127.0.0.1',
    backendPort: 3000,
    apiBasePath: '/api',
  );
}
