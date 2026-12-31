// Ours (not a ported file): carries the call-site annotator's marks made
// before the type-flow stage over to the component the Rust stage returns.
//
// gen_kernel runs the call-site annotator before the stage and again after
// it. The second run marks the calls it finds again, but a call only the
// first run marked (for example where the signature shaker then removed a
// covariant parameter) keeps its first mark in the SDK's output. The Rust
// stage hands back a new component, so those marks are found again here by
// where they were: the enclosing member, the node's kind and file offset,
// and its place among the member's nodes with that kind and offset. A mark
// whose node or receiver type cannot be found that way is left out.

import 'dart:io' show Platform, stderr;

import 'package:kernel/ast.dart';
import 'package:vm/modular/metadata/call_site_attributes.dart';

/// The marks of [component]'s call-site repository, by where they are.
class CallSiteMarks {
  CallSiteMarks._(this._byMember);

  /// Member path, then node place, then the mark.
  final Map<List<String>, Map<String, CallSiteAttributesMetadata>> _byMember;

  bool get isEmpty => _byMember.isEmpty;

  /// Reads the marks of [component] (whose names are all bound: it was just
  /// written).
  static CallSiteMarks of(Component component) {
    final MetadataRepository<Object?>? repository =
        component.metadata[CallSiteAttributesMetadataRepository.repositoryTag];
    final Map<List<String>, Map<String, CallSiteAttributesMetadata>> byMember =
        <List<String>, Map<String, CallSiteAttributesMetadata>>{};
    if (repository == null || repository.mapping.isEmpty) {
      return CallSiteMarks._(byMember);
    }
    final Map<Member, Set<TreeNode>> marked = <Member, Set<TreeNode>>{};
    repository.mapping.forEach((Node node, Object? mark) {
      if (node is! TreeNode) return;
      final Member? member = _enclosingMember(node);
      if (member != null && mark is CallSiteAttributesMetadata) {
        (marked[member] ??= <TreeNode>{}).add(node);
      }
    });
    final Map<String, List<List<String>>> paths =
        <String, List<List<String>>>{};
    marked.forEach((Member member, Set<TreeNode> nodes) {
      final List<String>? path = _path(member.reference.canonicalName);
      if (path == null) return;
      final List<String> key = (paths[path.join('::')] ??= <List<String>>[
        path,
      ]).first;
      final Map<String, CallSiteAttributesMetadata> places = byMember[key] ??=
          <String, CallSiteAttributesMetadata>{};
      _places(member).forEach((String place, TreeNode node) {
        if (nodes.contains(node)) {
          places[place] =
              repository.mapping[node]! as CallSiteAttributesMetadata;
        }
      });
    });
    return CallSiteMarks._(byMember);
  }

  /// Puts the marks on the nodes of [component] at the same places, into
  /// its (empty) call-site repository.
  void applyTo(Component component) {
    final MetadataRepository<Object?>? repository =
        component.metadata[CallSiteAttributesMetadataRepository.repositoryTag];
    if (repository == null) return;
    final _TypeMover mover = _TypeMover(component);
    final bool debug = _environment('DARTVEL_TFA_MARKS_DEBUG');
    _byMember.forEach((
      List<String> path,
      Map<String, CallSiteAttributesMetadata> marks,
    ) {
      final TreeNode? member = _find(component, path)?.referenceOrNull?.node;
      if (member is! Member) {
        if (debug) stderr.writeln('marks: no member $path (${marks.length})');
        return;
      }
      final Map<String, TreeNode> places = _places(member);
      if (debug) {
        for (final String place in marks.keys) {
          if (!places.containsKey(place))
            stderr.writeln('marks: no node $path $place');
        }
      }
      places.forEach((String place, TreeNode node) {
        final CallSiteAttributesMetadata? mark = marks[place];
        if (mark == null) return;
        final DartType? receiverType = mover.move(mark.receiverType);
        if (receiverType == null) {
          if (debug)
            stderr.writeln('marks: no type $path $place ${mark.receiverType}');
          return;
        }
        repository.mapping[node] = CallSiteAttributesMetadata(
          receiverType: receiverType,
        );
      });
    });
  }
}

Member? _enclosingMember(TreeNode node) {
  TreeNode? current = node.parent;
  while (current != null && current is! Member) {
    current = current.parent;
  }
  return current as Member?;
}

