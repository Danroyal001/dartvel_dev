// What the generated backend does with the rules a function and a model declare.
//
// The check is emitted into every route that has something to check, runs
// before the function, answers 422 with the per-field bag, and is the same
// whether or not the client validated first. A route with nothing to check
// gets no gate, so a project that declares nothing sees no change.
import 'dart:io';

import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'generated_router.dart';

const String _client = "import '../../dartvel_client/dartvel_client.dart';\n";

void main() {
  late Directory root;
  late String server;
  late String client;

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('dartvel_validation_gen_');
    Directory(p.join(root.path, '.dart_tool')).createSync();
    Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'backend', 'functions')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'pages')).createSync();
    File(p.join(root.path, 'lib/models/signup.dart')).writeAsStringSync(
      '@DVModel() class const _Signup({\n'
      '  @DVModel.validate(rules: [DVRule.required, DVRule.email]) required final String email,\n'
      '  required final String name,\n'
      '});\n',
    );
    void write(String name, String body) =>
        File(p.join(root.path, 'lib/backend/functions/$name.post.dart')).writeAsStringSync('$_client$body');
    write('register',
        "@DVBackendFunction(rules: {'email': [DVRule.required, DVRule.email], 'age': [DVRule.min(18)]}, "
        "messages: {'email.required': 'We need your email.'}, attributes: {'age': 'your age'})\n"
        'Future<String> _register(String email, int age) async => email;\n');
    write('plain', '@DVBackendFunction()\nFuture<String> _plain(String name) async => name;\n');
    write('paged', '@DVBackendFunction()\nFuture<String> _paged(int page, double ratio) async => "";\n');
    write('signup', '@DVBackendFunction()\nFuture<String> _signupFn(Signup signup) async => signup.email;\n');
    await BackendGenerator.generate(
      root: root.path,
      backendDir: 'lib/backend',
      pkgName: 'validation_app',
      buildId: 'test-build',
      backendHost: '127.0.0.1',
      backendPort: 3000,
      apiBasePath: '/api',
    );
    server = File(p.join(root.path, '.dart_tool/dartvel_backend_routes.g.dart')).readAsStringSync();
    client = File(p.join(root.path, 'lib/dartvel_client/functions.g.dart')).readAsStringSync();
  });
  tearDownAll(() => root.deleteSync(recursive: true));

  test('a function with rules checks them before it runs, and answers 422 with the bag', () {
    final String route = dvRouteSource(server, '/register');
    final int gate = route.indexOf('core.dvValidateRequest(');
    final int call = route.indexOf('dvBackendFn');
    expect(gate, greaterThan(-1));
    expect(call, greaterThan(gate), reason: 'the check comes before the function');
    expect(route, contains('core.DVRule.required'));
    expect(route, contains('core.DVRule.email'));
    expect(route, contains('core.DVRule.min(18)'));
    expect(route, contains("'email.required': 'We need your email.'"));
    expect(route, contains("'age': 'your age'"));
    expect(route, contains("acceptLanguage: req.headers.get('accept-language')"));
    expect(route, contains('on core.DVValidationFailed catch'));
    expect(route, contains('refusal.responseStatus'));
    expect(route, contains('refusal.responseBody'));
  });

  test('the check reads what the request carried, not what was coerced', () {
    final String route = dvRouteSource(server, '/register');
    expect(route, contains("'email': (req.params['email']"));
    expect(route, contains("'age': (req.params['age']"));
  });

  test('a number parameter is checked for being one, with or without rules', () {
    final String paged = dvRouteSource(server, '/paged');
    expect(paged, contains("typeRules: const <String, List<core.DVRule>>{"));
    expect(paged, contains("'page': [core.DVRule.integer]"));
    expect(paged, contains("'ratio': [core.DVRule.numeric]"));
    final String register = dvRouteSource(server, '/register');
    expect(register, contains("'age': [core.DVRule.integer]"));
    expect(register, isNot(contains("'email': [core.DVRule.integer]")));
  });

  test('a function with nothing to check gets no gate', () {
    final String route = dvRouteSource(server, '/plain');
    expect(route, isNot(contains('dvValidateRequest')));
    expect(route, isNot(contains('DVValidationFailed')));
  });

  test('a model parameter is held to the model\'s own rules, body or nested', () {
    final String route = dvRouteSource(server, '/signup');
    expect(route, contains('core.dvValidateRequest('));
    expect(route, contains('core.DVModelInput(Signup,'));
    expect(route, contains('prefix:'));
  });

  test('the generated client hears a 422 as a typed validation error', () {
    final int start = client.indexOf(' register(');
    final String body = client.substring(start, client.indexOf('\n}\n', start));
    expect(body, contains('DVBackendFunctionException.throwUnlessSuccess(r)'));
  });

  test('a rule on a name that is not a parameter stops the build, naming it', () async {
    final Directory other = await Directory.systemTemp.createTemp('dartvel_validation_bad_');
    addTearDown(() => other.deleteSync(recursive: true));
    Directory(p.join(other.path, '.dart_tool')).createSync();
    Directory(p.join(other.path, 'lib', 'dartvel_client')).createSync(recursive: true);
    Directory(p.join(other.path, 'lib', 'backend', 'functions')).createSync(recursive: true);
    Directory(p.join(other.path, 'lib', 'pages')).createSync();
    File(p.join(other.path, 'lib/backend/functions/oops.post.dart')).writeAsStringSync(
      "${_client}@DVBackendFunction(rules: {'emial': [DVRule.required]})\nFuture<String> _oops(String email) async => email;\n",
    );
    await expectLater(
      BackendGenerator.generate(
        root: other.path,
        backendDir: 'lib/backend',
        pkgName: 'bad_app',
        buildId: 'b',
        backendHost: '127.0.0.1',
        backendPort: 3000,
        apiBasePath: '/api',
      ),
      throwsA(isA<StateError>().having((StateError e) => e.message, 'message', allOf(contains('emial'), contains('email')))),
    );
  });
}
