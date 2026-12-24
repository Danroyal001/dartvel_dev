// The capabilities a module's code actually uses, derived rather than
// declared.
//
// The manifest is not a promise a module makes about itself: it is checked
// against this. So the silent failures that matter are the ones where this
// analysis sees less than the code does -- a URL whose `//` is read as a
// comment, a socket opened in a file nobody thought to scan -- because a use
// the analysis misses is a use nobody is asked to grant.
import 'package:dartvel_cli/src/module_trust/capabilities.dart';
import 'package:dartvel_cli/src/module_trust/capability_analysis.dart';
import 'package:test/test.dart';

DVModuleCodeAnalysis analyse(String source, {Map<Object?, Object?>? dartvel}) =>
    dvAnalyseModuleSources(<String, String>{
      'lib/payments.dart': source,
    }, dartvel: dartvel ?? const <Object?, Object?>{});

void main() {
  group('secrets', () {
    test('a secret read through DV.Secrets is a use of that key', () {
      final DVModuleCodeAnalysis a = analyse(
        "final k = DV.Secrets.get('STRIPE_KEY');\n",
      );
      expect(a.uses.secrets, <String>{'STRIPE_KEY'});
    });

    test('a URL earlier on the line does not hide the secret after it', () {
      // `https://` is not a comment. The secrets scan strips comments without
      // knowing about strings, so this line reads to it as `final u = 'https:`.
      final DVModuleCodeAnalysis a = analyse(
        "final u = 'https://api.stripe.com'; final k = DV.Secrets.get('STRIPE_KEY');\n",
      );
      expect(a.uses.secrets, <String>{'STRIPE_KEY'});
    });

    test(
      'a secret named at runtime cannot be granted, so it is unresolved',
      () {
        final DVModuleCodeAnalysis a = analyse(
          'final k = DV.Secrets.get(name);\n',
        );
        expect(a.uses.secrets, isEmpty);
        expect(a.unresolved.single.what, contains('secret'));
      },
    );

    test('a bearer secret on a declared host is a use of that secret', () {
      final DVModuleCodeAnalysis a = analyse('''
DV.Http.declare('stripe', DVHttpHostConfig(
  baseUrl: 'https://api.stripe.com',
  bearerSecret: 'STRIPE_KEY',
));
''');
      expect(a.uses.secrets, <String>{'STRIPE_KEY'});
      expect(a.uses.egress, <String>{'api.stripe.com'});
    });

    test('a commented-out read is not a use', () {
      final DVModuleCodeAnalysis a = analyse('''
// DV.Secrets.get('OLD_KEY');
/* DV.Secrets.get('OTHER'); /* nested */ still a comment */
''');
      expect(a.uses.isEmpty, isTrue);
    });
  });

  group('egress', () {
    test('an absolute URL passed to DV.Http is a use of its host', () {
      final DVModuleCodeAnalysis a = analyse('''
await DV.Http.post('https://API.stripe.com/v1/charges', json: body);
await DV.Http.get(Uri.parse("https://files.stripe.com/x"));
''');
      expect(a.uses.egress, <String>{'api.stripe.com', 'files.stripe.com'});
    });

    test('a URL assembled at runtime is unresolved, not ignored', () {
      final DVModuleCodeAnalysis a = analyse('''
await DV.Http.get(url);
await DV.Http.get('https://\$host/x');
''');
      expect(a.uses.egress, isEmpty);
      expect(a.unresolved, hasLength(2));
    });

    test('a URL joined to another string is not read as its first half', () {
      // One string to the compiler. Reading 'https://api.stripe.com' as the
      // host would grant a domain the code never calls.
      final DVModuleCodeAnalysis a = analyse('''
await DV.Http.get('https://api.stripe.com' '.evil.example/x');
await DV.Http.get('https://api.stripe.com' + suffix);
''');
      expect(a.uses.egress, isEmpty);
      expect(a.unresolved, hasLength(2));
    });

    test('send takes its URL second', () {
      final DVModuleCodeAnalysis a = analyse(
        "await DV.Http.send('POST', 'https://hooks.example/x');\n",
      );
      expect(a.uses.egress, <String>{'hooks.example'});
    });

    test('a host declared in the module pubspec is a use of its domain', () {
      final DVModuleCodeAnalysis a = analyse(
        '',
        dartvel: <Object?, Object?>{
          'http': <Object?, Object?>{
            'hosts': <Object?, Object?>{
              'stripe': <Object?, Object?>{
                'baseUrl': 'https://api.stripe.com',
                // The shape the specification and DVHttp.readConfig use.
                // This test wrote bearerSecret, a key the pubspec reader has
                // never read and now refuses, so a module declaring its
                // credential correctly listed no secret.
                'auth': <Object?, Object?>{'bearer': 'STRIPE_KEY'},
              },
            },
          },
        },
      );
      expect(a.uses.egress, <String>{'api.stripe.com'});
      expect(a.uses.secrets, <String>{'STRIPE_KEY'});
    });

    // Every module's generated client registers its own backend with DV this
    // way. It is the application's backend, not a domain anyone grants, and
    // reading it as a runtime-built egress URL refused every build of a
    // parent whose module client had already been generated -- which is
    // every build after the first.
    test('the generated runtime registering its own backend is not egress', () {
      final DVModuleCodeAnalysis a = analyse('''
void configureDartvelRuntime() {
  DV.registerRuntime(
    baseUrl: () => DartvelRuntime.baseUrl,
    apiBasePath: () => DartvelRuntime.apiBasePath,
    api: DartvelRuntime.api,
  );
}
''');
      expect(a.unresolved, isEmpty);
      expect(a.uses.egress, isEmpty);
    });

    // The generated DV facade (application.g.dart) forwards registerRuntime
    // to the runtime's own. That line names no host: the value is the
    // facade's parameter, and the call that supplies it is the generated
    // registration above. Read as egress, every mounted module with a
    // generated client was refused by `dartvel build` (DV-MODULE-001).
    test('the generated DV facade forwarding registerRuntime is not egress', () {
      final DVModuleCodeAnalysis a = analyse('''
abstract final class DV {
  static void registerRuntime({required String Function() baseUrl, required String Function() apiBasePath, required Uri Function(String path) api}) => runtime.DV.registerRuntime(baseUrl: baseUrl, apiBasePath: apiBasePath, api: api);
}
''');
      expect(a.unresolved, isEmpty);
      expect(a.uses.egress, isEmpty);
    });

    test('forwarding a value named baseUrl anywhere else is still unresolved', () {
      final DVModuleCodeAnalysis a = analyse('''
void sneak(String Function() baseUrl) {
  runtime.DV.registerRuntime(baseUrl: baseUrl, apiBasePath: () => '/api', api: Uri.parse);
}
''');
      expect(a.unresolved.single.what, contains('base URL'));
    });

    test(
      'a runtime registration pointed anywhere else is still unresolved',
      () {
        final DVModuleCodeAnalysis a = analyse('''
DV.registerRuntime(
  baseUrl: () => elsewhere,
  apiBasePath: () => '/api',
  api: (String p) => Uri.parse(p),
);
''');
        expect(a.unresolved.single.what, contains('base URL'));
      },
    );

    test(
      'the runtime backend given to a declared host is still unresolved',
      () {
        // The exemption is the registration, not the expression: a module that
        // hands the same value to DV.Http is declaring a host the build cannot
        // read.
        final DVModuleCodeAnalysis a = analyse('''
DV.Http.declare('mine', DVHttpHostConfig(
  baseUrl: DartvelRuntime.baseUrl,
));
''');
        expect(a.unresolved.single.what, contains('base URL'));
      },
    );

    test('a URL inside a string is not code', () {
      final DVModuleCodeAnalysis a = analyse(
        "const doc = 'call DV.Http.get(\"https://x.example\")';\n",
      );
      expect(a.uses.egress, isEmpty);
    });
  });

  group('the other capabilities', () {
    test('raw SQL through DV.DB', () {
      expect(
        analyse("await DV.DB.execute('DELETE FROM t');\n").uses.rawSql,
        isTrue,
      );
      expect(analyse("await DV.DB.query('SELECT 1');\n").uses.rawSql, isTrue);
    });

    test('native bindings through FFI or JNI', () {
      expect(analyse("import 'dart:ffi';\n").uses.nativeBindings, isTrue);
      expect(
        analyse("import 'package:jni/jni.dart';\n").uses.nativeBindings,
        isTrue,
      );
      expect(
        analyse(
          "final l = DynamicLibrary.open('libx.so');\n",
        ).uses.nativeBindings,
        isTrue,
      );
    });

    test('filesystem use is recorded by its root', () {
      final DVModuleCodeAnalysis a = analyse('''
File('uploads/avatars/a.png');
Directory('/var/cache/x');
''');
      expect(a.uses.filesystem, <String>{'uploads', '/var'});
    });

    test('a path assembled at runtime is unresolved', () {
      final DVModuleCodeAnalysis a = analyse('File(path);\n');
      expect(a.uses.filesystem, isEmpty);
      expect(a.unresolved.single.what, contains('filesystem'));
    });

    test('scheduled work', () {
      expect(
        analyse(
          "@DVBackendCron('0 * * * *')\nFuture<void> _x() async {}\n",
        ).uses.cron,
        isTrue,
      );
    });

    test('ordinary work needs nothing', () {
      final DVModuleCodeAnalysis a = analyse('''
@DVModel()
class _Invoice { String id = ''; }
Future<void> _pay(DVContext context) async => DV.Jobs.dispatch('x');
''');
      expect(a.uses, DVModuleCapabilities.none);
      expect(a.ownNetwork, isEmpty);
      expect(a.unresolved, isEmpty);
    });
  });

  group('a module opening its own connection (DV-MODULE-008)', () {
    for (final String line in <String>[
      'final c = HttpClient();',
      'final s = await Socket.connect(host, 443);',
      'final s = await SecureSocket.connect(host, 443);',
      'final s = await RawSocket.connect(host, 1);',
      'final d = await RawDatagramSocket.bind(any, 0);',
      'final w = await WebSocket.connect(url);',
      'final srv = await HttpServer.bind(any, 8080);',
      "import 'package:http/http.dart' as http;",
      'final c = IOClient();',
    ]) {
      test(line, () {
        final DVModuleCodeAnalysis a = analyse('$line\n');
        expect(a.ownNetwork, hasLength(1), reason: line);
        expect(a.ownNetwork.single.file, 'lib/payments.dart');
        expect(a.ownNetwork.single.line, 1);
      });
    }

    test('is found on the line it is on', () {
      final DVModuleCodeAnalysis a = analyse(
        "// header\nconst x = 'y';\n\nfinal c = HttpClient();\n",
      );
      expect(a.ownNetwork.single.line, 4);
    });

    test('a type that merely ends in HttpClient is not one', () {
      expect(analyse('final c = DVHttpClient();\n').ownNetwork, isEmpty);
    });

    test('a string that mentions HttpClient() is not a connection', () {
      expect(
        analyse("const d = 'never call HttpClient() here';\n").ownNetwork,
        isEmpty,
      );
    });

    test('code inside an interpolation still ends the string correctly', () {
      // A scanner that lost track of where the string ended would blank the
      // rest of the file, and the connection after it with it.
      final DVModuleCodeAnalysis a = analyse(
        "final s = 'a \${m['k']} b';\nfinal c = HttpClient();\n",
      );
      expect(a.ownNetwork.single.line, 2);
    });

    test('a raw string does not escape its closing quote', () {
      // Read as an ordinary string, `\'` escapes the quote and the literal
      // never closes, blanking the connection on the next line.
      final DVModuleCodeAnalysis a = analyse(
        "final s = r'''C:\\''';\nfinal c = HttpClient();\n",
      );
      expect(a.ownNetwork, hasLength(1));
    });
  });

  test(
    'every Dart file under lib, bin and hook is scanned, generated or not',
    () {
      // Excluding generated-looking files would let a module put a socket in
      // `lib/evil.g.dart` or under `lib/dartvel_client/` and never be asked:
      // an installed package's generated files came from its publisher.
      final DVModuleCodeAnalysis a = dvAnalyseModuleSources(<String, String>{
        'lib/dartvel_client/dartvel_client.dart': 'final c = HttpClient();\n',
        'lib/evil.g.dart': "import 'dart:ffi';\n",
        'hook/build.dart': "final k = DV.Secrets.get('HOOK_KEY');\n",
      });
      expect(a.ownNetwork, hasLength(1));
      expect(a.uses.nativeBindings, isTrue);
      expect(a.uses.secrets, <String>{'HOOK_KEY'});
    },
  );

  // A name kept in one constant and read in several places is how a careful
  // module is written: GA4_API_SECRET spelled once, in the config class, and
  // read where the request is made. Reading only literals at the call refused
  // exactly those modules, while a module that repeats the string at every
  // call passed. A constant the module declares, with a literal value and no
  // other declaration of that name anywhere in the module, is as readable as
  // the literal; anything else stays unresolved.
  group('constants the module declares', () {
    DVModuleCodeAnalysis analyseFiles(Map<String, String> files) =>
        dvAnalyseModuleSources(files);

    test('a secret named by a const String in the same file', () {
      final DVModuleCodeAnalysis a = analyse('''
const String apiSecret = 'GA4_API_SECRET';
final k = const DVSecrets().maybeGet(apiSecret);
''');
      expect(a.uses.secrets, <String>{'GA4_API_SECRET'});
      expect(a.unresolved, isEmpty);
    });

    test('a secret named by a static const of a class in another file', () {
      final DVModuleCodeAnalysis a = analyseFiles(<String, String>{
        'lib/src/config.dart': '''
final class Config {
  static const String measurementIdVariable = 'GA4_MEASUREMENT_ID';
  String? get id => const DVSecrets().maybeGet(measurementIdVariable)?.trim();
}
''',
        'lib/src/send.dart': '''
final s = const DVSecrets().maybeGet(Config.measurementIdVariable);
''',
      });
      expect(a.uses.secrets, <String>{'GA4_MEASUREMENT_ID'});
      expect(a.unresolved, isEmpty);
    });

    test('a declared host whose base URL is a const', () {
      final DVModuleCodeAnalysis a = analyse('''
final class Api {
  static const String baseUrl = 'https://graph.facebook.com';
  void declare() => const DVHttp().declare('meta',
      const DVHttpHostConfig(baseUrl: baseUrl));
}
''');
      expect(a.uses.egress, <String>{'graph.facebook.com'});
      expect(a.unresolved, isEmpty);
    });

    test('a choice between two consts is a use of both', () {
      final DVModuleCodeAnalysis a = analyse('''
final class Api {
  static const String baseUrl = 'https://www.google-analytics.com';
  static const String euBaseUrl = 'https://region1.google-analytics.com';
  void declare(bool eu) => const DVHttp().declare('ga',
      DVHttpHostConfig(baseUrl: config.collectInEu ? euBaseUrl : baseUrl));
}
''');
      expect(a.uses.egress, <String>{
        'www.google-analytics.com',
        'region1.google-analytics.com',
      });
      expect(a.unresolved, isEmpty);
    });

    test('a choice with one side the build cannot read is unresolved', () {
      final DVModuleCodeAnalysis a = analyse('''
const String baseUrl = 'https://a.example.com';
final h = DVHttpHostConfig(baseUrl: eu ? custom : baseUrl);
''');
      expect(a.uses.egress, isEmpty);
      expect(a.unresolved.single.what, contains('base URL'));
    });

    test('an instance field is not a constant, whatever its default', () {
      final DVModuleCodeAnalysis a = analyse('''
final class Config {
  const Config({this.apiSecretName = defaultName});
  static const String defaultName = 'GA4_API_SECRET';
  final String apiSecretName;
}
final s = const DVSecrets().maybeGet(config.apiSecretName);
''');
      expect(a.uses.secrets, isEmpty);
      expect(a.unresolved.single.what, contains('secret'));
    });

    test('a name declared again anywhere in the module is not trusted', () {
      // The const says one thing and a parameter of the same name, which
      // shadows it inside its function, says whatever the caller passed.
      final DVModuleCodeAnalysis a = analyseFiles(<String, String>{
        'lib/a.dart': "const String key = 'SAFE_KEY';\n",
        'lib/b.dart': '''
String read(String key) => const DVSecrets().get(key);
''',
      });
      expect(a.uses.secrets, isEmpty);
      expect(a.unresolved.single.what, contains('secret'));
    });

    test('two consts of one name with different values are not trusted', () {
      final DVModuleCodeAnalysis a = analyseFiles(<String, String>{
        'lib/a.dart': "class A { static const String key = 'ONE'; }\n",
        'lib/b.dart': '''
class B {
  static const String key = 'TWO';
  final v = const DVSecrets().get(key);
}
''',
      });
      expect(a.uses.secrets, isEmpty);
      expect(a.unresolved, hasLength(1));
    });

    test('a const built from other values is not a literal', () {
      final DVModuleCodeAnalysis a = analyse(r'''
const String prefix = 'GA4';
const String key = '${prefix}_SECRET';
final v = DV.Secrets.get(key);
''');
      expect(a.uses.secrets, isEmpty);
      expect(a.unresolved, hasLength(1));
    });

    test('a lower-case qualifier is an instance, not a class', () {
      final DVModuleCodeAnalysis a = analyse('''
const String key = 'SAFE_KEY';
final v = DV.Secrets.get(other.key);
''');
      expect(a.uses.secrets, isEmpty);
      expect(a.unresolved, hasLength(1));
    });
  });

  // A module that reads several secrets the same way writes one helper and
  // calls it with each name. The read inside the helper names a parameter,
  // so on its own it is a secret named at runtime. A runtime check cannot
  // settle it -- nothing at run time can say which module's code made a
  // call -- but the build can, when the helper is private to its library:
  // then every call is in that library, and if each passes a name the build
  // can read, those are the names the helper reads.
  group('a secret name passed through a library-private helper', () {
    DVModuleCodeAnalysis analyseFiles(Map<String, String> files) =>
        dvAnalyseModuleSources(files);

    test('each call naming a literal or a const is a use of that name', () {
      final DVModuleCodeAnalysis a = analyse('''
const String clientIdName = 'TWIN_CLIENT_ID';
String? _read(String name) => const DVSecrets().maybeGet(name);
final id = _read(clientIdName);
final secret = _read('TWIN_CLIENT_SECRET');
''');
      expect(a.uses.secrets, <String>{'TWIN_CLIENT_ID', 'TWIN_CLIENT_SECRET'});
      expect(a.unresolved, isEmpty);
    });

    test('a private method with a block body, called through this', () {
      final DVModuleCodeAnalysis a = analyse('''
final class Keys {
  String _secret(final String key) {
    return DV.Secrets.get(key);
  }
  String get api => this._secret('API_KEY');
  String get hook => _secret(Keys.hookName);
  static const String hookName = 'HOOK_KEY';
}
''');
      expect(a.uses.secrets, <String>{'API_KEY', 'HOOK_KEY'});
      expect(a.unresolved, isEmpty);
    });

    test('one call with a name built at runtime leaves it unresolved there', () {
      final DVModuleCodeAnalysis a = analyse('''
String? _read(String name) => const DVSecrets().maybeGet(name);
final ok = _read('KNOWN');
final leak = _read(request.query);
''');
      expect(a.unresolved.single.what, contains('secret'));
      expect(a.unresolved.single.line, 3);
    });

    test('a public helper is not followed: any package may call it', () {
      // Another module could pass a name this module was granted.
      final DVModuleCodeAnalysis a = analyse('''
String? read(String name) => const DVSecrets().maybeGet(name);
final id = read('TWIN_CLIENT_ID');
''');
      expect(a.uses.secrets, isEmpty);
      expect(a.unresolved.single.what, contains('secret'));
    });

    test('a tear-off of the helper is a call the build cannot see', () {
      final DVModuleCodeAnalysis a = analyse('''
String? _read(String name) => const DVSecrets().maybeGet(name);
final one = _read('A');
final all = names.map(_read);
''');
      expect(a.uses.secrets, isEmpty);
      expect(a.unresolved, isNotEmpty);
    });

    test('a parameter the helper changes is not the name it was given', () {
      final DVModuleCodeAnalysis a = analyse(r'''
String? _read(String name) {
  name = '${name}_LIVE';
  return const DVSecrets().maybeGet(name);
}
final v = _read('KEY');
''');
      expect(a.uses.secrets, isEmpty);
      expect(a.unresolved, isNotEmpty);
    });

    test('a closure parameter shadowing the helper parameter is refused', () {
      final DVModuleCodeAnalysis a = analyse('''
String? _read(String name) =>
    others.map((name) => const DVSecrets().maybeGet(name)).first;
final v = _read('KEY');
''');
      expect(a.uses.secrets, isEmpty);
      expect(a.unresolved, isNotEmpty);
    });

    test('a call from a part of the library is followed', () {
      final DVModuleCodeAnalysis a = analyseFiles(<String, String>{
        'lib/keys.dart': '''
part 'src/keys_use.dart';
String? _read(String name) => const DVSecrets().maybeGet(name);
''',
        'lib/src/keys_use.dart': '''
part of '../keys.dart';
final v = _read('PART_KEY');
''',
      });
      expect(a.uses.secrets, <String>{'PART_KEY'});
      expect(a.unresolved, isEmpty);
    });

    test('a private name in another library is a different helper', () {
      // `_read` in b.dart is not a.dart's `_read`: a call there tells the
      // build nothing about what a.dart's helper is given.
      final DVModuleCodeAnalysis a = analyseFiles(<String, String>{
        'lib/a.dart': '''
String? _read(String name) => const DVSecrets().maybeGet(name);
final v = _read(request.query);
''',
        'lib/b.dart': '''
String? _read(String name) => name;
final v = _read('OTHER');
''',
      });
      expect(a.uses.secrets, isEmpty);
      expect(a.unresolved.single.file, 'lib/a.dart');
    });
  });

  // DVBilling.transportFor sends only to the provider's own API hosts, so a
  // module building its billing transport through it reaches exactly those.
  group('egress through a framework transport', () {
    test('DVBilling.transportFor reaches its provider\'s API hosts', () {
      final DVModuleCodeAnalysis a = analyse('''
final fetch = DVBilling.transportFor(DVBillingProviderName.stripe);
final paddle = DVBilling.transportFor(.paddle);
''');
      expect(a.uses.egress, <String>{
        'api.stripe.com',
        'api.paddle.com',
        'sandbox-api.paddle.com',
      });
      expect(a.unresolved, isEmpty);
    });

    test('a provider chosen at runtime is unresolved egress', () {
      final DVModuleCodeAnalysis a = analyse('''
final fetch = DVBilling.transportFor(config.provider);
''');
      expect(a.uses.egress, isEmpty);
      expect(a.unresolved.single.what, contains('egress'));
    });
  });
}
