/// Text as the inside of a single-quoted Dart string literal, for code that
/// writes Dart source: the CLI's generators and Studio's page documents.
library;

/// [text] escaped for the inside of a single-quoted Dart string literal.
///
/// Backslashes are doubled first, or the backslash added when escaping a
/// quote or a dollar sign would be doubled again on a later pass. A line
/// feed or a carriage return inside the literal is a syntax error, and a
/// dollar sign starts an interpolation, so both are escaped; a tab is too,
/// so the generated line reads as what it holds.
String dvEscapeDartString(String text) => text
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t')
    .replaceAll(r'$', r'\$')
    .replaceAll("'", r"\'");
