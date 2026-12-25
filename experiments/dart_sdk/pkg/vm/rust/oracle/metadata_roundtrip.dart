// The upstream side of the metadata round-trip oracle (not a mirrored
// file): reads each kernel component with BinaryBuilderWithMetadata into a
// component that has every repository gen_kernel --aot can leave in one,
// and writes it with BinaryPrinter, as src/bin/metadata_roundtrip.rs does
// in Rust. With --stats it also prints, per repository, how many nodes of
// each kind carry its metadata.
//
// Usage: dart metadata_roundtrip.dart [--stats] <input.dill> <output.dill>...
import 'dart:io';

import 'package:kernel/binary/ast_from_binary.dart';
import 'package:kernel/binary/ast_to_binary.dart';
import 'package:kernel/kernel.dart';
import 'package:vm/metadata/closure_id.dart';
import 'package:vm/metadata/direct_call.dart';
import 'package:vm/metadata/inferred_type.dart';
import 'package:vm/metadata/loading_units.dart';
import 'package:vm/metadata/obfuscation_prohibitions.dart';
import 'package:vm/metadata/procedure_attributes.dart';
import 'package:vm/metadata/table_selector.dart';
import 'package:vm/metadata/unboxing_info.dart';
import 'package:vm/metadata/unreachable.dart';
import 'package:vm/modular/metadata/call_site_attributes.dart';

// The order of src/metadata/mod.rs's `vmRepositories`.
List<MetadataRepository> vmRepositories() => <MetadataRepository>[
  CallSiteAttributesMetadataRepository(),
  DirectCallMetadataRepository(),
  InferredTypeMetadataRepository(),
  InferredArgTypeMetadataRepository(),
  InferredReturnTypeMetadataRepository(),
  UnreachableNodeMetadataRepository(),
  ProcedureAttributesMetadataRepository(),
  TableSelectorMetadataRepository(),
  ClosureIdMetadataRepository(),
  UnboxingInfoMetadataRepository(),
  ObfuscationProhibitionsMetadataRepository(),
  LoadingUnitsMetadataRepository(),
];

void main(List<String> arguments) {
  final bool stats = arguments.isNotEmpty && arguments.first == '--stats';
  final List<String> files = stats ? arguments.sublist(1) : arguments;
  if (files.isEmpty || files.length.isOdd) {
    stderr.writeln(
      'usage: metadata_roundtrip.dart [--stats] <input.dill> <output.dill>...',
    );
    exit(64);
  }
  for (int i = 0; i < files.length; i += 2) {
    final Component component = new Component();
    for (final MetadataRepository repository in vmRepositories()) {
      component.addMetadataRepository(repository);
    }
    new BinaryBuilderWithMetadata(
      new File(files[i]).readAsBytesSync(),
    ).readComponent(component);
    final BytesSink sink = new BytesSink();
    new BinaryPrinter(sink).writeComponentFile(component);
    new File(files[i + 1]).writeAsBytesSync(sink.builder.takeBytes());
    if (stats) {
      print(files[i]);
      for (final MetadataRepository repository in component.metadata.values) {
        if (repository.mapping.isEmpty) continue;
        final Map<String, int> kinds = <String, int>{};
        for (final Node node in repository.mapping.keys) {
          final String kind = '${node.runtimeType}';
          kinds[kind] = (kinds[kind] ?? 0) + 1;
        }
        print('  ${repository.tag}: $kinds');
      }
    }
  }
}
