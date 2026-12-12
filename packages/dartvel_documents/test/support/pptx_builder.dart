import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// A slide to put in a built deck: the XML inside its `<p:spTree>`, plus the
/// speaker notes, a background and files it points at.
class FakeSlide {
  const FakeSlide({
    this.shapes = '',
    this.notes,
    this.background,
    this.hidden = false,
    this.media = const <String, Uint8List>{},
    this.layout = 1,
  });

  final String shapes;
  final String? notes;

  /// The inside of `<p:bg>`, e.g. `<p:bgPr><a:solidFill>...</a:solidFill></p:bgPr>`.
  final String? background;
  final bool hidden;

  /// `rId` -> picture bytes, written as `ppt/media/<rId>.png` and related.
  final Map<String, Uint8List> media;
  final int layout;
}

const String _nsA = 'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"';
const String _nsP = 'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"';
const String _nsR = 'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"';
const String _relType = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

/// Builds a minimal but valid .pptx in memory, the way PowerPoint lays one
/// out: a master and a layout with a title and a body placeholder, a theme,
/// and slides numbered by file but ordered by `sldIdLst`.
///
/// [slideOrder] lists slide file numbers (1-based) in presentation order, so
/// a test can put slide2.xml first.
Uint8List buildPptx(
  List<FakeSlide> slides, {
  int widthEmu = 9144000,
  int heightEmu = 5143500,
  List<int>? slideOrder,
  String masterBackground = '<p:bg><p:bgPr><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill><a:effectLst/></p:bgPr></p:bg>',
  String? layoutShapes,
}) {
  final Archive zip = Archive();
  void add(String path, String text) => zip.addFile(ArchiveFile.bytes(path, utf8.encode(text)));
  final List<int> order = slideOrder ?? <int>[for (int i = 1; i <= slides.length; i++) i];

  add('[Content_Types].xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Default Extension="png" ContentType="image/png"/>'
      '<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>'
      '</Types>');
  add('_rels/.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_relType/officeDocument" Target="ppt/presentation.xml"/></Relationships>');

  final StringBuffer slideIds = StringBuffer();
  final StringBuffer presentationRels = StringBuffer()
    ..write('<Relationship Id="rIdMaster" Type="$_relType/slideMaster" Target="slideMasters/slideMaster1.xml"/>')
    ..write('<Relationship Id="rIdTheme" Type="$_relType/theme" Target="theme/theme1.xml"/>');
  for (int position = 0; position < order.length; position++) {
    slideIds.write('<p:sldId id="${256 + position}" r:id="rIdS${order[position]}"/>');
  }
  for (int number = 1; number <= slides.length; number++) {
    presentationRels.write('<Relationship Id="rIdS$number" Type="$_relType/slide" Target="slides/slide$number.xml"/>');
  }
  add('ppt/presentation.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<p:presentation $_nsA $_nsR $_nsP><p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rIdMaster"/></p:sldMasterIdLst>'
      '<p:sldIdLst>$slideIds</p:sldIdLst><p:sldSz cx="$widthEmu" cy="$heightEmu"/></p:presentation>');
  add('ppt/_rels/presentation.xml.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">$presentationRels</Relationships>');

  add('ppt/theme/theme1.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<a:theme $_nsA name="Test"><a:themeElements><a:clrScheme name="Test">'
      '<a:dk1><a:srgbClr val="000000"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>'
      '<a:dk2><a:srgbClr val="1F2A44"/></a:dk2><a:lt2><a:srgbClr val="EEECE1"/></a:lt2>'
      '<a:accent1><a:srgbClr val="2E7D32"/></a:accent1><a:accent2><a:srgbClr val="C62828"/></a:accent2>'
      '<a:accent3><a:srgbClr val="1565C0"/></a:accent3><a:accent4><a:srgbClr val="F9A825"/></a:accent4>'
      '<a:accent5><a:srgbClr val="6A1B9A"/></a:accent5><a:accent6><a:srgbClr val="00838F"/></a:accent6>'
      '<a:hlink><a:srgbClr val="0000FF"/></a:hlink><a:folHlink><a:srgbClr val="800080"/></a:folHlink></a:clrScheme>'
      '<a:fontScheme name="Test"><a:majorFont><a:latin typeface="Georgia"/></a:majorFont>'
      '<a:minorFont><a:latin typeface="Calibri"/></a:minorFont></a:fontScheme></a:themeElements></a:theme>');

  add('ppt/slideMasters/slideMaster1.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<p:sldMaster $_nsA $_nsR $_nsP><p:cSld>$masterBackground<p:spTree>'
      '<p:sp><p:nvSpPr><p:cNvPr id="2" name="Title"/><p:cNvSpPr/><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>'
      '<p:spPr><a:xfrm><a:off x="457200" y="205740"/><a:ext cx="8229600" cy="857250"/></a:xfrm></p:spPr>'
      '<p:txBody><a:bodyPr anchor="ctr"/><a:lstStyle/><a:p><a:r><a:rPr lang="en-US"/><a:t>Click to edit</a:t></a:r></a:p></p:txBody></p:sp>'
      '<p:sp><p:nvSpPr><p:cNvPr id="3" name="Body"/><p:cNvSpPr/><p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr>'
      '<p:spPr><a:xfrm><a:off x="457200" y="1200150"/><a:ext cx="8229600" cy="3394472"/></a:xfrm></p:spPr>'
      '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:rPr lang="en-US"/><a:t>Click to edit</a:t></a:r></a:p></p:txBody></p:sp>'
      '</p:spTree></p:cSld>'
      '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
      '<p:txStyles><p:titleStyle><a:lvl1pPr algn="ctr"><a:defRPr sz="4400" b="1"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill><a:latin typeface="+mj-lt"/></a:defRPr></a:lvl1pPr></p:titleStyle>'
      '<p:bodyStyle><a:lvl1pPr marL="342900" indent="-342900" algn="l"><a:buChar char="&#8226;"/><a:defRPr sz="2800"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill><a:latin typeface="+mn-lt"/></a:defRPr></a:lvl1pPr></p:bodyStyle>'
      '<p:otherStyle><a:lvl1pPr><a:defRPr sz="1800"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill></a:defRPr></a:lvl1pPr></p:otherStyle></p:txStyles>'
      '</p:sldMaster>');
  add('ppt/slideMasters/_rels/slideMaster1.xml.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_relType/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
      '<Relationship Id="rId2" Type="$_relType/theme" Target="../theme/theme1.xml"/></Relationships>');

  // Layout 1: the title sits lower than the master's, so inheritance from the
  // layout (not just the master) is what a test sees.
  add('ppt/slideLayouts/slideLayout1.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<p:sldLayout $_nsA $_nsR $_nsP type="obj"><p:cSld name="Title and body"><p:spTree>'
      '<p:sp><p:nvSpPr><p:cNvPr id="2" name="Title"/><p:cNvSpPr/><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>'
      '<p:spPr><a:xfrm><a:off x="914400" y="342900"/><a:ext cx="7315200" cy="685800"/></a:xfrm></p:spPr></p:sp>'
      '${layoutShapes ?? ''}'
      '</p:spTree></p:cSld></p:sldLayout>');
  add('ppt/slideLayouts/_rels/slideLayout1.xml.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_relType/slideMaster" Target="../slideMasters/slideMaster1.xml"/></Relationships>');

  for (int number = 1; number <= slides.length; number++) {
    final FakeSlide slide = slides[number - 1];
    final StringBuffer rels = StringBuffer()
      ..write('<Relationship Id="rIdL" Type="$_relType/slideLayout" Target="../slideLayouts/slideLayout${slide.layout}.xml"/>');
    if (slide.notes != null) {
      rels.write('<Relationship Id="rIdN" Type="$_relType/notesSlide" Target="../notesSlides/notesSlide$number.xml"/>');
      add('ppt/notesSlides/notesSlide$number.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<p:notes $_nsA $_nsR $_nsP><p:cSld><p:spTree>'
          '<p:sp><p:nvSpPr><p:cNvPr id="2" name="Slide Image"/><p:cNvSpPr/><p:nvPr><p:ph type="sldImg"/></p:nvPr></p:nvSpPr><p:spPr/></p:sp>'
          '<p:sp><p:nvSpPr><p:cNvPr id="3" name="Notes"/><p:cNvSpPr/><p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr><p:spPr/>'
          '<p:txBody><a:bodyPr/><a:lstStyle/>${slide.notes!.split('\n').map((String line) => '<a:p><a:r><a:t>${_escape(line)}</a:t></a:r></a:p>').join()}</p:txBody></p:sp>'
          '<p:sp><p:nvSpPr><p:cNvPr id="4" name="Slide Number"/><p:cNvSpPr/><p:nvPr><p:ph type="sldNum" idx="5"/></p:nvPr></p:nvSpPr><p:spPr/>'
          '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:fld id="{1}" type="slidenum"><a:t>$number</a:t></a:fld></a:p></p:txBody></p:sp>'
          '</p:spTree></p:cSld></p:notes>');
    }
    slide.media.forEach((String id, Uint8List bytes) {
      rels.write('<Relationship Id="$id" Type="$_relType/image" Target="../media/$id.png"/>');
      zip.addFile(ArchiveFile.bytes('ppt/media/$id.png', bytes));
    });
    add('ppt/slides/_rels/slide$number.xml.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">$rels</Relationships>');
    add('ppt/slides/slide$number.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<p:sld $_nsA $_nsR $_nsP${slide.hidden ? ' show="0"' : ''}><p:cSld>${slide.background == null ? '' : '<p:bg>${slide.background}</p:bg>'}'
        '<p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>${slide.shapes}</p:spTree></p:cSld></p:sld>');
  }
  return Uint8List.fromList(ZipEncoder().encode(zip));
}

