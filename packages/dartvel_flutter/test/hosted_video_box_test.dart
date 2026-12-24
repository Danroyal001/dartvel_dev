// DVBox.video with a YouTube or Vimeo page link draws the site's own player
// (off the web: a button that opens the video's page), never a media player
// that would fail to open a web page as a file.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a YouTube link is the site player, named for the reader', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: DVBox.video(const DVMediaSource.url('https://youtu.be/AkFi90lZmXA'), session: const DVMediaSession(title: 'What is inside a computer')))));
    expect(find.bySemanticsLabel('Watch on YouTube: What is inside a computer'), findsOneWidget);
    expect(find.text('Watch on YouTube'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('an .mp4 link is still the media player', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: DVBox.video(const DVMediaSource.url('https://example.com/lesson.mp4')))));
    expect(find.text('Watch on YouTube'), findsNothing);
    expect(find.textContaining('Watch on'), findsNothing);
  });

  testWidgets('the Play button carries its name once, not again as a tooltip', (WidgetTester tester) async {
    // On the web the engine joins a node's label and tooltip into its
    // accessible name, so the same words in both are read twice
    // ("Play: X Play: X") and printed twice in the server-rendered page.
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: DVBox.video(const DVMediaSource.url('https://vimeo.com/76979871'), session: const DVMediaSession(title: 'Lesson one')))));
    expect(tester.getSemantics(find.bySemanticsLabel('Watch on Vimeo: Lesson one')).tooltip, isEmpty);
    semantics.dispose();
  });
}
