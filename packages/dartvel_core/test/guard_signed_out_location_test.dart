// Where the application's own guard sends somebody signed out.
//
// The build opens every guarded route in a browser with no session and
// records where the app's `_guard.dart` sent it. The server sends a signed-out
// request to the same place, so the first answer is the page the client would
// show -- not a 401 whose body is the splash and "Loading...". A route with a
// parameter is opened with a stand-in for it, and the stand-in is swapped for
// the request's own value wherever the guard put it.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

DVPageRequest request(String path, String pattern, [Map<String, String> params = const <String, String>{}]) =>
    DVPageRequest(path: path, pattern: pattern, params: params);

void main() {
  test('a static route is opened at its own path', () {
    expect(dvGuardProbePath('/desk'), '/desk');
    expect(dvGuardProbePath('/'), '/');
  });

  test('a parameter is opened with a stand-in that survives URL encoding', () {
    final String probe = dvGuardProbePath('/desk/order/:id')!;
    expect(probe, isNot(contains(':')));
    expect(Uri.encodeComponent(probe).replaceAll('%2F', '/'), probe,
        reason: 'the stand-in reads the same in a path and in a query');
  });

  test('a wildcard route cannot be opened for a value it does not know', () {
    expect(dvGuardProbePath('/files/*'), isNull);
  });

  test('a static route is sent where the guard sent the browser', () {
    expect(dvGuardSignedOutLocation(null, '/sign-in', request('/desk', '/desk')), '/sign-in');
    expect(dvGuardSignedOutLocation(null, '/sign-in?next=%2Fdesk', request('/desk', '/desk')),
        '/sign-in?next=%2Fdesk');
  });

  test("the stand-in is replaced by the request's value, in the path and in the query", () {
    final String probe = dvGuardProbePath('/desk/order/:id')!;
    final String landed = Uri(path: '/sign-in', queryParameters: <String, String>{'from': probe}).toString();
    final Uri sent = Uri.parse(
        dvGuardSignedOutLocation(null, landed, request('/desk/order/a b', '/desk/order/:id', <String, String>{'id': 'a b'}))!);
    expect(sent.path, '/sign-in');
    expect(sent.queryParameters, <String, String>{'from': '/desk/order/a b'});
    final String back = '${dvGuardProbePath('/orders/:id')!}/receipt';
    expect(dvGuardSignedOutLocation(null, back, request('/orders/42', '/orders/:id', <String, String>{'id': '42'})),
        '/orders/42/receipt');
  });

  test('anything but a path on this site is refused', () {
    for (final String landed in <String>['https://evil.example/', '//evil.example/x', 'sign-in', '', r'/\evil.example']) {
      expect(dvGuardSignedOutLocation(null, landed, request('/desk', '/desk')), isNull, reason: landed);
    }
  });
}
