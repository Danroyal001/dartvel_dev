/// The two archive formats a Linux package is made of, written without any
/// tool: a tar (what a .deb's data and an .apk's content are) and an ar (the
/// .deb container). Writing them here means `dartvel build linux --format
/// deb` works on a machine that has no dpkg, and builds the same bytes twice.
///
/// Imports only `dart:` libraries.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package_model.dart';

/// A tar archive of [entries], paths made relative (`./usr/bin/x`), owner
/// root:root, every time [epoch]. Long paths use a pax header, so any path
/// length survives. Entries are written in the order given.
List<int> dvTar(List<DVPackageEntry> entries, {required int epoch, bool dotPrefix = true}) {
  final BytesBuilder out = BytesBuilder();
  for (final DVPackageEntry entry in entries) {
    String name = entry.path.startsWith('/') ? entry.path.substring(1) : entry.path;
    if (entry.kind == DVEntryKind.directory) name = '$name/';
    if (dotPrefix) name = './$name';
    final List<int> content = entry.kind == DVEntryKind.file ? entry.read() : const <int>[];
    final String? link = entry.kind == DVEntryKind.symlink ? entry.linkTarget : null;
    final Map<String, String> pax = <String, String>{
      if (utf8.encode(name).length > 100) 'path': name,
      if (link != null && utf8.encode(link).length > 100) 'linkpath': link,
    };
    if (pax.isNotEmpty) {
      final List<int> body = _paxBody(pax);
      out.add(_header(
        name: 'PaxHeaders/${_clip(name, 80)}',
        size: body.length,
        mode: 420,
        type: 'x',
        epoch: epoch,
      ));
      out.add(body);
      out.add(_padding(body.length));
    }
    out.add(_header(
      name: _clip(name, 100),
      size: content.length,
      mode: entry.mode,
      type: switch (entry.kind) {
        DVEntryKind.file => '0',
        DVEntryKind.directory => '5',
        DVEntryKind.symlink => '2',
      },
      link: link == null ? '' : _clip(link, 100),
      epoch: epoch,
    ));
    out.add(content);
    out.add(_padding(content.length));
  }
  out.add(Uint8List(1024));
  return out.toBytes();
}

/// [dvTar] compressed with gzip, with no name or time in the gzip header.
List<int> dvTarGz(List<DVPackageEntry> entries, {required int epoch, bool dotPrefix = true}) =>
    dvGzip(dvTar(entries, epoch: epoch, dotPrefix: dotPrefix));

/// gzip at the best level, header time zero so the same input is the same bytes.
List<int> dvGzip(List<int> data) {
  final List<int> packed = GZipCodec(level: 9).encode(data);
  final Uint8List bytes = Uint8List.fromList(packed);
  // Bytes 4..7 are the modification time, byte 9 the operating system:
  // zero and "unix" always, whatever machine wrote it.
  bytes.fillRange(4, 8, 0);
  bytes[9] = 3;
  return bytes;
}

/// An ar archive (what a .deb is): the 8-byte magic, then each member with a
/// 60-byte header. Names are at most 16 bytes, which `debian-binary`,
/// `control.tar.gz` and `data.tar.gz` are.
List<int> dvAr(List<MapEntry<String, List<int>>> members, {required int epoch}) {
  final BytesBuilder out = BytesBuilder()..add(ascii.encode('!<arch>\n'));
  for (final MapEntry<String, List<int>> member in members) {
    if (member.key.length > 16) throw ArgumentError('ar member name too long: ${member.key}');
    final String header =
        '${member.key.padRight(16)}${'$epoch'.padRight(12)}${'0'.padRight(6)}${'0'.padRight(6)}'
        '${'100644'.padRight(8)}${'${member.value.length}'.padRight(10)}`\n';
    out.add(ascii.encode(header));
    out.add(member.value);
    if (member.value.length.isOdd) out.addByte(10);
  }
  return out.toBytes();
}

List<int> _paxBody(Map<String, String> fields) {
  final BytesBuilder body = BytesBuilder();
  for (final MapEntry<String, String> field in fields.entries) {
    final List<int> rest = utf8.encode(' ${field.key}=${field.value}\n');
    // The record starts with its own length in decimal, which counts itself.
    int total = rest.length + 1;
    while ('$total'.length + rest.length != total) {
      total = '$total'.length + rest.length;
    }
    body.add(utf8.encode('$total'));
    body.add(rest);
  }
  return body.toBytes();
}

String _clip(String text, int bytes) {
  if (utf8.encode(text).length <= bytes) return text;
  final List<int> encoded = utf8.encode(text);
  return utf8.decode(encoded.sublist(0, bytes), allowMalformed: true);
}

List<int> _padding(int length) => Uint8List((512 - length % 512) % 512);

List<int> _header({
  required String name,
  required int size,
  required int mode,
  required String type,
  required int epoch,
  String link = '',
}) {
  final Uint8List block = Uint8List(512);
  void put(int offset, String text) {
    final List<int> bytes = utf8.encode(text);
    block.setRange(offset, offset + bytes.length, bytes);
  }

  String octal(int value, int width) => value.toRadixString(8).padLeft(width - 1, '0');
  put(0, name);
  put(100, octal(mode & 4095, 8));
  put(108, octal(0, 8));
  put(116, octal(0, 8));
  put(124, octal(size, 12));
  put(136, octal(epoch, 12));
  put(156, type);
  put(157, link);
  put(257, 'ustar');
  put(263, '00');
  put(265, 'root');
  put(297, 'root');
  // The checksum counts itself as eight spaces.
  put(148, '        ');
  final int sum = block.fold(0, (int total, int byte) => total + byte);
  put(148, '${sum.toRadixString(8).padLeft(6, '0')}\u0000 ');
  return block;
}
