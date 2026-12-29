/// Studio's Media library: the files an application keeps in
/// `DV.FileStorage`, catalogued beside the bytes.
///
/// The bytes stay where `DV.FileStorage` keeps them -- the server's disk, a
/// bucket on S3, Google Cloud Storage or Azure -- and the catalogue is a
/// collection in the application's own database, written through the
/// storage-neutral record operations: the name a person gave the file, its
/// type and size, the picture's width and height where the header says them
/// cheaply, its alt text, and who uploaded it when. A file put in storage by
/// code and never catalogued is still listed, from storage itself, so the
/// library shows everything there is rather than everything Studio made.
///
/// Files uploaded here are kept under [DVStudioMediaLibrary.uploadPrefix] and
/// served to anybody at [dvStudioMediaPublicPath], because a picture on a page
/// is read by every visitor. A file code put anywhere else is listed in
/// Studio but never served publicly: cataloguing it (giving it alt text) does
/// not publish it.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../database/records.dart';
import '../storage/adapters.dart';
import 'studio_backups.dart' show dvBackupSize;

/// Where a file uploaded through the Media library is served to everybody:
/// `/_dartvel/media/<key>`.
const String dvStudioMediaPublicPath = '/_dartvel/media';

/// The collection the catalogue is kept in.
const String dvStudioMediaTable = 'dartvel_media';

/// One catalogued file as a record, keyed by its storage key.
const DVRecordShape dvStudioMediaShape = DVRecordShape(
  collection: dvStudioMediaTable,
  key: 'key',
  fields: <String, DVFieldType>{
    'key': DVFieldType.text,
    'name': DVFieldType.text,
    'contentType': DVFieldType.text,
    'size': DVFieldType.integer,
    'width': DVFieldType.integer,
    'height': DVFieldType.integer,
    'alt': DVFieldType.text,
    'uploadedBy': DVFieldType.text,
    'uploadedAt': DVFieldType.text,
  },
);

/// What an upload may be: how large, and which types.
class DVStudioMediaLimits {
  const DVStudioMediaLimits({
    this.maxBytes = 10 * 1024 * 1024,
    this.types = dvStudioMediaTypes,
  });

  /// The largest file taken, in bytes. Ten megabytes by default.
  final int maxBytes;

  /// The types taken, by extension. SVG is not among the defaults: it can
  /// carry script, and these files are served from the application's own
  /// origin.
  final Map<String, String> types;
}

/// The types the Media library takes by default, by file extension.
const Map<String, String> dvStudioMediaTypes = <String, String>{
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'gif': 'image/gif',
  'webp': 'image/webp',
  'avif': 'image/avif',
  'ico': 'image/x-icon',
  'pdf': 'application/pdf',
  'mp4': 'video/mp4',
  'webm': 'video/webm',
  'mp3': 'audio/mpeg',
  'ogg': 'audio/ogg',
  'wav': 'audio/wav',
  'txt': 'text/plain',
  'csv': 'text/csv',
};

/// Why the library refused: a status and a code Studio shows.
class DVStudioMediaRefusal implements Exception {
  const DVStudioMediaRefusal(this.status, this.code, this.message);

  final int status;
  final String code;
  final String message;

  @override
  String toString() => 'DVStudioMediaRefusal($status $code): $message';
}

/// One file in the library.
class DVStudioMediaFile {
  const DVStudioMediaFile({
    required this.key,
    required this.name,
    this.contentType,
    this.size,
    this.width,
    this.height,
    this.alt,
    this.uploadedBy,
    this.uploadedAt,
    this.catalogued = true,
  });

  final String key;
  final String name;
  final String? contentType;
  final int? size;
  final int? width;
  final int? height;
  final String? alt;
  final String? uploadedBy;
  final String? uploadedAt;

  /// False for a file found in storage that the catalogue has no record of.
  final bool catalogued;

  bool get isImage => contentType?.startsWith('image/') ?? false;

  /// The address everybody may read it at, or null for a file that was not
  /// uploaded through the library and so is not served publicly.
  String? get link => catalogued &&
          key.startsWith(DVStudioMediaLibrary.uploadPrefix)
      ? '$dvStudioMediaPublicPath/$key'
      : null;

  static DVStudioMediaFile _fromRecord(Map<String, Object?> row) =>
      DVStudioMediaFile(
        key: '${row['key']}',
        name: '${row['name'] ?? _lastSegment('${row['key']}')}',
        contentType: row['contentType'] as String?,
        size: (row['size'] as num?)?.toInt(),
        width: (row['width'] as num?)?.toInt(),
        height: (row['height'] as num?)?.toInt(),
        alt: row['alt'] as String?,
        uploadedBy: row['uploadedBy'] as String?,
        uploadedAt: row['uploadedAt'] as String?,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'key': key,
        'name': name,
        'contentType': contentType,
        'size': size,
        'width': width,
        'height': height,
        'alt': alt,
        'uploadedBy': uploadedBy,
        'uploadedAt': uploadedAt,
        'catalogued': catalogued,
        'image': isImage,
        'link': link,
      };
}

