// The reading column every blog page sits in lays out without an error: a
// layout that throws at runtime leaves the build's capture of the page empty.
import 'package:dartvel_blog/src/listing.dart';
import 'package:dartvel_blog/src/views.dart';
import 'package:dartvel_blog/src/widgets.dart';
import 'package:dartvel_core/dartvel.dart' show DVBackendFunctionException;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/rendering.dart' show SemanticsNode;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final double width in <double>[390, 1024, 1366]) {
    testWidgets('the reading column lays out at $width wide', (WidgetTester tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: Builder(builder: (BuildContext context) => blogColumn(context, const <Widget>[DVText('A post')]))),
      ));
      expect(tester.takeException(), isNull);
      expect(find.text('A post'), findsOneWidget);
      expect(tester.getSize(find.text('A post')).width, lessThanOrEqualTo(720));
    });
  }

  final BlogPostView post = BlogPostView(
    id: 'a', slug: 'a', title: 'Hello', summary: 'About it', body: 'One.\n\nTwo.',
    category: 'News', tags: 'dart, web', author: 'Ada', published: true, publishAt: DateTime.utc(2026, 12, 1),
  );
  for (final double width in <double>[390, 1366]) {
    testWidgets('a list page and a post page lay out at $width wide', (WidgetTester tester) async {
      tester.view.physicalSize = Size(width, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final BlogListing listing = blogListingPage(<BlogPostView>[post], blogTitle: 'Blog', page: 1, pages: 2);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Builder(builder: (BuildContext context) => blogListingView(context, listing, description: 'Notes'))))));
      expect(tester.takeException(), isNull);
      expect(find.text('Hello'), findsOneWidget);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Builder(builder: (BuildContext context) => blogPostView(context, post))))));
      expect(tester.takeException(), isNull);
      expect(find.text('Two.'), findsOneWidget);
    });
  }

  testWidgets('a list page waiting for its posts is already headed by what it lists', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (BuildContext context) =>
        blogListingWaiting(context, blogTitle: 'Journal', filter: const BlogFilter.tag('web'), error: null)))));
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Tagged web'), findsOneWidget);
    final SemanticsNode node = tester.getSemantics(find.bySemanticsLabel('Tagged web'));
    expect(node.flagsCollection.isHeader || node.headingLevel == 1, isTrue);
    semantics.dispose();
  });

  // A post that is not there -- never published, withdrawn, or one whose
  // record cannot be read -- answers 404 with the server's own words. The
  // page says that, not that the reader's connection failed.
  testWidgets('a post that is not there says so, not that the connection failed',
      (WidgetTester tester) async {
    Future<void> note(Object? error) => tester.pumpWidget(MaterialApp(
          home: Scaffold(body: Builder(builder: (BuildContext context) => blogNote(context, error))),
        ));
    await note(const DVBackendFunctionException(404, 'There is no post at this address.'));
    expect(find.text('There is no post at this address.'), findsOneWidget);
    expect(find.textContaining('connection'), findsNothing);
    await note(const DVBackendFunctionException(503, 'Service Unavailable'));
    expect(find.text('The blog could not be loaded. Check your connection and try again.'),
        findsOneWidget);
  });
}
