/// Where each piece of a generated `.dart` file came from in its `.dv`
/// source.
///
/// A generated file is a sequence of spans. A copied span is text taken from
/// the source unchanged, so every offset in it maps to exactly one offset in
/// the source. A generated span is code the compiler wrote for a `.dv`
/// declaration (the members of a `data class`, a semicolon put back), and
/// every offset in it maps to the start of that declaration.
library;

import 'package:source_maps/source_maps.dart';
import 'package:source_span/source_span.dart';

final class DvSpan {
  const DvSpan({
    required this.outStart,
    required this.outEnd,
    required this.sourceStart,
    required this.sourceEnd,
    required this.copied,
  });

  final int outStart;
  final int outEnd;
  final int sourceStart;
  final int sourceEnd;

  /// Text copied unchanged (offsets map one to one) rather than generated.
  final bool copied;

  @override
  String toString() =>
      '${copied ? 'copy' : 'gen'} out[$outStart,$outEnd) src[$sourceStart,$sourceEnd)';
}

final class DvSourceMap {
  DvSourceMap(this.spans, {required this.source, required this.output});

  /// The identity map of a text onto itself.
  factory DvSourceMap.identity(String text) => DvSourceMap(
    [
      if (text.isNotEmpty)
        DvSpan(
          outStart: 0,
          outEnd: text.length,
          sourceStart: 0,
          sourceEnd: text.length,
          copied: true,
        ),
    ],
    source: text,
    output: text,
  );

  /// Spans in output order, covering the whole output.
  final List<DvSpan> spans;
  final String source;
  final String output;

  /// The source offset that produced [outOffset].
  int toSource(int outOffset) {
    if (spans.isEmpty) return 0;
    final span = _spanAtOutput(outOffset);
    if (span.copied) {
      return (span.sourceStart + (outOffset - span.outStart)).clamp(
        span.sourceStart,
        span.sourceEnd,
      );
    }
    return span.sourceStart;
  }

  /// Whether [outOffset] is in text copied from the source (rather than in
  /// code the compiler generated).
  bool isCopied(int outOffset) =>
      spans.isNotEmpty && _spanAtOutput(outOffset).copied;

  /// Where [sourceOffset] went in the output: its copy when it was copied, the
  /// start of the code generated for it otherwise, null when it was dropped.
  int? toOutput(int sourceOffset) {
    DvSpan? generated;
    for (final span in spans) {
      if (span.copied &&
          sourceOffset >= span.sourceStart &&
          sourceOffset < span.sourceEnd) {
        return span.outStart + (sourceOffset - span.sourceStart);
      }
      if (!span.copied &&
          generated == null &&
          sourceOffset >= span.sourceStart &&
          sourceOffset < span.sourceEnd) {
        generated = span;
      }
    }
    if (generated != null) return generated.outStart;
    // The end of the text, or the end of a copied span.
    for (final span in spans) {
      if (span.copied && sourceOffset == span.sourceEnd) {
        return span.outEnd;
      }
    }
    return null;
  }

