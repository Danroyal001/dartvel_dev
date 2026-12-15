/// Reads a .pptx (a zip of XML) into a [PptxDeck]: slides in the order of the
/// deck's slide list, with their layouts' and masters' decorations, the
/// placeholders positioned and styled by inheritance, theme colours resolved,
/// and the speaker notes.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/painting.dart' show HSLColor;
import 'package:xml/xml.dart';

import '../documents.dart' show DVDocumentUnavailable;
import 'pptx_model.dart';

extension _Xml on XmlElement {
  Iterable<XmlElement> kids(String local) => childElements.where((XmlElement e) => e.name.local == local);
  XmlElement? kid(String local) => kids(local).firstOrNull;
  String? attr(String local) {
    for (final XmlAttribute a in attributes) {
      if (a.name.local == local) return a.value;
    }
    return null;
  }

  int? intAttr(String local) => int.tryParse(attr(local) ?? '');
  bool? boolAttr(String local) {
    final String? value = attr(local);
    if (value == null) return null;
    return value == '1' || value == 'true';
  }
}

const Set<String> _pictureExtensions = <String>{'png', 'jpg', 'jpeg', 'gif', 'bmp', 'webp'};

/// A paragraph level's properties while they are being inherited: a null is
/// "not said here".
class _Props {
  double? size;
  bool? bold;
  bool? italic;
  bool? underline;
  ui.Color? color;
  String? font;
  String? align;
  double? marginLeft;
  double? indent;
  String? bullet; // '' for none
  bool? numbered;
  double? spaceBeforePoints;
  double? spaceBeforePercent;
  double? spaceAfterPoints;
  double? spaceAfterPercent;
  double? lineSpacing;

  _Props copy() => _Props()
    ..size = size
    ..bold = bold
    ..italic = italic
    ..underline = underline
    ..color = color
    ..font = font
    ..align = align
    ..marginLeft = marginLeft
    ..indent = indent
    ..bullet = bullet
    ..numbered = numbered
    ..spaceBeforePoints = spaceBeforePoints
    ..spaceBeforePercent = spaceBeforePercent
    ..spaceAfterPoints = spaceAfterPoints
    ..spaceAfterPercent = spaceAfterPercent
    ..lineSpacing = lineSpacing;
}

/// A part of the package with its relationships.
class _Part {
  _Part(this.path, this.xml, this.rels);
  final String path;
  final XmlDocument xml;

  /// `rId` to (type tail, resolved path).
  final Map<String, (String, String)> rels;

  XmlElement get root => xml.rootElement;

  String? target(String id) => rels[id]?.$2;
  String? firstOfType(String type) {
    for (final (String, String) rel in rels.values) {
      if (rel.$1 == type) return rel.$2;
    }
    return null;
  }
}

/// A placeholder found on a layout or master.
class _Placeholder {
  _Placeholder(this.element, this.type, this.index);
  final XmlElement element;
  final String type;
  final int? index;
}

final class PptxReader {
  PptxReader._(this._files);

  final Map<String, Uint8List> _files;
  final Map<String, _Part> _parts = <String, _Part>{};