String _lastSegment(String key) => key.split('/').last;

/// The catalogue and the store, as one library.
class DVStudioMediaLibrary {
  DVStudioMediaLibrary({
    required DVRecordAdapter records,
    required DVFileStorageAdapter files,
    this.limits = const DVStudioMediaLimits(),
    DateTime Function()? clock,
  })  : _records = records,
        _files = files,
        _clock = clock ?? DateTime.now;

  /// Where uploads are kept in storage.
  static const String uploadPrefix = 'uploads/';

  /// Reads the bytes of a file uploaded here by its key, or null for a key
  /// that is not a public upload: what the server's image endpoint resizes
  /// a `/_dartvel/media/<key>` picture from. Set by the Studio server of
  /// this process when it starts; null where there is none.
  static Future<List<int>?> Function(String key)? publicReader;

  /// Storage keys looked at for files nobody catalogued, at most.
  static const int maxListedFromStorage = 5000;

  final DVRecordAdapter _records;
  final DVFileStorageAdapter _files;
  final DVStudioMediaLimits limits;
  final DateTime Function() _clock;

  Future<void> _ensure() => _records.ensure(dvStudioMediaShape);

  Future<List<DVStudioMediaFile>> _catalogue() async => <DVStudioMediaFile>[
        for (final Map<String, Object?> row
            in await _records.find(dvStudioMediaTable))
          DVStudioMediaFile._fromRecord(row),
      ];

  /// Every file whose name, key or alt text contains [search], newest
  /// first and then the files nobody catalogued by key, [limit] of them
  /// after [offset], with how many there are in all.
  Future<({List<DVStudioMediaFile> files, int total})> list({
    String search = '',
    int offset = 0,
    int limit = 60,
  }) async {
    await _ensure();
    final List<DVStudioMediaFile> catalogued = await _catalogue()
      ..sort((DVStudioMediaFile a, DVStudioMediaFile b) =>
          (b.uploadedAt ?? '').compareTo(a.uploadedAt ?? ''));
    final Set<String> known = <String>{
      for (final DVStudioMediaFile file in catalogued) file.key,
    };
    List<String> stored;
    try {
      stored = await _files.list();
    } on Object {
      // A store that cannot list (a bucket without the permission) still
      // shows what the catalogue knows.
      stored = const <String>[];
    }
    final List<DVStudioMediaFile> strays = <DVStudioMediaFile>[
      for (final String key in (stored.toList()..sort()).take(maxListedFromStorage))
        if (!known.contains(key))
          DVStudioMediaFile(
            key: key,
            name: _lastSegment(key),
            contentType: _typeOfName(key),
            catalogued: false,
          ),
    ];
    final String wanted = search.trim().toLowerCase();
    final List<DVStudioMediaFile> all = <DVStudioMediaFile>[
      ...catalogued,
      ...strays,
    ].where((DVStudioMediaFile file) =>
        wanted.isEmpty ||
        file.name.toLowerCase().contains(wanted) ||
        file.key.toLowerCase().contains(wanted) ||
        (file.alt?.toLowerCase().contains(wanted) ?? false)).toList();
    final int start = offset.clamp(0, all.length);
    return (
      files: all.sublist(start, math.min(all.length, start + limit.clamp(1, 500))),
      total: all.length,
    );
  }

  /// The file under [key], catalogued or only in storage, or null.
  Future<DVStudioMediaFile?> file(String key) async {
    await _ensure();
    final List<Map<String, Object?>> rows = await _records.find(
        dvStudioMediaTable,
        where: DVFilter.equals('key', key),
        limit: 1);
    if (rows.isNotEmpty) return DVStudioMediaFile._fromRecord(rows.first);
    if (!await _exists(key)) return null;
    return DVStudioMediaFile(
      key: key,
      name: _lastSegment(key),
      contentType: _typeOfName(key),
      catalogued: false,
    );
  }

  Future<bool> _exists(String key) async {
    try {
      return await _files.exists(key);
    } on DVFileStorageException {
      return false;
    }
  }

