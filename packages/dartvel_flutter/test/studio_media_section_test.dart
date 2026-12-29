// Studio's Media screen and its picker, against the real Studio API in this
// process over a memory store: files are uploaded, found, described, linked
// and deleted the way a person does it, and the page builder's picture and a
// data model's picture fields choose a stored file instead of a typed URL.
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart' as core;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final Uint8List _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

void main() {
  group('the size of a chosen picture', _pictureSizeTests);
  late core.DVMemoryFileStorageAdapter files;
  late DVStudioClient client;

  setUp(() {
    files = core.DVMemoryFileStorageAdapter();
    client = DVStudioClient(dvStudioInProcessTransport(core.DVStudioApi(
      database: core.DVMemoryRecordEngine(),
      files: files,
      caller: (_) async => 'owner-1',
    )));
  });

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1366, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Material(child: child)));
    await tester.pumpAndSettle();
  }

  testWidgets('upload, find, describe, copy the link and delete a file',
      (WidgetTester tester) async {
    await tester.runAsync(() => client.uploadMedia('beach.png', _png));
    String? opened;
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform, (MethodCall call) async {
      if (call.method == 'Clipboard.setData') {
        copied = '${(call.arguments as Map)['text']}';
      }
      return null;
    });
    await pump(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) =>
            DVStudioMediaSection(
          client: client,
          file: opened,
          onSelect: (String? key) => setState(() => opened = key),
          pickUpload: () async =>
              DVStudioMediaUpload(name: 'Mountain View.png', bytes: _png),
        ),
      ),
    );
    await tester.runAsync(() async {});
    await tester.pumpAndSettle();
    expect(find.text('beach.png'), findsOneWidget);
    expect(find.text('1 file'), findsOneWidget);

    // Upload through the picker the section was given.
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-media-upload')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('2 files'), findsOneWidget);
    expect(opened, startsWith('uploads/mountain-view-'));

    // Search.
    await tester.enterText(
        find.descendant(
            of: find.byKey(const ValueKey<String>('dv-studio-media-search')),
            matching: find.byType(EditableText)),
        'beach');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('1 file'), findsOneWidget);

    // Open it: its own key is what the address follows.
    await tester.tap(find.text('beach.png').first);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(opened, startsWith('uploads/beach-'));
    expect(find.text('1 × 1 pixels'), findsOneWidget);

    // Alt text.
    await tester.enterText(
        find.descendant(
            of: find.byKey(const ValueKey<String>('dv-studio-media-alt')),
            matching: find.byType(EditableText)),
        'Waves on a beach');
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-media-alt-save')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('Alt text saved.'), findsOneWidget);
    final ({DVStudioMediaItem file, List<String> usedOn}) saved =
        (await tester.runAsync(() => client.mediaFile(opened!)))!;
    expect(saved.file.alt, 'Waves on a beach');

    // Copy link.
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-media-copy')));
    await tester.pumpAndSettle();
    expect(copied, endsWith('/_dartvel/media/${saved.file.key}'));

    // Delete, after saying so.
    await tester.tap(find.byKey(const ValueKey<String>('dv-studio-media-delete')));
    await tester.pumpAndSettle();
    expect(find.text('Delete beach.png?'), findsOneWidget);
    await tester.tap(
        find.byKey(const ValueKey<String>('dv-studio-media-delete-confirm')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(opened, isNull);
    expect(await tester.runAsync(() => files.exists(saved.file.key)), isFalse);
  });

  testWidgets('"Choose from Media" answers the file chosen in the picker',
      (WidgetTester tester) async {
    final DVStudioMediaItem uploaded =
        (await tester.runAsync(() => client.uploadMedia('logo.png', _png)))!;
    DVStudioMediaItem? chosen;
    await pump(
      tester,
      DVStudioMediaScope(
        client: client,
        child: Builder(
          builder: (BuildContext context) => DVStudioMediaChooseButton(
            onChosen: (DVStudioMediaItem file) => chosen = file,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(DVStudioMediaChooseButton));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('Choose from Media'), findsOneWidget);
    await tester.tap(find.text('logo.png'));
    await tester.pumpAndSettle();
    expect(chosen?.key, uploaded.key);
    expect(dvStudioMediaAddress(chosen!), '/_dartvel/media/${uploaded.key}');
  });

  testWidgets('without a Media library the button is not drawn',
      (WidgetTester tester) async {
    await pump(tester,
        DVStudioMediaChooseButton(onChosen: (DVStudioMediaItem _) {}));
    expect(find.byType(DVStudioIconButton), findsNothing);
  });

  testWidgets('the page builder picture takes a file from Media',
      (WidgetTester tester) async {
    final DVStudioMediaItem uploaded = (await tester.runAsync(() async {
      final DVStudioMediaItem file = await client.uploadMedia('hero.png', _png);
      return client.describeMedia(file.key, 'A smiling team');
    }))!;
    final DVStudioEditorController controller = DVStudioEditorController(
      DVPageDocument(
        route: '/',
        root: DVPageNode(
          id: 'root',
          type: 'box',
          children: <DVPageNode>[DVPageNode.image('')],
        ),
      ),
    );
    final String imageId = controller.document.root.children.first.id;
    controller.select(imageId);
    await pump(
      tester,
      DVStudioMediaScope(
        client: client,
        child: DVStudioInspector(controller: controller),
      ),
    );
    final Finder button = find.byKey(
        ValueKey<String>('dv-studio-inspector-$imageId-src-media'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('hero.png'));
    await tester.pumpAndSettle();
    final DVPageNode image = controller.document.root.children.first;
    expect(image.properties['src'], '/_dartvel/media/${uploaded.key}');
    expect(image.properties['alt'], 'A smiling team');
  });

  test('picture and file fields are the ones offered Media', () {
    for (final String name in <String>[
      'photo',
      'coverImage',
      'logoUrl',
      'attachment',
      'avatar',
    ]) {
      expect(dvStudioFieldHoldsFile(name), isTrue, reason: name);
    }
    for (final String name in <String>['title', 'price', 'email']) {
      expect(dvStudioFieldHoldsFile(name), isFalse, reason: name);
    }
  });
}

// Choosing a picture from the Media library for a record also fills the
// record's width and height from the file, rather than leaving a person to
// type them: the gallery's photo (`image`, `width`, `height`), or a field's
// own pair (`cover`, `coverWidth`, `coverHeight`).
void _pictureSizeTests() {
  const DVStudioMediaItem picture = DVStudioMediaItem(
    key: 'uploads/beach-a1b2c3.jpg',
    name: 'beach.jpg',
    contentType: 'image/jpeg',
    width: 1600,
    height: 900,
    link: '/_dartvel/media/uploads/beach-a1b2c3.jpg',
  );
  List<DVStudioField> fields(List<(String, String)> named) =>
      <DVStudioField>[for (final (String name, String type) in named) DVStudioField(name: name, type: type)];

  test('a picture chosen for a record fills its width and height', () {
    expect(
      dvStudioMediaPickValues(fields(<(String, String)>[('image', 'String'), ('width', 'int?'), ('height', 'int?')]), 'image', picture),
      <String, Object?>{'image': '/_dartvel/media/uploads/beach-a1b2c3.jpg', 'width': 1600, 'height': 900},
    );
  });

  test('a field with a pair of its own fills that pair', () {
    expect(
      dvStudioMediaPickValues(
          fields(<(String, String)>[('cover', 'String'), ('coverWidth', 'int?'), ('coverHeight', 'int?'), ('width', 'int?'), ('height', 'int?')]),
          'cover',
          picture),
      <String, Object?>{'cover': '/_dartvel/media/uploads/beach-a1b2c3.jpg', 'coverWidth': 1600, 'coverHeight': 900},
    );
  });

  test('no size fields, or a file with no size, fills the address alone', () {
    expect(dvStudioMediaPickValues(fields(<(String, String)>[('image', 'String')]), 'image', picture),
        <String, Object?>{'image': '/_dartvel/media/uploads/beach-a1b2c3.jpg'});
    const DVStudioMediaItem document = DVStudioMediaItem(key: 'uploads/notes-a1b2c3.pdf', name: 'notes.pdf', link: '/_dartvel/media/uploads/notes-a1b2c3.pdf');
    expect(dvStudioMediaPickValues(fields(<(String, String)>[('file', 'String'), ('width', 'int?'), ('height', 'int?')]), 'file', document),
        <String, Object?>{'file': '/_dartvel/media/uploads/notes-a1b2c3.pdf'});
  });

  test('a width that is not a number is left alone', () {
    expect(dvStudioMediaPickValues(fields(<(String, String)>[('image', 'String'), ('width', 'String'), ('height', 'String')]), 'image', picture),
        <String, Object?>{'image': '/_dartvel/media/uploads/beach-a1b2c3.jpg'});
  });
}
