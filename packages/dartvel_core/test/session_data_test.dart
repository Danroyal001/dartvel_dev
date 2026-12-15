// The request's key/value session, flash data and old input.
//
// The post-then-redirect flow needs somewhere to leave a message for the next
// request: a confirmation, the errors a refused form earned, and what the
// person typed so the form can be drawn again with it. That is what a session
// holds, apart from who is signed in.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/dv.dart';
import 'package:test/test.dart';

Request request({String? cookie, String url = 'http://localhost:8080/', String? proto}) =>
    Request(
      method: 'POST',
      url: Uri.parse(url),
      headers: Headers(<String, dynamic>{
        if (cookie != null) 'cookie': cookie,
        if (proto != null) 'x-forwarded-proto': proto,
      }),
      bodyStream: const Stream<List<int>>.empty(),
    );

/// The cookie header a browser would send back after [response].
String? cookieFrom(Response response) {
  final String? set = response.headers.get('set-cookie');
  return set?.split(';').first;
}

Future<Response> run(Request incoming, Future<void> Function() body) =>
    dvWithRequestSession<Response>(incoming, () async {
      await body();
      return Response(200);
    });

void main() {
  setUp(() => DVSessionDataStore.current = DVMemorySessionDataStore());
  tearDown(() => DVSessionDataStore.current = DVMemorySessionDataStore());

  group('key and value', () {
    test('what one request puts, the next with the same cookie reads', () async {
      final Response first = await run(request(), () async {
        await DV.Session.put('cart', <String, Object?>{'items': 2});
        await DV.Session.put('name', 'Ada');
      });
      final String cookie = cookieFrom(first)!;

      Object? cart;
      bool hasName = false;
      await run(request(cookie: cookie), () async {
        cart = await DV.Session.get<Map<String, Object?>>('cart');
        hasName = await DV.Session.has('name');
      });
      expect(cart, <String, Object?>{'items': 2});
      expect(hasName, isTrue);
    });

    test('get takes a fallback, pull reads and removes, forget removes, flush empties', () async {
      final String cookie = cookieFrom(await run(request(), () async {
        await DV.Session.put('a', 1);
        await DV.Session.put('b', 2);
        await DV.Session.put('c', 3);
      }))!;
      await run(request(cookie: cookie), () async {
        expect(await DV.Session.get<int>('missing', 9), 9);
        expect(await DV.Session.pull<int>('a'), 1);
        expect(await DV.Session.has('a'), isFalse);
        await DV.Session.forget('b');
        expect(await DV.Session.all(), <String, Object?>{'c': 3});
        await DV.Session.flush();
        expect(await DV.Session.all(), isEmpty);
      });
      await run(request(cookie: cookie), () async {
        expect(await DV.Session.all(), isEmpty);
      });
    });

    test('a request that never touched the session sets no cookie and writes nothing', () async {
      final Response response = await run(request(), () async {});
      expect(response.headers.get('set-cookie'), isNull);
    });

    test('a touched anonymous session gets an HttpOnly, SameSite cookie, Secure and host-bound over https', () async {
      final Response plain = await run(request(), () => DV.Session.put('k', 1));
      final String plainCookie = plain.headers.get('set-cookie')!;
      expect(plainCookie, startsWith('dv_data='));
      expect(plainCookie, contains('HttpOnly'));
      expect(plainCookie, contains('SameSite=Lax'));
      expect(plainCookie, contains('Path=/'));
      expect(plainCookie, isNot(contains('Secure')));

      final Response secure = await run(
        request(url: 'https://example.com/', proto: 'https'),
        () => DV.Session.put('k', 1),
      );
      final String secureCookie = secure.headers.get('set-cookie')!;
      expect(secureCookie, startsWith('__Host-dv_data='));
      expect(secureCookie, contains('Secure'));
      expect(secureCookie, isNot(contains('Domain=')));
    });

    test('a cookie nobody issued is a new session, never somebody else\'s', () async {
      final String owner = cookieFrom(await run(request(), () => DV.Session.put('secret', 'x')))!;
      final String forged = owner.replaceFirst(RegExp(r'.$'), owner.endsWith('A') ? 'B' : 'A');
      Object? seen = 'untouched';
      await run(request(cookie: forged), () async => seen = await DV.Session.get<String>('secret'));
      expect(seen, isNull);
      await run(request(cookie: 'dv_data=short'), () async => seen = await DV.Session.get<String>('secret'));
      expect(seen, isNull);
    });

    test('outside a request it is a StateError that says so, not a silent no-op', () async {
      await expectLater(DV.Session.put('k', 1), throwsStateError);
    });

    test('a store that fails does not fail the request', () async {
      DVSessionDataStore.current = _BrokenStore();
      final Response response = await run(request(), () async {
        await DV.Session.put('k', 1);
      });
      expect(response.status, 200);
    });

    test('regenerate keeps the data under a new id', () async {
      final String first = cookieFrom(await run(request(), () => DV.Session.put('k', 'v')))!;
      final Response second = await run(request(cookie: first), () => DV.Session.regenerate());
      final String next = cookieFrom(second)!;
      expect(next, isNot(first));
      Object? seen;
      await run(request(cookie: next), () async => seen = await DV.Session.get<String>('k'));
      expect(seen, 'v');
      await run(request(cookie: first), () async => seen = await DV.Session.get<String>('k'));
      expect(seen, isNull, reason: 'the old id no longer opens it');
    });
  });

  group('flash data', () {
    test('lives for the next request and is gone after it', () async {
      final String cookie = cookieFrom(await run(request(), () => DV.Session.flash('status', 'Saved.')))!;
      Object? next;
      final Response second = await run(request(cookie: cookie), () async {
        next = await DV.Session.get<String>('status');
      });
      expect(next, 'Saved.');
      Object? third = 'untouched';
      await run(request(cookie: cookieFrom(second) ?? cookie), () async => third = await DV.Session.get<String>('status'));
      expect(third, isNull);
    });

    test('a request that only reads flash still ages it', () async {
      final String cookie = cookieFrom(await run(request(), () => DV.Session.flash('k', 1)))!;
      await run(request(cookie: cookie), () => DV.Session.get<int>('k'));
      Object? later = 'untouched';
      await run(request(cookie: cookie), () async => later = await DV.Session.get<int>('k'));
      expect(later, isNull);
    });

    test('reflash and keep carry flash one more request', () async {
      final String cookie = cookieFrom(await run(request(), () async {
        await DV.Session.flash('a', 1);
        await DV.Session.flash('b', 2);
      }))!;
      await run(request(cookie: cookie), () => DV.Session.keep(<String>['a']));
      Object? a;
      Object? b = 'untouched';
      await run(request(cookie: cookie), () async {
        a = await DV.Session.get<int>('a');
        b = await DV.Session.get<int>('b');
      });
      expect(a, 1);
      expect(b, isNull);

      final String again = cookieFrom(await run(request(), () => DV.Session.flash('c', 3)))!;
      await run(request(cookie: again), () => DV.Session.reflash());
      Object? c;
      await run(request(cookie: again), () async => c = await DV.Session.get<int>('c'));
      expect(c, 3);
    });

    test('flashNow is readable in this request only', () async {
      Object? now;
      final Response response = await run(request(), () async {
        await DV.Session.flashNow('k', 'here');
        now = await DV.Session.get<String>('k');
      });
      expect(now, 'here');
      expect(response.headers.get('set-cookie'), isNull);
    });
  });

  group('old input and errors', () {
    test('input flashed by a refused post is what the next request reads, minus secrets', () async {
      final String cookie = cookieFrom(await run(request(), () async {
        await DV.Session.flashInput(<String, Object?>{
          'email': 'ada@example.com',
          'password': 'hunter2',
          'password_confirmation': 'hunter2',
          'passwordConfirmation': 'hunter2',
          'note': 'hi',
        });
      }))!;
      await run(request(cookie: cookie), () async {
        expect(await DV.Session.old<String>('email'), 'ada@example.com');
        expect(await DV.Session.old<String>('note'), 'hi');
        expect(await DV.Session.old<String>('password'), isNull);
        expect(await DV.Session.old<String>('password_confirmation'), isNull);
        expect(await DV.Session.old<String>('passwordConfirmation'), isNull);
        expect(await DV.Session.old<String>('missing', 'dflt'), 'dflt');
        expect(await DV.Session.hasOld('email'), isTrue);
      });
    });

    test('flashInput accepts an except list of its own', () async {
      final String cookie = cookieFrom(await run(request(), () => DV.Session.flashInput(
            <String, Object?>{'a': 1, 'b': 2},
            except: <String>['b'],
          )))!;
      await run(request(cookie: cookie), () async {
        expect(await DV.Session.old<int>('a'), 1);
        expect(await DV.Session.old<int>('b'), isNull);
      });
    });

    test('a refused form post flashes its input and its error bag for the page it goes back to', () async {
      final DVValidationFailed refusal = DVValidationFailed(DVErrorBag(<String, List<String>>{
        'email': <String>['email has to be a valid email address.'],
      }));
      final String cookie = cookieFrom(await run(request(), () => dvFlashRefusedForm(
            refusal,
            <String, Object?>{'email': 'nope', 'password': 'x'},
          )))!;
      await run(request(cookie: cookie), () async {
        final DVErrorBag errors = await DV.Session.errors();
        expect(errors.first('email'), 'email has to be a valid email address.');
        expect(await DV.Session.old<String>('email'), 'nope');
        expect(await DV.Session.old<String>('password'), isNull);
      });
    });

    test('errors is empty when nothing was refused', () async {
      await run(request(), () async => expect((await DV.Session.errors()).isEmpty, isTrue));
    });
  });

  group('the store', () {
    test('data expires after the idle lifetime', () async {
      final _Clock clock = _Clock();
      DVSessionDataStore.current = DVMemorySessionDataStore(now: clock.now);
      final String cookie = cookieFrom(await run(request(), () => DV.Session.put('k', 1)))!;
      clock.advance(DVSessionData.lifetime + const Duration(minutes: 1));
      Object? seen = 'untouched';
      await run(request(cookie: cookie), () async => seen = await DV.Session.get<int>('k'));
      expect(seen, isNull);
    });

    test('the default store is the cache, so dartvel.cache picks where sessions live', () async {
      DVSessionDataStore.current = DVCacheSessionDataStore();
      final String cookie = cookieFrom(await run(request(), () => DV.Session.put('k', 'cached')))!;
      Object? seen;
      await run(request(cookie: cookie), () async => seen = await DV.Session.get<String>('k'));
      expect(seen, 'cached');
    });
  });
}

class _BrokenStore implements DVSessionDataStore {
  @override
  Future<Map<String, Object?>?> read(String id) async => throw StateError('down');

  @override
  Future<void> write(String id, Map<String, Object?> data, Duration ttl) async =>
      throw StateError('down');

  @override
  Future<void> delete(String id) async => throw StateError('down');
}

class _Clock {
  DateTime _now = DateTime.utc(2026, 12, 11, 12);
  DateTime now() => _now;
  void advance(Duration by) => _now = _now.add(by);
}
