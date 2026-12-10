// Middleware an application defines, with arguments and a response stage.
//
// The built-in key set was closed and MiddlewareManager, the one class that
// looked like a way in, was called by nothing. These tests are about the
// decision a declared application middleware makes, run through the same
// dvRunMiddlewares the generated route calls.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  setUp(dvResetMiddlewareRuntime);
  tearDown(dvResetMiddlewareRuntime);

  group('tokens', () {
    test('a name alone has no arguments', () {
      final DVMiddlewareToken token = DVMiddlewareToken.parse('role');
      expect(token.name, 'role');
      expect(token.arguments, isEmpty);
    });

    test('arguments round trip, including the characters that are syntax', () {
      const DVMiddlewareToken written =
          DVMiddlewareToken('role', <String>['admin', 'a,b', 'c:d', "it's", r'$x']);
      final DVMiddlewareToken read = DVMiddlewareToken.parse(written.encoded);
      expect(read.name, 'role');
      expect(read.arguments, <String>['admin', 'a,b', 'c:d', "it's", r'$x']);
      expect(written.encoded, isNot(contains("'")));
      expect(written.encoded, isNot(contains(r'$')));
    });

    test('DVMiddlewares.use writes the same token the runtime reads', () {
      expect(DVMiddlewares.use('role', args: <String>['admin']).name, 'role:admin');
      expect(DVMiddlewares.use('audit').name, 'audit');
    });

    test('group and without are tokens the generator expands', () {
      expect(DVMiddlewares.group('admin').name, '@admin');
      expect(DVMiddlewares.without(DVMiddlewares.rateLimit).name, '!rateLimit');
    });

    test('a name is lower camel case', () {
      expect(dvIsMiddlewareName('role'), isTrue);
      expect(dvIsMiddlewareName('auditTrail'), isTrue);
      expect(dvIsMiddlewareName('Role'), isFalse);
      expect(dvIsMiddlewareName('role-admin'), isFalse);
      expect(dvIsMiddlewareName(''), isFalse);
    });
  });

  group('the registry', () {
    test('defines once and refuses a second definition', () {
      DVMiddlewareRegistry.define('role', (DVMiddlewareCall call) {});
      expect(DVMiddlewareRegistry.isDefined('role'), isTrue);
      expect(
        () => DVMiddlewareRegistry.define('role', (DVMiddlewareCall call) {}),
        throwsStateError,
      );
    });

    test('refuses a name that is not a middleware name', () {
      expect(
        () => DVMiddlewareRegistry.define('Role', (DVMiddlewareCall call) {}),
        throwsArgumentError,
      );
    });

    test('verifyDefined names every missing middleware', () {
      DVMiddlewareRegistry.define('role', (DVMiddlewareCall call) {});
      expect(
        () => DVMiddlewareRegistry.verifyDefined(<String>['role', 'zebra', 'audit']),
        throwsA(isA<StateError>().having(
          (StateError e) => e.message,
          'message',
          allOf(contains('audit, zebra'), isNot(contains('role,'))),
        )),
      );
      DVMiddlewareRegistry.verifyDefined(<String>['role']);
    });
  });

  group('running application middleware', () {
    test('a middleware receives its arguments and the request', () async {
      final List<Object?> seen = <Object?>[];
      DVMiddlewareRegistry.define('role', (DVMiddlewareCall call) {
        seen
          ..add(call.request)
          ..add(call.arguments)
          ..add(call.argument(0));
      });
      final DVMiddlewareResult result =
          await dvRunMiddlewares(<String>['role:admin,editor'], 'the request');
      expect(result.allowed, isTrue);
      expect(seen, <Object?>['the request', <String>['admin', 'editor'], 'admin']);
    });

    test('refuse stops the chain with its own status and message', () async {
      final List<String> order = <String>[];
      DVMiddlewareRegistry.define('first', (DVMiddlewareCall call) => order.add('first'));
      DVMiddlewareRegistry.define('gate', (DVMiddlewareCall call) {
        order.add('gate');
        call.refuse(403, 'That needs the admin role.');
      });
      DVMiddlewareRegistry.define('last', (DVMiddlewareCall call) => order.add('last'));
      final DVMiddlewareResult result =
          await dvRunMiddlewares(<String>['first', 'gate:x', 'last'], null);
      expect(result.allowed, isFalse);
      expect(result.status, 403);
      expect(result.message, 'That needs the admin role.');
      expect(order, <String>['first', 'gate'], reason: 'nothing runs after a refusal');
    });

    test('a middleware can refuse the way a function does, by throwing DVRefusal', () async {
      DVMiddlewareRegistry.define('gate', (DVMiddlewareCall call) {
        throw const DVRefusal('Slow down.', status: 429);
      });
      final DVMiddlewareResult result = await dvRunMiddlewares(<String>['gate'], null);
      expect(result.allowed, isFalse);
      expect(result.status, 429);
      expect(result.message, 'Slow down.');
    });

    test('any other exception is not swallowed', () async {
      DVMiddlewareRegistry.define('broken', (DVMiddlewareCall call) {
        throw StateError('database is down');
      });
      await expectLater(dvRunMiddlewares(<String>['broken'], null), throwsStateError);
    });

    test('a refusal status outside 400 to 599 is a mistake, not a refusal', () async {
      DVMiddlewareRegistry.define('gate', (DVMiddlewareCall call) => call.refuse(200, 'fine'));
      await expectLater(dvRunMiddlewares(<String>['gate'], null), throwsArgumentError);
    });

    test('data written by one middleware is read by the next', () async {
      DVMiddlewareRegistry.define('who', (DVMiddlewareCall call) => call.data['role'] = 'admin');
      String? read;
      DVMiddlewareRegistry.define('check', (DVMiddlewareCall call) => read = call.data['role'] as String?);
      await dvRunMiddlewares(<String>['who', 'check'], null);
      expect(read, 'admin');
    });

    test('built-in and application middleware run in the declared order', () async {
      final List<String> order = <String>[];
      DVMiddlewareSettings.maintenanceIsDown = () {
        order.add('maintenance');
        return false;
      };
      DVMiddlewareRegistry.define('mine', (DVMiddlewareCall call) => order.add('mine'));
      await dvRunMiddlewares(<String>['mine', 'maintenance', 'mine:again'], <String, Object?>{
        'method': 'GET',
        'path': '/x',
        'headers': <String, String>{},
        'url': 'https://x.test/x',
      });
      expect(order, <String>['mine', 'maintenance', 'mine']);
    });

    test('a middleware named and never defined fails loudly', () async {
      await expectLater(
        dvRunMiddlewares(<String>['role:admin'], null),
        throwsArgumentError,
      );
    });

    test('argument() names the missing position', () async {
      DVMiddlewareRegistry.define('role', (DVMiddlewareCall call) => call.argument(0));
      await expectLater(
        dvRunMiddlewares(<String>['role'], null),
        throwsA(isA<StateError>().having((StateError e) => e.message, 'message', contains('number 1'))),
      );
    });
  });

  group('the response stage', () {
    test('hooks run after the function, last registered first', () async {
      final List<String> order = <String>[];
      DVMiddlewareRegistry.define('outer', (DVMiddlewareCall call) {
        call.afterResponse((DVMiddlewareResponse response) {
          order.add('outer');
          response.headers['x-order'] = '${response.headers['x-order']}>outer';
        });
      });
      DVMiddlewareRegistry.define('inner', (DVMiddlewareCall call) {
        call.afterResponse((DVMiddlewareResponse response) {
          order.add('inner');
          response.headers['x-order'] = 'inner';
        });
      });
      final DVMiddlewareResult result =
          await dvRunMiddlewares(<String>['outer', 'inner'], null);
      expect(order, isEmpty, reason: 'nothing runs until the function has answered');
      final DVMiddlewareResponse response =
          DVMiddlewareResponse(status: 200, headers: <String, String>{'content-type': 'text/plain'});
      await result.runAfter(response);
      expect(order, <String>['inner', 'outer']);
      expect(response.headers['x-order'], 'inner>outer');
    });

    test('a hook can change the status and replace the body', () async {
      DVMiddlewareRegistry.define('envelope', (DVMiddlewareCall call) {
        call.afterResponse((DVMiddlewareResponse response) {
          response.status = 202;
          response.replaceBody(<int>[104, 105]);
        });
      });
      final DVMiddlewareResult result = await dvRunMiddlewares(<String>['envelope'], null);
      final DVMiddlewareResponse response =
          DVMiddlewareResponse(status: 200, headers: <String, String>{});
      await result.runAfter(response);
      expect(response.status, 202);
      expect(response.replacementBody, <int>[104, 105]);
    });

    test('a refused request registers nothing to run on a response', () async {
      DVMiddlewareRegistry.define('gate', (DVMiddlewareCall call) {
        call.afterResponse((DVMiddlewareResponse response) {});
        call.refuse(401, 'No.');
      });
      final DVMiddlewareResult result = await dvRunMiddlewares(<String>['gate'], null);
      expect(result.allowed, isFalse);
      expect(result.afterHooks, isEmpty);
    });
  });
}
