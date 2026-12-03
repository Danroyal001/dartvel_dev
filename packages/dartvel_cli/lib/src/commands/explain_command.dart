// Shown, not whole: the generated command table also carries dart:io,
// whose Platform dartvel_core's would shadow.
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVDiagnostic, DVDiagnostics;

import '../utils/logger.dart';

/// Renders the explanation for [arguments], as the command would print it.
///
/// Separated from the command so it can be tested without running a
/// CommandRunner or capturing stdout.
String dvExplain(List<String> arguments) {
  final String query = arguments.isEmpty ? '' : arguments.first.trim();

  if (query.isEmpty) {
    // Orient rather than dump: the full list is 23 rows and growing, and
    // someone who typed the bare command usually wants to know what exists.
    final StringBuffer out = StringBuffer()
      ..writeln('Dartvel diagnostic codes.')
      ..writeln();
    for (final String family in DVDiagnostics.families()) {
      final int count = DVDiagnostics.family(family).length;
      out.writeln('  $family  ($count codes)');
    }
    return (out
          ..writeln()
          ..writeln('Try: dartvel explain DV-WINDOW-004')
          ..write('     dartvel explain DV-WINDOW'))
        .toString();
  }

  final DVDiagnostic? found = DVDiagnostics.find(query);
  if (found != null) {
    return '${found.code}  [${found.level}]\n\n  ${found.reason}';
  }

  // A family name lists the family.
  final List<DVDiagnostic> family = DVDiagnostics.family(query);
  if (family.isNotEmpty) {
    final StringBuffer out = StringBuffer()
      ..writeln('${query.toUpperCase()} — ${family.length} codes')
      ..writeln();
    for (final DVDiagnostic entry in family) {
      out.writeln('  ${entry.code}  [${entry.level}]  ${entry.reason}');
    }
    return out.toString().trimRight();
  }

  // Printing nothing here reads like the command failed, so say what was not
  // found and show the family it looks like it belongs to.
  final StringBuffer out = StringBuffer()
    ..writeln('"$query" is not a known Dartvel diagnostic code.');
  final int dash = query.lastIndexOf('-');
  final List<DVDiagnostic> guess =
      dash > 0 ? DVDiagnostics.family(query.substring(0, dash)) : const [];
  if (guess.isNotEmpty) {
    out
      ..writeln()
      ..writeln('Codes in that family:');
    for (final DVDiagnostic entry in guess) {
      out.writeln('  ${entry.code}  [${entry.level}]  ${entry.reason}');
    }
  } else {
    out
      ..writeln()
      ..writeln('Families: ${DVDiagnostics.families().join(', ')}');
  }
  return out.toString().trimRight();
}

/// `dartvel explain`: looks up a diagnostic code the runtime emitted.
///
/// A generation input: `dartvel routes`, run over this package, lowers it into
/// lib/dartvel_client/commands.g.dart, and the CLI registers the generated
/// command.
@DVCommand(
  description: 'Explain a Dartvel diagnostic code, e.g. dartvel explain DV-WINDOW-004.',
  invocation: 'dartvel explain [DV-WINDOW-004 | DV-WINDOW]',
)
// ignore: unused_element -- read by the generator, never called here.
void _explain(List<String> code) => Logger.log(dvExplain(code));