  /// The bytes under [key].
  Future<List<int>> bytes(String key) async {
    try {
      return await _files.get(key);
    } on DVFileStorageException catch (error) {
      if (error.isNotFound || error.statusCode == 403) {
        throw DVStudioMediaRefusal(404, 'not_found', 'There is no file $key.');
      }
      rethrow;
    } on StateError {
      throw DVStudioMediaRefusal(404, 'not_found', 'There is no file $key.');
    }
  }

  /// Stores [bytes] as [name] and catalogues it. The key is made here from
  /// the name -- lower case, letters, digits and dashes, and a random tail --
  /// so nothing a person names a file can climb out of the uploads folder
  /// or replace a file already there.
  Future<DVStudioMediaFile> upload({
    required String name,
    required List<int> bytes,
    String? contentType,
    String? uploadedBy,
  }) async {
    if (bytes.isEmpty) {
      throw const DVStudioMediaRefusal(400, 'empty', 'The file is empty.');
    }
    if (bytes.length > limits.maxBytes) {
      throw DVStudioMediaRefusal(
        413,
        'too_large',
        'The file is ${dvBackupSize(bytes.length)}; the largest taken '
            'is ${dvBackupSize(limits.maxBytes)}.',
      );
    }
    final String cleanName = _lastSegment(name.replaceAll('\\', '/')).trim();
    final String extension = cleanName.contains('.')
        ? cleanName.split('.').last.toLowerCase()
        : '';
    final String? type = limits.types[extension];
    if (type == null) {
      throw DVStudioMediaRefusal(
        415,
        'refused_type',
        '${extension.isEmpty ? 'A file with no extension' : '.$extension files'} '
            'cannot be uploaded. Allowed: '
            '${(limits.types.keys.toList()..sort()).join(', ')}.',
      );
    }
    final String? sniffed = _sniff(bytes);
    if (sniffed != null && sniffed != type) {
      throw DVStudioMediaRefusal(
        415,
        'refused_type',
        '$cleanName is named as $type but its contents are $sniffed.',
      );
    }
    if (sniffed == null && _sniffable.contains(type)) {
      throw DVStudioMediaRefusal(
        415,
        'refused_type',
        '$cleanName is not a $type file.',
      );
    }
    final String stem = cleanName.contains('.')
        ? cleanName.substring(0, cleanName.lastIndexOf('.'))
        : cleanName;
    String slug = stem
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), '-')
        .replaceAll(RegExp('^-+|-+\$'), '');
    if (slug.length > 60) slug = slug.substring(0, 60);
    if (slug.isEmpty) slug = 'file';
    String key;
    do {
      key = '$uploadPrefix$slug-${_tail()}.$extension';
    } while (await _exists(key));
    final (int?, int?) size = dvStudioMediaPictureSize(bytes);
    await _files.put(key, bytes, contentType: type);
    final DVStudioMediaFile file = DVStudioMediaFile(
      key: key,
      name: cleanName.isEmpty ? key : cleanName,
      contentType: type,
      size: bytes.length,
      width: size.$1,
      height: size.$2,
      uploadedBy: uploadedBy,
      uploadedAt: _clock().toUtc().toIso8601String(),
    );
    await _ensure();
    await _records.insert(dvStudioMediaTable, _record(file));
    return file;
  }

  /// Sets [key]'s alt text, cataloguing a file only storage knew.
  Future<DVStudioMediaFile> describe(String key, String? alt) async {
    final DVStudioMediaFile? found = await file(key);
    if (found == null) {
      throw DVStudioMediaRefusal(404, 'not_found', 'There is no file $key.');
    }
    final String? text = alt == null || alt.trim().isEmpty ? null : alt.trim();
    if (found.catalogued) {
      await _records.update(dvStudioMediaTable, <String, Object?>{'alt': text},
          where: DVFilter.equals('key', key));
      return (await file(key))!;
    }
    final List<int> stored = await bytes(key);
    final (int?, int?) size = dvStudioMediaPictureSize(stored);
    final DVStudioMediaFile adopted = DVStudioMediaFile(
      key: key,
      name: found.name,
      contentType: _sniff(stored) ?? found.contentType,
      size: stored.length,
      width: size.$1,
      height: size.$2,
      alt: text,
    );
    await _records.insert(dvStudioMediaTable, _record(adopted));
    return adopted;
  }

  /// Deletes [key] from storage and from the catalogue.
  Future<void> delete(String key) async {
    final DVStudioMediaFile? found = await file(key);
    if (found == null) {
      throw DVStudioMediaRefusal(404, 'not_found', 'There is no file $key.');
    }
    await _files.delete(key);
    await _records.delete(dvStudioMediaTable, where: DVFilter.equals('key', key));
  }

  static Map<String, Object?> _record(DVStudioMediaFile file) =>
      <String, Object?>{
        'key': file.key,
        'name': file.name,
        'contentType': file.contentType,
        'size': file.size,
        'width': file.width,
        'height': file.height,
        'alt': file.alt,
        'uploadedBy': file.uploadedBy,
        'uploadedAt': file.uploadedAt,
      };

  static String _tail() {
    final math.Random random = math.Random.secure();
    const String alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return String.fromCharCodes(<int>[
      for (int i = 0; i < 6; i++) alphabet.codeUnitAt(random.nextInt(36)),
    ]);
  }
}

