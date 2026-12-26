/// A file sent with a mail message.
library dartvel_core.mail.mail_attachment;

import 'dart:typed_data';

/// A file sent with a mail message: its name as the recipient sees it, its
/// bytes, and its media type.
///
/// The name is refused when it could do more than name a file. A carriage
/// return or line feed would end the header it is written into and start a
/// new one (an attacker-chosen `Bcc:` in an SMTP message), a double quote
/// would close the quoted name early, and a path separator is somewhere a
/// careless mail client saves the file. Refused here, at construction, so it
/// is refused on every provider rather than escaped differently by each.
class DVMailAttachment {
  DVMailAttachment(this.filename, List<int> bytes, {String? contentType})
      : bytes = Uint8List.fromList(bytes),
        contentType = contentType ?? contentTypeFor(filename) {
    if (filename.trim().isEmpty) {
      throw ArgumentError.value(filename, 'filename', 'An attachment needs a file name.');
    }
    if (_unsafe.hasMatch(filename) || filename == '.' || filename == '..') {
      throw ArgumentError.value(filename, 'filename',
          'must be a plain file name: no control characters, quotes, / or \\');
    }
    if (this.contentType.contains(RegExp(r'[\x00-\x1f\x7f";]'))) {
      throw ArgumentError.value(contentType, 'contentType', 'is not a media type');
    }
  }

  static final RegExp _unsafe = RegExp(r'[\x00-\x1f\x7f"/\\]');

  /// The name the recipient sees, e.g. `invoice-42.pdf`.
  final String filename;

  /// The file, exactly as it is sent.
  final Uint8List bytes;

  /// The media type, e.g. `application/pdf`. Taken from the file name's
  /// extension unless given.
  final String contentType;

  static const Map<String, String> _byExtension = <String, String>{
    'pdf': 'application/pdf',
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'svg': 'image/svg+xml',
    'txt': 'text/plain',
    'csv': 'text/csv',
    'html': 'text/html',
    'ics': 'text/calendar',
    'json': 'application/json',
    'xml': 'application/xml',
    'zip': 'application/zip',
    'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'mp3': 'audio/mpeg',
    'mp4': 'video/mp4',
  };

  /// The media type a file name's extension implies, or
  /// `application/octet-stream` when it implies none.
  static String contentTypeFor(String filename) {
    final int dot = filename.lastIndexOf('.');
    if (dot < 0 || dot == filename.length - 1) return 'application/octet-stream';
    return _byExtension[filename.substring(dot + 1).toLowerCase()] ?? 'application/octet-stream';
  }

  @override
  String toString() => 'DVMailAttachment($filename, $contentType, ${bytes.length} bytes)';
}