  /// Reads [bytes] as a .pptx. Throws [DVDocumentUnavailable] with the reason
  /// when it is not one.
  static PptxDeck read(String name, Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } on Object {
      throw DVDocumentUnavailable(name, 'It is not a PowerPoint file, or it is damaged.');
    }
    final Map<String, Uint8List> files = <String, Uint8List>{
      for (final ArchiveFile file in archive.files)
        if (file.isFile) file.name: Uint8List.fromList(file.content),
    };
    if (!files.containsKey('ppt/presentation.xml')) {
      throw DVDocumentUnavailable(name, 'It is not a PowerPoint file: there is no presentation in it.');
    }
    try {
      return PptxReader._(files)._deck();
    } on XmlException catch (error) {
      throw DVDocumentUnavailable(name, 'A part of the file is damaged: ${error.message}');
    } on DVDocumentUnavailable {
      rethrow;
    } on Object catch (error) {
      throw DVDocumentUnavailable(name, 'The file could not be read: $error');
    }
  }

  // ---- package ----

  static String _resolve(String basePart, String target) {
    if (target.startsWith('/')) return target.substring(1);
    final List<String> parts = basePart.split('/')..removeLast();
    for (final String piece in target.split('/')) {
      if (piece == '..') {
        if (parts.isNotEmpty) parts.removeLast();
      } else if (piece != '.' && piece.isNotEmpty) {
        parts.add(piece);
      }
    }
    return parts.join('/');
  }

  _Part? _part(String? path) {
    if (path == null) return null;
    final _Part? known = _parts[path];
    if (known != null) return known;
    final Uint8List? bytes = _files[path];
    if (bytes == null) return null;
    final XmlDocument xml = XmlDocument.parse(utf8.decode(bytes, allowMalformed: true));
    final String relsPath = '${path.substring(0, path.lastIndexOf('/') + 1)}_rels/${path.split('/').last}.rels';
    final Map<String, (String, String)> rels = <String, (String, String)>{};
    final Uint8List? relBytes = _files[relsPath];
    if (relBytes != null) {
      for (final XmlElement rel in XmlDocument.parse(utf8.decode(relBytes, allowMalformed: true)).rootElement.childElements) {
        final String? id = rel.getAttribute('Id');
        final String? type = rel.getAttribute('Type');
        final String? target = rel.getAttribute('Target');
        if (id == null || type == null || target == null) continue;
        if (rel.getAttribute('TargetMode') == 'External') continue;
        rels[id] = (type.split('/').last, _resolve(path, target));
      }
    }
    return _parts[path] = _Part(path, xml, rels);
  }

  // ---- deck ----

  PptxDeck _deck() {
    final _Part presentation = _part('ppt/presentation.xml')!;
    final XmlElement? sldSz = presentation.root.kid('sldSz');
    final ui.Size size = ui.Size(
      (sldSz?.intAttr('cx') ?? 9144000).toDouble(),
      (sldSz?.intAttr('cy') ?? 5143500).toDouble(),
    );
    final List<PptxSlide> slides = <PptxSlide>[];
    final XmlElement? list = presentation.root.kid('sldIdLst');
    for (final XmlElement id in list?.kids('sldId') ?? const <XmlElement>[]) {
      final String? rid = id.attr('id') == null ? null : id.attributes.where((XmlAttribute a) => a.name.prefix == 'r').firstOrNull?.value;
      final _Part? slide = _part(rid == null ? null : presentation.target(rid));
      if (slide == null) continue;
      if (slide.root.boolAttr('show') == false) continue;
      slides.add(_slide(slide, size));
    }
    final Map<String, Uint8List> media = <String, Uint8List>{
      for (final MapEntry<String, Uint8List> file in _files.entries)
        if (file.key.startsWith('ppt/media/') && _pictureExtensions.contains(file.key.split('.').last.toLowerCase())) file.key: file.value,
    };
    return PptxDeck(size: size, slides: slides, media: media);
  }

  // ---- slide ----

  PptxSlide _slide(_Part slide, ui.Size size) {
    final _Part? layout = _part(slide.firstOfType('slideLayout'));
    final _Part? master = _part(layout?.firstOfType('slideMaster'));
    final _Part? theme = _part(master?.firstOfType('theme'));
    final _Context context = _Context(
      reader: this,
      theme: _themeColors(theme),
      fonts: _themeFonts(theme),
      colorMap: _colorMap(master),
      slide: slide,
      layout: layout,
      master: master,
    );

    final List<String> warnings = <String>[];
    final List<PptxShape> shapes = <PptxShape>[];
    // The master's and layout's own shapes (no placeholders) go under the slide.
    final bool showMaster = slide.root.boolAttr('showMasterSp') != false;
    if (showMaster) {
      for (final (_Part? part, _Part? owner) in <(_Part?, _Part?)>[(master, master), (layout, layout)]) {
        if (part == null) continue;
        if (part == layout && layout?.root.boolAttr('showMasterSp') == false) shapes.clear();
        final _Context inherited = _Context(
            reader: this, theme: context.theme, fonts: context.fonts, colorMap: context.colorMap, slide: owner!, layout: null, master: master);
        _shapes(_tree(part), inherited, _Transform.identity, shapes, <String>[], decoration: true);
      }
    }
    _shapes(_tree(slide), context, _Transform.identity, shapes, warnings);

    final StringBuffer text = StringBuffer();
    _text(_tree(slide), text);
    return PptxSlide(
      background: _background(slide, context) ?? _background(layout, context) ?? _background(master, context),
      shapes: shapes,
      notes: _notes(slide),
      text: text.toString().trimRight(),
      warnings: warnings,
    );
  }

  XmlElement? _tree(_Part? part) => part?.root.kid('cSld')?.kid('spTree');

  PptxFill? _background(_Part? part, _Context context) {
    if (part == null) return null;
    final XmlElement? bg = part.root.kid('cSld')?.kid('bg');
    if (bg == null) return null;
    final XmlElement? properties = bg.kid('bgPr');
    if (properties != null) return _fill(properties, context, part);
    final XmlElement? reference = bg.kid('bgRef');
    if (reference != null) {
      final ui.Color? colour = _colorIn(reference, context);
      return colour == null ? null : PptxSolid(colour);
    }
    return null;
  }

  String _notes(_Part slide) {
    final _Part? notes = _part(slide.firstOfType('notesSlide'));
    final XmlElement? tree = _tree(notes);
    if (tree == null) return '';
    final List<String> lines = <String>[];
    for (final XmlElement shape in tree.kids('sp')) {
      final XmlElement? ph = shape.kid('nvSpPr')?.kid('nvPr')?.kid('ph');
      if (ph == null || (ph.attr('type') ?? '') != 'body') continue;
      for (final XmlElement paragraph in shape.kid('txBody')?.kids('p') ?? const <XmlElement>[]) {
        lines.add(_plainText(paragraph));
      }
    }
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    return lines.join('\n');
  }

  static String _plainText(XmlElement paragraph) {
    final StringBuffer out = StringBuffer();
    for (final XmlElement piece in paragraph.childElements) {
      switch (piece.name.local) {
        case 'r' || 'fld':
          out.write(piece.kid('t')?.innerText ?? '');
        case 'br':
          out.write('\n');
      }
    }
    return out.toString();
  }

  /// What a slide says: each text shape's paragraphs, in drawing order; the
  /// slide number, date and footer placeholders are not what it says.
  void _text(XmlElement? tree, StringBuffer out) {
    if (tree == null) return;
    for (final XmlElement shape in tree.childElements) {
      switch (shape.name.local) {
        case 'sp':
          final String? type = shape.kid('nvSpPr')?.kid('nvPr')?.kid('ph')?.attr('type');
          if (type == 'sldNum' || type == 'dt' || type == 'ftr') continue;
          for (final XmlElement paragraph in shape.kid('txBody')?.kids('p') ?? const <XmlElement>[]) {
            final String line = _plainText(paragraph);
            if (line.isNotEmpty) out.writeln(line);
          }
        case 'grpSp':
          _text(shape, out);
      }
    }
  }

  // ---- theme ----

  Map<String, ui.Color> _themeColors(_Part? theme) {
    final Map<String, ui.Color> colors = <String, ui.Color>{};
    final XmlElement? scheme = theme?.root.kid('themeElements')?.kid('clrScheme');
    for (final XmlElement entry in scheme?.childElements ?? const <XmlElement>[]) {
      final XmlElement? value = entry.childElements.firstOrNull;
      if (value == null) continue;
      final String? hex = value.name.local == 'sysClr' ? value.attr('lastClr') : value.attr('val');
      final ui.Color? colour = hex == null ? null : _hex(hex);
      if (colour != null) colors[entry.name.local] = colour;
    }
    return colors;
  }

  ({String major, String minor}) _themeFonts(_Part? theme) {
    final XmlElement? fonts = theme?.root.kid('themeElements')?.kid('fontScheme');
    return (
      major: fonts?.kid('majorFont')?.kid('latin')?.attr('typeface') ?? 'sans-serif',
      minor: fonts?.kid('minorFont')?.kid('latin')?.attr('typeface') ?? 'sans-serif',
    );
  }

  Map<String, String> _colorMap(_Part? master) {
    final Map<String, String> map = <String, String>{
      'bg1': 'lt1', 'tx1': 'dk1', 'bg2': 'lt2', 'tx2': 'dk2', //
    };
    final XmlElement? clrMap = master?.root.kid('clrMap');
    for (final XmlAttribute attribute in clrMap?.attributes ?? const <XmlAttribute>[]) {
      map[attribute.name.local] = attribute.value;
    }
    return map;
  }

  static ui.Color? _hex(String hex) {
    if (hex.length != 6) return null;
    final int? value = int.tryParse(hex, radix: 16);
    return value == null ? null : ui.Color(0xFF000000 | value);
  }

  static const Map<String, int> _presetColors = <String, int>{
    'black': 0x000000, 'white': 0xFFFFFF, 'red': 0xFF0000, 'green': 0x008000, 'blue': 0x0000FF, //
    'yellow': 0xFFFF00, 'gray': 0x808080, 'grey': 0x808080, 'orange': 0xFFA500, 'purple': 0x800080,
  };

  /// The colour a `<a:solidFill>`-style parent holds as its child.
  ui.Color? _colorIn(XmlElement? parent, _Context context) {
    if (parent == null) return null;
    for (final XmlElement element in parent.childElements) {
      final ui.Color? base = switch (element.name.local) {
        'srgbClr' => _hex(element.attr('val') ?? ''),
        'sysClr' => _hex(element.attr('lastClr') ?? ''),
        'prstClr' => _presetColors[element.attr('val')] == null ? null : ui.Color(0xFF000000 | _presetColors[element.attr('val')]!),
        'schemeClr' => context.schemeColor(element.attr('val') ?? ''),
        _ => null,
      };
      if (base != null) return _modify(base, element);
    }
    return null;
  }

  ui.Color _modify(ui.Color base, XmlElement element) {
    ui.Color colour = base;
    for (final XmlElement change in element.childElements) {
      final double? value = (change.intAttr('val'))?.toDouble();
      if (value == null) continue;
      final double fraction = value / 100000;
      switch (change.name.local) {
        case 'lumMod':
          final HSLColor hsl = HSLColor.fromColor(colour);
          colour = hsl.withLightness((hsl.lightness * fraction).clamp(0, 1)).toColor();
        case 'lumOff':
          final HSLColor hsl = HSLColor.fromColor(colour);
          colour = hsl.withLightness((hsl.lightness + fraction).clamp(0, 1)).toColor();
        case 'satMod':
          final HSLColor hsl = HSLColor.fromColor(colour);
          colour = hsl.withSaturation((hsl.saturation * fraction).clamp(0, 1)).toColor();
        case 'tint':
          colour = ui.Color.lerp(const ui.Color(0xFFFFFFFF), colour, fraction)!;
        case 'shade':
          colour = ui.Color.lerp(const ui.Color(0xFF000000), colour, fraction)!;
        case 'alpha':
          colour = colour.withValues(alpha: fraction.clamp(0, 1));
      }
    }
    return colour;
  }

  // ---- fills ----

  PptxFill? _fill(XmlElement properties, _Context context, _Part owner) {
    for (final XmlElement element in properties.childElements) {
      switch (element.name.local) {
        case 'noFill':
          return null;
        case 'solidFill':
          final ui.Color? colour = _colorIn(element, context);
          return colour == null ? null : PptxSolid(colour);
        case 'gradFill':
          final List<ui.Color> colours = <ui.Color>[];
          final List<double> positions = <double>[];
          for (final XmlElement stop in element.kid('gsLst')?.kids('gs') ?? const <XmlElement>[]) {
            final ui.Color? colour = _colorIn(stop, context);
            if (colour == null) continue;
            colours.add(colour);
            positions.add(((stop.intAttr('pos') ?? 0) / 100000).clamp(0, 1).toDouble());
          }
          if (colours.isEmpty) return null;
          if (colours.length == 1) return PptxSolid(colours.single);
          final double angle = ((element.kid('lin')?.intAttr('ang') ?? 0) / 60000);
          return PptxGradient(colours, positions, angle);
        case 'blipFill':
          final String? id = element.kid('blip')?.attributes.where((XmlAttribute a) => a.name.local == 'embed').firstOrNull?.value;
          final String? path = id == null ? null : owner.target(id);
          return path == null ? null : PptxPictureFill(path);
      }
    }
    return null;
  }

  // ---- shapes ----

  static const Set<String> _drawnGeometries = <String>{
    'rect', 'roundRect', 'ellipse', 'triangle', 'diamond', 'line', 'straightConnector1', //
  };

  void _shapes(XmlElement? tree, _Context context, _Transform transform, List<PptxShape> out, List<String> warnings, {bool decoration = false}) {
    if (tree == null) return;
    for (final XmlElement element in tree.childElements) {
      switch (element.name.local) {
        case 'sp':
          final XmlElement? ph = element.kid('nvSpPr')?.kid('nvPr')?.kid('ph');
          if (decoration && ph != null) continue;
          final PptxShape? shape = _shape(element, context, transform, warnings, ph);
          if (shape != null) out.add(shape);
        case 'cxnSp':
          final PptxShape? shape = _shape(element, context, transform, warnings, null, connector: true);
          if (shape != null) out.add(shape);
        case 'pic':
          final PptxShape? shape = _picture(element, context, transform, warnings);
          if (shape != null) out.add(shape);
        case 'grpSp':
          final XmlElement? xfrm = element.kid('grpSpPr')?.kid('xfrm');
          _shapes(element, context, transform.group(xfrm), out, warnings, decoration: decoration);
        case 'graphicFrame':
          if (decoration) continue;
          final String name = element.kid('nvGraphicFramePr')?.kid('cNvPr')?.attr('name') ?? 'object';
          final String uri = element.kid('graphic')?.kid('graphicData')?.attr('uri') ?? '';
          final String kind = uri.endsWith('/chart') ? 'chart' : (uri.endsWith('/table') ? 'table' : (uri.contains('diagram') ? 'diagram' : 'object'));
          warnings.add('A $kind ("$name") is not drawn.');
      }
    }
  }

  ui.Rect? _box(XmlElement? xfrm, _Transform transform) {
    final XmlElement? off = xfrm?.kid('off');
    final XmlElement? ext = xfrm?.kid('ext');
    if (off == null || ext == null) return null;
    return transform.apply(ui.Rect.fromLTWH(
      (off.intAttr('x') ?? 0).toDouble(),
      (off.intAttr('y') ?? 0).toDouble(),
      (ext.intAttr('cx') ?? 0).toDouble(),
      (ext.intAttr('cy') ?? 0).toDouble(),
    ));
  }

  /// The layout's and the master's placeholder that a slide's [ph] takes its
  /// position and style from.
  List<_Placeholder> _inheritedFrom(_Context context, XmlElement ph) {
    final String type = ph.attr('type') ?? 'body';
    final int? index = ph.intAttr('idx');
    final List<_Placeholder> found = <_Placeholder>[];
    for (final _Part? part in <_Part?>[context.layout, context.master]) {
      final XmlElement? tree = _tree(part);
      if (tree == null) continue;
      _Placeholder? match;
      for (final XmlElement shape in tree.kids('sp')) {
        final XmlElement? candidate = shape.kid('nvSpPr')?.kid('nvPr')?.kid('ph');
        if (candidate == null) continue;
        final String candidateType = candidate.attr('type') ?? 'body';
        final int? candidateIndex = candidate.intAttr('idx');
        final bool sameKind = _kind(candidateType) == _kind(type);
        final bool byIndex = part == context.layout && index != null && candidateIndex == index && sameKind;
        if (byIndex) {
          match = _Placeholder(shape, candidateType, candidateIndex);
          break;
        }
        if (sameKind && (index == null || candidateIndex == null || part == context.master)) {
          match ??= _Placeholder(shape, candidateType, candidateIndex);
        }
      }
      if (match != null) found.add(match);
    }
    return found;
  }

  static String _kind(String type) => switch (type) {
        'title' || 'ctrTitle' => 'title',
        'body' || 'subTitle' || 'obj' || 'tbl' || 'chart' => 'body',
        _ => type,
      };

  PptxShape? _shape(XmlElement element, _Context context, _Transform transform, List<String> warnings, XmlElement? ph, {bool connector = false}) {
    final XmlElement? properties = element.kid('spPr');
    final List<_Placeholder> inherited = ph == null ? const <_Placeholder>[] : _inheritedFrom(context, ph);

    XmlElement? xfrm = properties?.kid('xfrm');
    ui.Rect? box = _box(xfrm, transform);
    if (box == null) {
      for (final _Placeholder source in inherited) {
        final XmlElement? inheritedXfrm = source.element.kid('spPr')?.kid('xfrm');
        box = _box(inheritedXfrm, transform);
        if (box != null) {
          xfrm = inheritedXfrm;
          break;
        }
      }
    }
    if (box == null) return null;

    final String name = element.kid('nvSpPr')?.kid('cNvPr')?.attr('name') ?? element.kid('nvCxnSpPr')?.kid('cNvPr')?.attr('name') ?? 'shape';
    String geometry = 'rect';
    double cornerRatio = 0.16667;
    final XmlElement? preset = properties?.kid('prstGeom');
    if (preset != null) {
      geometry = preset.attr('prst') ?? 'rect';
      final String? formula = preset.kid('avLst')?.kids('gd').where((XmlElement g) => g.attr('name') == 'adj').firstOrNull?.attr('fmla');
      final int? adjust = int.tryParse((formula ?? '').replaceFirst('val ', ''));
      if (adjust != null) cornerRatio = (adjust / 100000).clamp(0, 0.5).toDouble();
      if (!_drawnGeometries.contains(geometry)) {
        warnings.add('The shape "$name" ($geometry) is drawn as a rectangle.');
        geometry = 'rect';
      }
    } else if (properties?.kid('custGeom') != null) {
      warnings.add('The shape "$name" has a custom outline and is drawn as a rectangle.');
    }
    final bool isLine = connector || geometry == 'line' || geometry == 'straightConnector1';

    final XmlElement? style = element.kid('style');
    PptxFill? fill;
    if (properties != null && _hasFillElement(properties)) {
      fill = _fill(properties, context, context.slide);
    } else if (properties?.kid('xfrm') != null || ph == null) {
      // A shape that says nothing of its fill takes its style's, when it has one.
      final XmlElement? reference = style?.kid('fillRef');
      if (reference != null && (reference.intAttr('idx') ?? 0) != 0 && !isLine) {
        final ui.Color? colour = _colorIn(reference, context);
        if (colour != null) fill = PptxSolid(colour);
      }
    }
    if (fill == null && properties != null && !_hasFillElement(properties)) {
      for (final _Placeholder source in inherited) {
        final XmlElement? inheritedProperties = source.element.kid('spPr');
        if (inheritedProperties != null && _hasFillElement(inheritedProperties)) {
          fill = _fill(inheritedProperties, context, context.master ?? context.slide);
          break;
        }
      }
    }

    PptxLine? line;
    final XmlElement? outline = properties?.kid('ln');
    if (outline != null && outline.kid('noFill') == null) {
      final ui.Color? colour = _colorIn(outline.kid('solidFill'), context);
      final ui.Color? styled = colour ?? _colorIn(style?.kid('lnRef'), context);
      if (styled != null) line = PptxLine(styled, (outline.intAttr('w') ?? 12700).toDouble() * transform.scaleX);
    } else if (outline == null) {
      final XmlElement? reference = style?.kid('lnRef');
      final ui.Color? colour = (reference?.intAttr('idx') ?? 0) == 0 ? null : _colorIn(reference, context);
      if (colour != null) line = PptxLine(colour, 12700);
    }
    if (isLine && line == null) {
      final ui.Color? colour = _colorIn(style?.kid('lnRef'), context);
      line = PptxLine(colour ?? const ui.Color(0xFF000000), 12700);
    }

    final PptxText? text = _textBody(element.kid('txBody'), context, ph, inherited, transform);
    if (fill == null && line == null && (text == null || text.paragraphs.every((PptxParagraph p) => p.runs.isEmpty))) return null;
    return PptxShape(
      box: box,
      rotation: (xfrm?.intAttr('rot') ?? 0) / 60000,
      flipH: xfrm?.boolAttr('flipH') ?? false,
      flipV: xfrm?.boolAttr('flipV') ?? false,
      geometry: geometry,
      cornerRatio: cornerRatio,
      fill: fill,
      line: line,
      text: text,
      isLine: isLine,
    );
  }

  static bool _hasFillElement(XmlElement properties) =>
      properties.childElements.any((XmlElement e) => const <String>{'noFill', 'solidFill', 'gradFill', 'blipFill', 'pattFill'}.contains(e.name.local));

  PptxShape? _picture(XmlElement element, _Context context, _Transform transform, List<String> warnings) {
    final XmlElement? properties = element.kid('spPr');
    final ui.Rect? box = _box(properties?.kid('xfrm'), transform);
    final XmlElement? blip = element.kid('blipFill')?.kid('blip');
    final String? id = blip?.attributes.where((XmlAttribute a) => a.name.local == 'embed').firstOrNull?.value;
    final String? path = id == null ? null : context.slide.target(id) ?? context.layout?.target(id) ?? context.master?.target(id);
    final String name = element.kid('nvPicPr')?.kid('cNvPr')?.attr('name') ?? 'picture';
    if (box == null) return null;
    if (path == null) {
      warnings.add('The picture "$name" is not in the file.');
      return null;
    }
    final String extension = path.split('.').last.toLowerCase();
    if (!_pictureExtensions.contains(extension)) {
      warnings.add('The picture "$name" is a .$extension, which is not drawn.');
      return null;
    }
    if (element.kid('nvPicPr')?.kid('nvPr')?.kid('videoFile') != null) {
      warnings.add('The video "$name" is shown as its poster picture.');
    }
    final XmlElement? source = element.kid('blipFill')?.kid('srcRect');
    final ui.Rect? crop = source == null
        ? null
        : ui.Rect.fromLTRB(
            (source.intAttr('l') ?? 0) / 100000,
            (source.intAttr('t') ?? 0) / 100000,
            (source.intAttr('r') ?? 0) / 100000,
            (source.intAttr('b') ?? 0) / 100000,
          );
    final XmlElement? xfrm = properties?.kid('xfrm');
    return PptxShape(
      box: box,
      rotation: (xfrm?.intAttr('rot') ?? 0) / 60000,
      flipH: xfrm?.boolAttr('flipH') ?? false,
      flipV: xfrm?.boolAttr('flipV') ?? false,
      geometry: properties?.kid('prstGeom')?.attr('prst') == 'ellipse' ? 'ellipse' : 'rect',
      picture: path,
      crop: crop,
    );
  }

  // ---- text ----

  PptxText? _textBody(XmlElement? body, _Context context, XmlElement? ph, List<_Placeholder> inherited, _Transform transform) {
    if (body == null) return null;

    // The body properties: the slide's own over the layout's and master's.
    String? anchor;
    double? left, top, right, bottom;
    bool? wrap;
    double? fontScale;
    for (final XmlElement? bodyProperties in <XmlElement?>[
      body.kid('bodyPr'),
      for (final _Placeholder source in inherited) source.element.kid('txBody')?.kid('bodyPr'),
    ]) {
      if (bodyProperties == null) continue;
      anchor ??= bodyProperties.attr('anchor');
      left ??= bodyProperties.intAttr('lIns')?.toDouble();
      top ??= bodyProperties.intAttr('tIns')?.toDouble();
      right ??= bodyProperties.intAttr('rIns')?.toDouble();
      bottom ??= bodyProperties.intAttr('bIns')?.toDouble();
      final String? wrapping = bodyProperties.attr('wrap');
      if (wrapping != null) wrap ??= wrapping != 'none';
      final XmlElement? autofit = bodyProperties.kid('normAutofit');
      if (autofit != null) fontScale ??= (autofit.intAttr('fontScale') ?? 100000) / 100000;
    }

    // Style levels, lowest priority first: the master's text styles, then the
    // master's, layout's and slide's own list styles.
    final String styleName = switch (_kind(ph?.attr('type') ?? '')) {
      'title' => 'titleStyle',
      'body' => 'bodyStyle',
      '' => 'otherStyle',
      _ => 'otherStyle',
    };
    final String effectiveStyle = ph == null ? 'otherStyle' : (_kind(ph.attr('type') ?? 'body') == 'title' ? 'titleStyle' : (_kind(ph.attr('type') ?? 'body') == 'body' ? 'bodyStyle' : styleName));
    final List<XmlElement?> levelSources = <XmlElement?>[
      context.master?.root.kid('txStyles')?.kid(effectiveStyle),
      for (final _Placeholder source in inherited.reversed) source.element.kid('txBody')?.kid('lstStyle'),
      body.kid('lstStyle'),
    ];

    final double pointScale = transform.scaleX;
    final List<PptxParagraph> paragraphs = <PptxParagraph>[];
    for (final XmlElement paragraph in body.kids('p')) {
      final XmlElement? paragraphProperties = paragraph.kid('pPr');
      final int level = paragraphProperties?.intAttr('lvl') ?? 0;
      final _Props props = _Props();
      for (final XmlElement? source in levelSources) {
        _apply(props, source?.kid('lvl${level + 1}pPr'), context);
      }
      _apply(props, paragraphProperties, context);
      final double size = (props.size ?? 18) * pointScale;
      final List<PptxRun> runs = <PptxRun>[];
      for (final XmlElement piece in paragraph.childElements) {
        switch (piece.name.local) {
          case 'r' || 'fld':
            final String value = piece.kid('t')?.innerText ?? '';
            if (value.isEmpty) continue;
            final _Props run = props.copy();
            _applyRun(run, piece.kid('rPr'), context);
            runs.add(_run(value, run, pointScale));
          case 'br':
            runs.add(_run('\n', props.copy().._applyEnd(piece.kid('rPr'), this, context), pointScale));
        }
      }
      final String? bullet = props.bullet;
      paragraphs.add(PptxParagraph(
        runs: runs,
        align: switch (props.align) {
          'ctr' => ui.TextAlign.center,
          'r' => ui.TextAlign.right,
          'just' => ui.TextAlign.justify,
          _ => ui.TextAlign.left,
        },
        marginLeft: props.marginLeft ?? 0,
        indent: props.indent ?? 0,
        bullet: (bullet == null || bullet.isEmpty) ? null : bullet,
        numbered: props.numbered ?? false,
        level: level,
        spaceBefore: props.spaceBeforePoints ?? (props.spaceBeforePercent == null ? 0 : props.spaceBeforePercent! * (props.size ?? 18)),
        spaceAfter: props.spaceAfterPoints ?? (props.spaceAfterPercent == null ? 0 : props.spaceAfterPercent! * (props.size ?? 18)),
        lineSpacing: props.lineSpacing,
        emptySize: size,
      ));
    }
    return PptxText(
      paragraphs: paragraphs,
      anchor: anchor ?? 't',
      insets: ui.Rect.fromLTRB(left ?? 91440, top ?? 45720, right ?? 91440, bottom ?? 45720),
      wrap: wrap ?? true,
      fontScale: fontScale ?? 1,
    );
  }

  PptxRun _run(String text, _Props props, double pointScale) => PptxRun(
        text: text,
        size: (props.size ?? 18) * pointScale,
        bold: props.bold ?? false,
        italic: props.italic ?? false,
        underline: props.underline ?? false,
        color: props.color ?? const ui.Color(0xFF000000),
        font: props.font,
      );

  /// A paragraph level (`lvl1pPr`, or a paragraph's own `pPr`): its alignment,
  /// margins, bullet and spacing, and its default run properties.
  void _apply(_Props props, XmlElement? level, _Context context) {
    if (level == null) return;
    props.align = level.attr('algn') ?? props.align;
    final int? marginLeft = level.intAttr('marL');
    if (marginLeft != null) props.marginLeft = marginLeft.toDouble();
    final int? indent = level.intAttr('indent');
    if (indent != null) props.indent = indent.toDouble();
    if (level.kid('buNone') != null) {
      props.bullet = '';
      props.numbered = false;
    }
    final XmlElement? character = level.kid('buChar');
    if (character != null) {
      props.bullet = character.attr('char') ?? '•';
      props.numbered = false;
    }
    if (level.kid('buAutoNum') != null) {
      props.bullet = '1';
      props.numbered = true;
    }
    final XmlElement? lineSpacing = level.kid('lnSpc');
    final int? percent = lineSpacing?.kid('spcPct')?.intAttr('val');
    if (percent != null) props.lineSpacing = percent / 100000 * 1.2;
    final int? exactPoints = lineSpacing?.kid('spcPts')?.intAttr('val');
    if (exactPoints != null && props.size != null) props.lineSpacing = (exactPoints / 100) / props.size!;
    for (final (String, bool) which in <(String, bool)>[('spcBef', true), ('spcAft', false)]) {
      final XmlElement? spacing = level.kid(which.$1);
      if (spacing == null) continue;
      final int? points = spacing.kid('spcPts')?.intAttr('val');
      final int? share = spacing.kid('spcPct')?.intAttr('val');
      if (which.$2) {
        if (points != null) props.spaceBeforePoints = points / 100;
        if (share != null) props.spaceBeforePercent = share / 100000;
      } else {
        if (points != null) props.spaceAfterPoints = points / 100;
        if (share != null) props.spaceAfterPercent = share / 100000;
      }
    }
    _applyRun(props, level.kid('defRPr'), context);
  }

  void _applyRun(_Props props, XmlElement? run, _Context context) {
    if (run == null) return;
    final int? size = run.intAttr('sz');
    if (size != null) props.size = size / 100;
    props.bold = run.boolAttr('b') ?? props.bold;
    props.italic = run.boolAttr('i') ?? props.italic;
    final String? underline = run.attr('u');
    if (underline != null) props.underline = underline != 'none';
    final ui.Color? colour = _colorIn(run.kid('solidFill'), context);
    if (colour != null) props.color = colour;
    final String? typeface = run.kid('latin')?.attr('typeface');
    if (typeface != null && typeface.isNotEmpty) {
      props.font = switch (typeface) {
        '+mj-lt' => context.fonts.major,
        '+mn-lt' => context.fonts.minor,
        _ => typeface,
      };
    }
  }
}

