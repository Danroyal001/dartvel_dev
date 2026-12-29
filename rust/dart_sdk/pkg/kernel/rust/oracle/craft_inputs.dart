// Crafted damaged inputs for the damage oracle (not a mirrored file; see
// ../README.md): small components, written with this package's
// BinaryPrinter, then damaged in ways a flipped byte rarely reaches.
//
// - A declaration read twice: a second class (typedef, extension, extension
//   type declaration) whose name, and so whose canonical name, is written
//   as the first one's. Upstream's reader reads both into one node.
// - A lazy load inside a lazily read part: a member whose canonical name is
//   another class's member, so that `Reference.node` loads that class's
//   members while the first part is read, with the first part's type
//   parameters still on the stack.
//
// Usage: dart craft_inputs.dart <output directory>
import 'dart:io';
import 'dart:typed_data';

import 'package:kernel/binary/ast_to_binary.dart';
import 'package:kernel/binary/tag.dart';
import 'package:kernel/kernel.dart';

final Uri fileUri = Uri.parse('file:///crafted.dart');

/// Writes every string in [renames] as the string it maps to (in
/// declarations and in the link table alike).
class RenamingPrinter extends BinaryPrinter {
  final Map<String, String> renames;

  RenamingPrinter(Sink<List<int>> sink, this.renames) : super(sink);

  @override
  void writeStringReference(String string) {
    super.writeStringReference(renames[string] ?? string);
  }
}

/// [component] written, with [renames]; then each procedure in [redirects]
/// gets the canonical name of the member it maps to in its own header.
Uint8List write(
  Component component, {
  Map<String, String> renames = const {},
  Map<Procedure, Member> redirects = const {},
}) {
  final BytesSink sink = new BytesSink();
  new RenamingPrinter(sink, renames).writeComponentFile(component);
  final Uint8List bytes = sink.builder.takeBytes();
  redirects.forEach((Procedure procedure, Member target) {
    final int from = procedure.reference.canonicalName!.index + 1;
    final int to = target.reference.canonicalName!.index + 1;
    if (from >= 0x80 || to >= 0x80) {
      throw 'canonical name index too large to patch in place';
    }
    final List<int> hits = <int>[];
    for (int i = 0; i + 1 < bytes.length; i++) {
      // The tag, the name, the file URI, then no offsets (-1, written as 0)
      // and a plain method.
      if (bytes[i] == Tag.Procedure &&
          bytes[i + 1] == from &&
          i + 7 < bytes.length &&
          bytes.sublist(i + 3, i + 8).every((int b) => b == 0)) {
        hits.add(i);
      }
    }
    if (hits.length != 1) {
      throw 'procedure ${procedure.name.text}: ${hits.length} candidate headers';
    }
    bytes[hits.single + 1] = to;
  });
  return bytes;
}

NominalParameter parameter(String name) =>
    new NominalParameter(name, const DynamicType(), const DynamicType());

DartType typeOf(NominalParameter p) =>
    new TypeParameterType(p, Nullability.nonNullable);

Procedure method(String name, {DartType returnType = const DynamicType()}) =>
    new Procedure(
      new Name(name),
      ProcedureKind.Method,
      new FunctionNode(new ReturnStatement(new NullLiteral()),
          returnType: returnType),
      fileUri: fileUri,
    );

Field field(String name, DartType type) =>
    new Field.mutable(new Name(name), type: type, fileUri: fileUri);

Class newClass(
  String name, {
  List<NominalParameter> typeParameters = const [],
  List<Field> fields = const [],
  List<Procedure> procedures = const [],
}) {
  final Class node = new Class(
    name: name,
    fileUri: fileUri,
    typeParameters: typeParameters.isEmpty
        ? null
        : TypeParameterList.from(typeParameters),
  );
  for (final Field f in fields) {
    node.addField(f);
  }
  for (final Procedure p in procedures) {
    node.addProcedure(p);
  }
  return node;
}

Library newLibrary(String uri) =>
    new Library(Uri.parse(uri), fileUri: fileUri);

Component component(List<Library> libraries) {
  final Component node = new Component(libraries: libraries);
  for (final Library library in libraries) {
    library.parent = node;
  }
  return node;
}

