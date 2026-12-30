// The semantics walker, in a browser, on markup shaped like Flutter's.
//
// Flutter wraps an app bar's title in a <header> landmark (AppBar marks its
// title as a header), and the heading sits inside it. The walker used to skip
// every element that was not an <a>, a <flt-semantics> or an <h1>..<h6>, and
// it skipped what was inside them too, so a page whose only level-1 heading
// was its app bar title was reported as having none.
@TestOn('vm')
library;

import 'dart:convert';

import 'package:dartvel_cli/src/build/chrome_launch.dart';
import 'package:dartvel_cli/src/build/semantics_capture.dart';
import 'package:puppeteer/puppeteer.dart';
import 'package:test/test.dart';

late Browser browser;

List<Map<String, Object?>> flatten(List<Object?> nodes) => <Map<String, Object?>>[
      for (final Object? node in nodes) ...<Map<String, Object?>>[
        node! as Map<String, Object?>,
        ...flatten((node as Map<String, Object?>)['children']! as List<Object?>),
      ],
    ];

Future<List<Map<String, Object?>>> capture(String body) async {
  final Page page = await browser.newPage();
  await page.setContent('<!DOCTYPE html><html><body><flt-semantics-host>$body</flt-semantics-host></body></html>');
  final String tree = await page.evaluate<String>(dvSemanticsExtractScript);
  await page.close();
  return flatten(jsonDecode(tree) as List<Object?>);
}

void main() {
  setUpAll(() async {
    browser = await puppeteer.launch(executablePath: await dvChromeExecutable(), args: dvChromeLaunchArgs);
  });
  tearDownAll(() => browser.close());

  test('a heading inside a header landmark is captured with its level', () async {
    final nodes = await capture(
        '<flt-semantics><flt-semantics><header><h1>Settings</h1></header></flt-semantics>'
        '<flt-semantics><h2>Appearance</h2></flt-semantics></flt-semantics>');
    expect(nodes.where((n) => n['level'] == 1).map((n) => n['label']), <Object?>['Settings']);
    expect(nodes.where((n) => n['level'] == 2).map((n) => n['label']), <Object?>['Appearance']);
  });

  test('links and headings inside nav and main are captured too', () async {
    final nodes = await capture(
        '<flt-semantics><nav><a href="/docs">Docs</a></nav><main><h1>Title</h1></main></flt-semantics>');
    expect(nodes.any((n) => n['href'] == '/docs' && n['label'] == 'Docs'), isTrue);
    expect(nodes.any((n) => n['level'] == 1 && n['label'] == 'Title'), isTrue);
  });

  test('a wrapper element adds no node of its own', () async {
    final nodes = await capture('<flt-semantics><header><h1>Only</h1></header></flt-semantics>');
    expect(nodes.where((n) => n['label'] == '' && n['level'] == null && n['href'] == null && (n['children']! as List).isEmpty), isEmpty);
    expect(nodes.where((n) => n['label'] == 'Only'), hasLength(1));
  });

  test('a link that asked for this tab says so and keeps its role', () async {
    final nodes = await capture(
        '<flt-semantics><a href="https://example.org/" flt-semantics-identifier="dartvel:same-tab">Example</a></flt-semantics>');
    final link = nodes.singleWhere((n) => n['href'] == 'https://example.org/');
    expect(link['role'], 'link');
    expect(link['sameTab'], isTrue);
  });

  test('a link placed in a sentence keeps its role and says it is in the sentence', () async {
    // DVWidgetSpan marks the node it places with the identifier
    // dartvel:in-sentence. It is still a link (the audit checks links by role),
    // and the document writes it inside its sentence.
    final nodes = await capture(
        '<flt-semantics><flt-semantics><span>Questions? </span></flt-semantics>'
        '<a href="/contact" flt-semantics-identifier="dartvel:in-sentence">Get a free quote</a>'
        '<flt-semantics><span>. Our</span></flt-semantics></flt-semantics>');
    final link = nodes.singleWhere((n) => n['href'] == '/contact');
    expect(link['role'], 'link');
    expect(link['inSentence'], isTrue);
    expect(nodes.where((n) => n['inSentence'] == true), hasLength(1));
  });

  test('an empty heading is left out of the tree and reported by level', () async {
    // The walk drops a node with nothing to say, so an h1 whose text comes
    // from data the capture did not have vanishes from the tree. The gate
    // needs to know it was there.
    const String body = '<flt-semantics><h1></h1></flt-semantics>'
        '<flt-semantics><h2>Rooms</h2></flt-semantics>'
        '<flt-semantics><h3 aria-label="Named"></h3></flt-semantics>';
    final nodes = await capture(body);
    expect(nodes.where((n) => n['level'] == 1), isEmpty);
    final Page page = await browser.newPage();
    await page.setContent('<!DOCTYPE html><html><body><flt-semantics-host>$body</flt-semantics-host></body></html>');
    final String levels = await page.evaluate<String>(dvEmptyHeadingsScript);
    await page.close();
    expect(jsonDecode(levels), <int>[1]);
  });

  test("a module's contribution is captured with its module, and keeps its own role", () async {
    final nodes = await capture(
        '<flt-semantics><a href="/blog" flt-semantics-identifier="dartvel:module|blog">Blog</a>'
        '<flt-semantics flt-semantics-identifier="dartvel:module|gallery"><flt-semantics><h2>Photos</h2></flt-semantics></flt-semantics>'
        '<a href="/about">About</a></flt-semantics>');
    final blog = nodes.singleWhere((n) => n['href'] == '/blog');
    expect(blog['role'], 'link');
    expect(blog['module'], 'blog');
    final card = nodes.singleWhere((n) => n['module'] == 'gallery');
    expect(card['role'], isNull);
    expect((card['children']! as List).isNotEmpty, isTrue);
    expect(nodes.singleWhere((n) => n['href'] == '/about').containsKey('module'), isFalse);
  });

  test("a row of a request-sized list is captured with its list, and keeps its own role", () async {
    final nodes = await capture(
        '<flt-semantics><flt-semantics flt-semantics-identifier="dartvel:row|rules"><flt-semantics><h3>No smoking</h3></flt-semantics></flt-semantics>'
        '<a href="/about">About</a></flt-semantics>');
    final row = nodes.singleWhere((n) => n['row'] == 'rules');
    expect(row['role'], isNull);
    expect((row['children']! as List).isNotEmpty, isTrue);
    expect(nodes.singleWhere((n) => n['href'] == '/about').containsKey('row'), isFalse);
  });
}