/// Types whose first bytes always say what they are: a file named as one of
/// these whose bytes do not match is refused.
const Set<String> _sniffable = <String>{
  'image/png',
  'image/jpeg',
  'image/gif',
  'image/webp',
  'application/pdf',
};

String? _typeOfName(String key) {
  final String name = _lastSegment(key);
  if (!name.contains('.')) return null;
  return dvStudioMediaTypes[name.split('.').last.toLowerCase()];
}

bool _startsWith(List<int> bytes, List<int> prefix, [int at = 0]) {
  if (bytes.length < at + prefix.length) return false;
  for (int i = 0; i < prefix.length; i++) {
    if (bytes[at + i] != prefix[i]) return false;
  }
  return true;
}

/// What [bytes] say they are, for the types with a signature, or null.
String? _sniff(List<int> bytes) {
  if (_startsWith(bytes, const <int>[0x89, 0x50, 0x4E, 0x47])) return 'image/png';
  if (_startsWith(bytes, const <int>[0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (_startsWith(bytes, ascii.encode('GIF8'))) return 'image/gif';
  if (_startsWith(bytes, ascii.encode('RIFF')) &&
      _startsWith(bytes, ascii.encode('WEBP'), 8)) {
    return 'image/webp';
  }
  if (_startsWith(bytes, ascii.encode('%PDF'))) return 'application/pdf';
  return null;
}

/// The width and height a PNG, GIF, JPEG or WebP header says, or nulls.
(int?, int?) dvStudioMediaPictureSize(List<int> bytes) {
  final Uint8List data =
      bytes is Uint8List ? bytes : Uint8List.fromList(bytes.take(1 << 20).toList());
  int be16(int at) => (data[at] << 8) | data[at + 1];
  int le16(int at) => data[at] | (data[at + 1] << 8);
  int be32(int at) =>
      (data[at] << 24) | (data[at + 1] << 16) | (data[at + 2] << 8) | data[at + 3];
  try {
    switch (_sniff(data)) {
      case 'image/png':
        if (data.length >= 24) return (be32(16), be32(20));
      case 'image/gif':
        if (data.length >= 10) return (le16(6), le16(8));
      case 'image/webp':
        if (data.length < 30) break;
        final String chunk = ascii.decode(data.sublist(12, 16), allowInvalid: true);
        if (chunk == 'VP8X') {
          return (
            1 + (data[24] | (data[25] << 8) | (data[26] << 16)),
            1 + (data[27] | (data[28] << 8) | (data[29] << 16)),
          );
        }
        if (chunk == 'VP8 ') return (le16(26) & 0x3fff, le16(28) & 0x3fff);
        if (chunk == 'VP8L') {
          final int bits = data[21] | (data[22] << 8) | (data[23] << 16) | (data[24] << 24);
          return (1 + (bits & 0x3fff), 1 + ((bits >> 14) & 0x3fff));
        }
      case 'image/jpeg':
        int at = 2;
        while (at + 9 < data.length) {
          if (data[at] != 0xFF) {
            at++;
            continue;
          }
          final int marker = data[at + 1];
          if (marker >= 0xC0 && marker <= 0xCF &&
              marker != 0xC4 && marker != 0xC8 && marker != 0xCC) {
            return (be16(at + 7), be16(at + 5));
          }
          at += 2 + be16(at + 2);
        }
    }
  } on RangeError {
    return (null, null);
  }
  return (null, null);
}

/// The headers a file is answered with: its type, never sniffed as another,
/// and -- for anything but a picture, a sound or a video -- as a download in
/// a sandbox, so a file nobody vetted cannot run as a page of the
/// application. [private] for Studio's own copy, which no cache keeps.
Map<String, String> dvStudioMediaHeaders(String type, {required bool private}) =>
    <String, String>{
      'content-type': type,
      'x-content-type-options': 'nosniff',
      'content-security-policy': "default-src 'none'; sandbox",
      'cache-control': private ? 'private, no-store' : 'public, max-age=3600',
      if (!(type.startsWith('image/') ||
          type.startsWith('video/') ||
          type.startsWith('audio/') ||
          type == 'application/pdf'))
        'content-disposition': 'attachment',
    };