  DvSpan _spanAtOutput(int outOffset) {
    var low = 0;
    var high = spans.length - 1;
    while (low < high) {
      final middle = (low + high + 1) >> 1;
      if (spans[middle].outStart <= outOffset) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return spans[low];
  }

  /// This map followed by [next], which maps [output] onward: the result maps
  /// [next]'s output straight back to this map's source.
  DvSourceMap then(DvSourceMap next) {
    final result = <DvSpan>[];
    for (final span in next.spans) {
      if (!span.copied) {
        final start = toSource(span.sourceStart);
        final end = span.sourceEnd > span.sourceStart
            ? toSource(span.sourceEnd - 1) + 1
            : start;
        result.add(
          DvSpan(
            outStart: span.outStart,
            outEnd: span.outEnd,
            sourceStart: start,
            sourceEnd: end < start ? start : end,
            copied: false,
          ),
        );
        continue;
      }
      // A copied span: split it along this map's spans.
      for (final inner in spans) {
        final from = span.sourceStart > inner.outStart
            ? span.sourceStart
            : inner.outStart;
        final to = span.sourceEnd < inner.outEnd
            ? span.sourceEnd
            : inner.outEnd;
        if (from >= to) continue;
        final outFrom = span.outStart + (from - span.sourceStart);
        final outTo = outFrom + (to - from);
        if (inner.copied) {
          result.add(
            DvSpan(
              outStart: outFrom,
              outEnd: outTo,
              sourceStart: inner.sourceStart + (from - inner.outStart),
              sourceEnd: inner.sourceStart + (to - inner.outStart),
              copied: true,
            ),
          );
        } else {
          result.add(
            DvSpan(
              outStart: outFrom,
              outEnd: outTo,
              sourceStart: inner.sourceStart,
              sourceEnd: inner.sourceEnd,
              copied: false,
            ),
          );
        }
      }
    }
    return DvSourceMap(result, source: source, output: next.output);
  }

  /// The map as Source Map v3 JSON, readable with `package:source_maps`.
  Map<String, Object?> toV3({required String file, required String sourceUrl}) {
    final sourceFile = SourceFile.fromString(source, url: sourceUrl);
    final outputFile = SourceFile.fromString(output, url: file);
    final builder = SourceMapBuilder();
    for (final span in spans) {
      var at = span.outStart;
      while (at < span.outEnd) {
        final sourceOffset = span.copied
            ? span.sourceStart + (at - span.outStart)
            : span.sourceStart;
        builder.addLocation(
          sourceFile.location(sourceOffset.clamp(0, source.length)),
          outputFile.location(at),
          null,
        );
        final nextLine = output.indexOf('\n', at);
        if (nextLine < 0 || nextLine + 1 >= span.outEnd) break;
        at = nextLine + 1;
      }
    }
    final json = builder.build(file);
    return {
      ...json,
      'sources': [sourceUrl],
    };
  }
}

/// Builds an output text and its map at once.
final class DvWriter {
  DvWriter(this.source);

  final String source;
  final _out = StringBuffer();
  final _spans = <DvSpan>[];

  int get length => _out.length;

  /// Copies `source[start, end)` unchanged.
  void copy(int start, int end) {
    if (end <= start) return;
    final outStart = _out.length;
    _out.write(source.substring(start, end));
    final last = _spans.isEmpty ? null : _spans.last;
    if (last != null &&
        last.copied &&
        last.outEnd == outStart &&
        last.sourceEnd == start) {
      _spans[_spans.length - 1] = DvSpan(
        outStart: last.outStart,
        outEnd: _out.length,
        sourceStart: last.sourceStart,
        sourceEnd: end,
        copied: true,
      );
      return;
    }
    _spans.add(
      DvSpan(
        outStart: outStart,
        outEnd: _out.length,
        sourceStart: start,
        sourceEnd: end,
        copied: true,
      ),
    );
  }

  /// Writes generated [text] that stands for `source[start, end)`.
  void generate(String text, int start, int end) {
    if (text.isEmpty) return;
    final outStart = _out.length;
    _out.write(text);
    final last = _spans.isEmpty ? null : _spans.last;
    if (last != null &&
        !last.copied &&
        last.outEnd == outStart &&
        last.sourceStart == start &&
        last.sourceEnd == end) {
      _spans[_spans.length - 1] = DvSpan(
        outStart: last.outStart,
        outEnd: _out.length,
        sourceStart: start,
        sourceEnd: end,
        copied: false,
      );
      return;
    }
    _spans.add(
      DvSpan(
        outStart: outStart,
        outEnd: _out.length,
        sourceStart: start,
        sourceEnd: end,
        copied: false,
      ),
    );
  }

  DvSourceMap finish() {
    final output = _out.toString();
    return DvSourceMap(List.of(_spans), source: source, output: output);
  }
}

/// One replacement of `source[start, end)`, written by [write].
final class DvEdit {
  DvEdit(this.start, this.end, this.write);
  final int start;
  final int end;
  final void Function(DvWriter writer) write;
}

/// Applies non-overlapping [edits] to [source], copying everything between
/// them, and returns the new text's map.
DvSourceMap applyEdits(String source, List<DvEdit> edits) {
  final sorted = [...edits]..sort((a, b) => a.start.compareTo(b.start));
  final writer = DvWriter(source);
  var at = 0;
  for (final edit in sorted) {
    if (edit.start < at) continue; // overlaps the previous edit: skipped
    writer.copy(at, edit.start);
    edit.write(writer);
    at = edit.end;
  }
  writer.copy(at, source.length);
  return writer.finish();
}