/// Every node of [member] by its place: kind, file offset and how many
/// earlier nodes of the member had the same kind and offset.
Map<String, TreeNode> _places(Member member) {
  final _Nodes nodes = _Nodes();
  member.accept(nodes);
  final Map<String, int> seen = <String, int>{};
  final Map<String, TreeNode> places = <String, TreeNode>{};
  for (final TreeNode node in nodes.found) {
    final String at = '${node.runtimeType}@${node.fileOffset}';
    final int count = seen[at] = (seen[at] ?? -1) + 1;
    places['$at#$count'] = node;
  }
  return places;
}

class _Nodes extends RecursiveVisitor {
  final List<TreeNode> found = <TreeNode>[];

  @override
  void defaultTreeNode(TreeNode node) {
    found.add(node);
    super.defaultTreeNode(node);
  }
}

List<String>? _path(CanonicalName? name) {
  if (name == null) return null;
  final List<String> path = <String>[];
  CanonicalName? current = name;
  while (current != null && current.parent != null) {
    path.add(current.name);
    current = current.parent;
  }
  return path.reversed.toList();
}

/// The name at [path] under [component]'s root, without making one.
CanonicalName? _find(Component component, List<String> path) {
  CanonicalName? current = component.root;
  for (final String part in path) {
    CanonicalName? next;
    for (final CanonicalName child
        in current!.childrenOrNull ?? const <CanonicalName>[]) {
      if (child.name == part) {
        next = child;
        break;
      }
    }
    if (next == null) return null;
    current = next;
  }
  return current;
}

/// A type of the component before the stage, rebuilt over the declarations
/// of the component after it (null when one cannot be found).
class _TypeMover {
  _TypeMover(this.component);

  final Component component;

  Reference? _reference(Reference old) {
    final List<String>? path = _path(old.canonicalName);
    if (path == null) return null;
    return _find(component, path)?.referenceOrNull;
  }

  DartType? move(DartType type) {
    switch (type) {
      case DynamicType():
      case VoidType():
      case NeverType():
      case NullType():
      case InvalidType():
        return type;
      case InterfaceType():
        final Reference? c = _reference(type.classReference);
        final List<DartType>? arguments = _all(type.typeArguments);
        if (c == null || arguments == null) return null;
        return InterfaceType.byReference(
          c,
          type.declaredNullability,
          DartTypeList.from(arguments),
        );
      case ExtensionType():
        final Reference? e = _reference(type.extensionTypeDeclarationReference);
        final List<DartType>? arguments = _all(type.typeArguments);
        if (e == null || arguments == null) return null;
        return ExtensionType.byReference(
          e,
          type.declaredNullability,
          DartTypeList.from(arguments),
        );
      case FutureOrType():
        final DartType? argument = move(type.typeArgument);
        if (argument == null) return null;
        return FutureOrType(argument, type.declaredNullability);
      case RecordType():
        final List<DartType>? positional = _all(type.positional);
        if (positional == null) return null;
        final List<NamedType> named = <NamedType>[];
        for (final NamedType n in type.named) {
          final DartType? t = move(n.type);
          if (t == null) return null;
          named.add(NamedType(n.name, t, isRequired: n.isRequired));
        }
        return RecordType(
          DartTypeList.from(positional),
          NamedDartTypeList.from(named),
          type.declaredNullability,
        );
      case TypeParameterType():
        final TypeParameter? parameter = _parameter(type.parameter);
        if (parameter == null) return null;
        return TypeParameterType(parameter, type.declaredNullability);
      default:
        // Function types, intersections and the rest: not carried.
        return null;
    }
  }

  List<DartType>? _all(List<DartType> types) {
    final List<DartType> moved = <DartType>[];
    for (final DartType t in types) {
      final DartType? m = move(t);
      if (m == null) return null;
      moved.add(m);
    }
    return moved;
  }

  TypeParameter? _parameter(TypeParameter old) {
    final GenericDeclaration? declaration = old.declaration;
    final int index = declaration == null
        ? -1
        : declaration.typeParameters.indexOf(old);
    if (index < 0) return null;
    final Reference? reference = switch (declaration) {
      Class() => _reference(declaration.reference),
      Procedure() => _reference(declaration.reference),
      Extension() => _reference(declaration.reference),
      ExtensionTypeDeclaration() => _reference(declaration.reference),
      Typedef() => _reference(declaration.reference),
      _ => null,
    };
    final TreeNode? found = reference?.node;
    if (found is! GenericDeclaration) return null;
    final List<TypeParameter> parameters = found.typeParameters;
    return index < parameters.length ? parameters[index] : null;
  }
}

bool _environment(String name) => Platform.environment[name] == '1';
