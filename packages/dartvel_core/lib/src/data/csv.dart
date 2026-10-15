/// RFC 4180 records, with quoted empty strings distinct from empty null cells.
String dvEncodeCsv(Iterable<Iterable<Object?>> rows) => rows
    .map(
      (row) => row
          .map((cell) {
            if (cell == null) return '';
            if (cell is num || cell is bool) return '$cell';
            return '"${cell.toString().replaceAll('"', '""')}"';
          })
          .join(','),
    )
    .join('\r\n');

List<List<String?>> dvDecodeCsv(String input) {
  if (input.isEmpty) return [];
  if (input.startsWith('\uFEFF')) input = input.substring(1);
  final rows = <List<String?>>[];
  var row = <String?>[];
  var cell = StringBuffer();
  var quoted = false;
  var wasQuoted = false;
  var closed = false;
  void endCell() {
    row.add(cell.isEmpty && !wasQuoted ? null : cell.toString());
    cell = StringBuffer();
    wasQuoted = false;
    closed = false;
  }

  void endRow() {
    endCell();
    if (row.length != 1 || row.first != null) rows.add(row);
    row = <String?>[];
  }

  for (var i = 0; i < input.length; i++) {
    final c = input[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < input.length && input[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
          closed = true;
        }
      } else
        cell.write(c);
      continue;
    }
    if (c == ',') {
      endCell();
      continue;
    }
    if (c == '\r' || c == '\n') {
      endRow();
      if (c == '\r' && i + 1 < input.length && input[i + 1] == '\n') i++;
      continue;
    }
    if (closed) throw const FormatException('Unexpected data after CSV quote');
    if (c == '"') {
      if (cell.isNotEmpty)
        throw const FormatException('Quote inside unquoted CSV field');
      quoted = true;
      wasQuoted = true;
    } else
      cell.write(c);
  }
  if (quoted) throw const FormatException('Unterminated CSV field');
  if (cell.isNotEmpty || wasQuoted || row.isNotEmpty) endRow();
  return rows;
}