String _escape(String text) => text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

/// A filled rectangle at [x],[y] with size [w] x [h], all in EMU.
String rectangle(int x, int y, int w, int h, String fill, {String? text, int id = 10, String geometry = 'rect', String extra = ''}) =>
    '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="Shape $id"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>'
    '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$w" cy="$h"/></a:xfrm><a:prstGeom prst="$geometry"><a:avLst/></a:prstGeom>'
    '<a:solidFill>$fill</a:solidFill><a:ln><a:noFill/></a:ln>$extra</p:spPr>'
    '${text == null ? '' : '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:rPr lang="en-US" sz="4000"/><a:t>${_escape(text)}</a:t></a:r></a:p></p:txBody>'}</p:sp>';

/// A title placeholder with no position of its own, so it takes the layout's.
String titlePlaceholder(String text, {int id = 2}) =>
    '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="Title $id"/><p:cNvSpPr/><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr><p:spPr/>'
    '<p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:rPr lang="en-US"/><a:t>${_escape(text)}</a:t></a:r></a:p></p:txBody></p:sp>';

/// A body placeholder with one paragraph per line, taking the master's position.
String bodyPlaceholder(List<String> lines, {int id = 3}) =>
    '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="Body $id"/><p:cNvSpPr/><p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr><p:spPr/>'
    '<p:txBody><a:bodyPr/><a:lstStyle/>${lines.map((String line) => '<a:p><a:r><a:rPr lang="en-US"/><a:t>${_escape(line)}</a:t></a:r></a:p>').join()}</p:txBody></p:sp>';

String solid(String hex) => '<a:srgbClr val="$hex"/>';
String scheme(String name, {String modifiers = ''}) => '<a:schemeClr val="$name">$modifiers</a:schemeClr>';