extension on _Props {
  void _applyEnd(XmlElement? run, PptxReader reader, _Context context) => reader._applyRun(this, run, context);
}

/// What is needed to read one slide: its theme, and the parts it inherits from.
class _Context {
  _Context({
    required this.reader,
    required this.theme,
    required this.fonts,
    required this.colorMap,
    required this.slide,
    required this.layout,
    required this.master,
  });

  final PptxReader reader;
  final Map<String, ui.Color> theme;
  final ({String major, String minor}) fonts;
  final Map<String, String> colorMap;
  final _Part slide;
  final _Part? layout;
  final _Part? master;

  ui.Color? schemeColor(String name) {
    if (name == 'phClr') return null;
    return theme[colorMap[name] ?? name];
  }
}

/// A group's mapping of its children's coordinates onto the slide.
class _Transform {
  const _Transform(this.scaleX, this.scaleY, this.dx, this.dy, this.originX, this.originY);

  static const _Transform identity = _Transform(1, 1, 0, 0, 0, 0);

  final double scaleX;
  final double scaleY;
  final double dx;
  final double dy;
  final double originX;
  final double originY;

  ui.Rect apply(ui.Rect rect) => ui.Rect.fromLTWH(
        dx + (rect.left - originX) * scaleX,
        dy + (rect.top - originY) * scaleY,
        rect.width * scaleX,
        rect.height * scaleY,
      );