Map<String, Uint8List> craft() {
  final Map<String, Uint8List> files = <String, Uint8List>{};

  // A class read twice in one library: both entries are one node, with the
  // members read last.
  {
    final Library library = newLibrary('file:///a.dart');
    library.addClass(newClass('A',
        fields: [field('a', const DynamicType())], procedures: [method('ma')]));
    library.addClass(newClass('Bee',
        fields: [field('b', const VoidType())],
        procedures: [method('mb'), method('mc')]));
    files['class-twice'] =
        write(component([library]), renames: {'Bee': 'A'});
  }

  // The same with type parameters: as many, so the second read reads into
  // the first one's.
  {
    final Library library = newLibrary('file:///a.dart');
    final NominalParameter t = parameter('T');
    final NominalParameter u = parameter('U');
    library.addClass(newClass('A',
        typeParameters: [t], fields: [field('a', typeOf(t))]));
    library.addClass(newClass('Bee',
        typeParameters: [u], procedures: [method('mb', returnType: typeOf(u))]));
    files['class-twice-generic'] =
        write(component([library]), renames: {'Bee': 'A'});
  }

  // A class read twice from two libraries.
  {
    final Library first = newLibrary('file:///a.dart');
    final Library second = newLibrary('file:///b.dart');
    first.addClass(newClass('A', procedures: [method('ma')]));
    second.addClass(newClass('Bee', procedures: [method('mb')]));
    files['class-twice-two-libraries'] = write(component([first, second]),
        renames: {'Bee': 'A', 'file:///b.dart': 'file:///a.dart'});
  }

  // A typedef read twice.
  {
    final Library library = newLibrary('file:///a.dart');
    library.addTypedef(new Typedef('F', const DynamicType(), fileUri: fileUri));
    library.addTypedef(new Typedef('Gee', const VoidType(), fileUri: fileUri));
    files['typedef-twice'] =
        write(component([library]), renames: {'Gee': 'F'});
  }

  // An extension read twice.
  {
    final Library library = newLibrary('file:///a.dart');
    library.addExtension(new Extension(
        name: 'E', onType: const DynamicType(), fileUri: fileUri));
    library.addExtension(new Extension(
        name: 'Eee', onType: const VoidType(), fileUri: fileUri));
    files['extension-twice'] =
        write(component([library]), renames: {'Eee': 'E'});
  }

  // An extension type declaration read twice.
  {
    final Library library = newLibrary('file:///a.dart');
    for (final String name in ['X', 'Xee']) {
      final ExtensionTypeDeclaration node = new ExtensionTypeDeclaration(
          name: name,
          declaredRepresentationType: const DynamicType(),
          fileUri: fileUri,
          procedures: [method('m$name')]);
      node.representationName = 'r$name';
      library.addExtensionTypeDeclaration(node);
    }
    files['extension-type-twice'] =
        write(component([library]), renames: {'Xee': 'X'});
  }

  // D's members, loaded by the writer, load C's (after D) through a
  // procedure with C's member's name: C's field is read with D's T below
  // C's U, so its type is D's T.
  {
    final Library library = newLibrary('file:///a.dart');
    final NominalParameter t = parameter('T');
    final NominalParameter u = parameter('U');
    final Procedure p = method('p');
    final Procedure m = method('m');
    library.addClass(newClass('D', typeParameters: [t], procedures: [p]));
    library.addClass(newClass('C',
        typeParameters: [u], fields: [field('f', typeOf(u))], procedures: [m]));
    files['nested-forward'] = write(component([library]), redirects: {p: m});
  }

  // The same, and D's next procedure is read with the stack the load left
  // empty.
  {
    final Library library = newLibrary('file:///a.dart');
    final NominalParameter t = parameter('T');
    final NominalParameter u = parameter('U');
    final Procedure p = method('p');
    final Procedure m = method('m');
    library.addClass(newClass('D',
        typeParameters: [t],
        procedures: [p, method('r', returnType: typeOf(t))]));
    library.addClass(newClass('C',
        typeParameters: [u], procedures: [m, method('n', returnType: typeOf(u))]));
    files['nested-stack-left-empty'] =
        write(component([library]), redirects: {p: m});
  }

  // Three deep: D's load loads C's, whose load loads E's.
  {
    final Library library = newLibrary('file:///a.dart');
    final NominalParameter t = parameter('T');
    final NominalParameter u = parameter('U');
    final NominalParameter v = parameter('V');
    final Procedure p = method('p');
    final Procedure m = method('m');
    final Procedure q = method('q');
    final Procedure n = method('n');
    library.addClass(newClass('D', typeParameters: [t], procedures: [p]));
    library.addClass(newClass('C',
        typeParameters: [u],
        fields: [field('f', typeOf(u))],
        procedures: [m, q]));
    library.addClass(newClass('E',
        typeParameters: [v], fields: [field('g', typeOf(v))], procedures: [n]));
    files['nested-chain'] =
        write(component([library]), redirects: {p: m, q: n});
  }

  // An extension type declaration's procedure (read with the declaration)
  // loads C's members while its type parameter is on the stack.
  {
    final Library library = newLibrary('file:///a.dart');
    final NominalParameter t = parameter('T');
    final NominalParameter u = parameter('U');
    final Procedure p = method('p');
    final Procedure m = method('m');
    library.addClass(newClass('C',
        typeParameters: [u], fields: [field('f', typeOf(u))], procedures: [m]));
    final ExtensionTypeDeclaration x = new ExtensionTypeDeclaration(
        name: 'X',
        typeParameters: TypeParameterList.from([t]),
        declaredRepresentationType: const DynamicType(),
        fileUri: fileUri,
        procedures: [p]);
    x.representationName = 'r';
    library.addExtensionTypeDeclaration(x);
    files['nested-extension-type'] =
        write(component([library]), redirects: {p: m});
  }

  // The writer loads C early (A's body reads C's field), before it reaches
  // D, whose member would otherwise load C with D's T on the stack.
  {
    final Library library = newLibrary('file:///a.dart');
    final NominalParameter t = parameter('T');
    final NominalParameter u = parameter('U');
    final Procedure p = method('p');
    final Procedure m = method('m');
    final Field f = field('f', typeOf(u));
    library.addClass(newClass('A', procedures: [
      new Procedure(
        new Name('a'),
        ProcedureKind.Method,
        new FunctionNode(new ReturnStatement(new InstanceGet(
            InstanceAccessKind.Instance, new NullLiteral(), new Name('f'),
            interfaceTarget: f, resultType: const DynamicType()))),
        fileUri: fileUri,
      )
    ]));
    library.addClass(newClass('D', typeParameters: [t], procedures: [p]));
    library.addClass(newClass('C',
        typeParameters: [u], fields: [f], procedures: [m]));
    files['nested-after-early-load'] =
        write(component([library]), redirects: {p: m});
  }

  // A big integer literal's text (`int.parse` of it, which the reader
  // calls when the writer reaches the body).
  const List<String> texts = [
    ' 1099511627776 ', '+12', '-0x10', '0x', '12a', '', ' 12 ',
    '9223372036854775807', '9223372036854775808', '-9223372036854775808',
    '-9223372036854775809', '0xFFFFFFFFFFFFFFFF', '0x10000000000000000',
    '-0xFFFFFFFFFFFFFFFF', '٣', '00000000000000000000000012',
  ];
  for (int i = 0; i < texts.length; i++) {
    final Library library = newLibrary('file:///a.dart');
    final int value = (1 << 40) + i;
    library.addProcedure(new Procedure(
      new Name('big'),
      ProcedureKind.Method,
      new FunctionNode(new ReturnStatement(new IntLiteral(value))),
      isStatic: true,
      fileUri: fileUri,
    ));
    files['bigint-$i'] =
        write(component([library]), renames: {'$value': texts[i]});
  }

  return files;
}

void main(List<String> arguments) {
  if (arguments.length != 1) {
    stderr.writeln('usage: craft_inputs.dart <output directory>');
    exit(64);
  }
  final Directory out = new Directory(arguments[0])..createSync(recursive: true);
  craft().forEach((String name, Uint8List bytes) {
    new File('${out.path}/$name.dill').writeAsBytesSync(bytes);
    print('$name.dill ${bytes.length} bytes');
  });
}
