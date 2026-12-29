// A link to one place on a page that is not a heading: a comment, a review,
// an answer. `.anchor('comment-42')` gives a box that id, and the page shell
// scrolls to it when the address names it, as it does for a heading --
// including when the box arrives after the page's first frames, as a
// comment loaded from the server does.
import 'dart:async';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/find/find_in_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget body({bool withComment = true}) => SingleChildScrollView(
      child: Column(
        crossAxisAlignment: .start,
        children: <Widget>[
          const Text('A post'),
          for (int i = 0; i < 60; i++)
            Padding(
              padding: const .all(8),
              child: Text('Paragraph $i of the post.'),
            ),
          if (withComment)
            DVBox.list(<Widget>[
              const DVText('Ada · 3 May'),
              const DVText('Lovely photos.'),
            ]).modifier(const DVModifier().anchor('comment-42')),
          for (int i = 0; i < 10; i++) const SizedBox(height: 60),
        ],
      ),
    );

bool onScreen(WidgetTester tester, Finder finder) {
  final Rect rect = tester.getRect(finder);
  final Size screen = tester.view.physicalSize / tester.view.devicePixelRatio;
  return rect.top >= 0 && rect.bottom <= screen.height;
}

/// Shows its comment only after [delay], as one fetched after takeover.
class _Late extends StatefulWidget {
  const _Late(this.delay);
  final Duration delay;
  @override
  State<_Late> createState() => _LateState();
}

class _LateState extends State<_Late> {
  bool loaded = false;
  @override
  void initState() {
    super.initState();
    Timer(widget.delay, () {
      if (mounted) setState(() => loaded = true);
    });
  }

  @override
  Widget build(BuildContext context) => body(withComment: loaded);
}

void main() {
  test('an anchor is letters, digits, "-", "_", ":" and "."', () {
    expect(() => const DVModifier().anchor('comment 42'), throwsArgumentError);
    expect(() => const DVModifier().anchor(''), throwsArgumentError);
  });

  testWidgets('an anchor id scrolls the page to the box it marks',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Post'),
        child: body(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(onScreen(tester, find.text('Lovely photos.')), isFalse);

    final Future<bool> revealed = DVFindInPage.revealHeading('comment-42');
    await tester.pumpAndSettle();
    expect(await revealed, isTrue);
    expect(onScreen(tester, find.text('Ada · 3 May')), isTrue);
  });

  testWidgets('the page opens at an anchor its address names, even one that '
      'arrives seconds later', (WidgetTester tester) async {
    final GoRouter router = GoRouter(
      initialLocation: '/post#comment-42',
      routes: <RouteBase>[
        GoRoute(
          path: '/post',
          builder: (BuildContext context, GoRouterState state) =>
              const DVPageShell(
            spec: DVPageScaffoldSpec(title: 'Post'),
            child: _Late(Duration(seconds: 3)),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    // Frames go by while the comment is on its way, as they do in a
    // browser: following the address must outlast them.
    for (int i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();

    expect(onScreen(tester, find.text('Ada · 3 May')), isTrue);
  });
}