  /// The transform for the children of a group whose `xfrm` is [xfrm], inside
  /// this one.
  _Transform group(XmlElement? xfrm) {
    final XmlElement? off = xfrm?.kid('off');
    final XmlElement? ext = xfrm?.kid('ext');
    final XmlElement? childOffset = xfrm?.kid('chOff');
    final XmlElement? childExtent = xfrm?.kid('chExt');
    if (off == null || ext == null || childOffset == null || childExtent == null) return this;
    final ui.Rect outer = apply(ui.Rect.fromLTWH(
      (off.intAttr('x') ?? 0).toDouble(),
      (off.intAttr('y') ?? 0).toDouble(),
      (ext.intAttr('cx') ?? 0).toDouble(),
      (ext.intAttr('cy') ?? 0).toDouble(),
    ));
    final double childWidth = (childExtent.intAttr('cx') ?? 0).toDouble();
    final double childHeight = (childExtent.intAttr('cy') ?? 0).toDouble();
    return _Transform(
      childWidth == 0 ? 1 : outer.width / childWidth,
      childHeight == 0 ? 1 : outer.height / childHeight,
      outer.left,
      outer.top,
      (childOffset.intAttr('x') ?? 0).toDouble(),
      (childOffset.intAttr('y') ?? 0).toDouble(),
    );
  }
}

/// The natural order of file names: `slide2` before `slide10`.
int dvNaturalCompare(String a, String b) {
  final RegExp chunk = RegExp(r'(\d+|\D+)');
  final List<String> left = chunk.allMatches(a.toLowerCase()).map((Match m) => m.group(0)!).toList();
  final List<String> right = chunk.allMatches(b.toLowerCase()).map((Match m) => m.group(0)!).toList();
  for (int i = 0; i < math.min(left.length, right.length); i++) {
    final int? x = int.tryParse(left[i]);
    final int? y = int.tryParse(right[i]);
    final int compared = (x != null && y != null) ? x.compareTo(y) : left[i].compareTo(right[i]);
    if (compared != 0) return compared;
  }
  return left.length.compareTo(right.length);
}
