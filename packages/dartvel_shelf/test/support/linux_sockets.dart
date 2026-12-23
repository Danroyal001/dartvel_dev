// The few libc socket calls the handover tests need, to stand in for a
// supervisor: open a listening socket the way systemd does, hand its
// descriptor to a server, and receive what the server tells the supervisor.
//
// dart:io cannot do any of these: its sockets never expose a descriptor, and
// it has no Unix datagram socket to receive sd_notify messages on. Linux only,
// which is where systemd runs; the tests skip elsewhere.
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

final DynamicLibrary _libc = DynamicLibrary.open('libc.so.6');

final int Function(int, int, int) _socket = _libc
    .lookupFunction<Int32 Function(Int32, Int32, Int32), int Function(int, int, int)>('socket');
final int Function(int, Pointer<Uint8>, int) _bind = _libc.lookupFunction<
    Int32 Function(Int32, Pointer<Uint8>, Uint32), int Function(int, Pointer<Uint8>, int)>('bind');
final int Function(int, int) _listen =
    _libc.lookupFunction<Int32 Function(Int32, Int32), int Function(int, int)>('listen');
final int Function(int, Pointer<Uint8>, Pointer<Uint32>) _getsockname = _libc.lookupFunction<
    Int32 Function(Int32, Pointer<Uint8>, Pointer<Uint32>),
    int Function(int, Pointer<Uint8>, Pointer<Uint32>)>('getsockname');
final int Function(int) _close =
    _libc.lookupFunction<Int32 Function(Int32), int Function(int)>('close');
final int Function(int) _dup = _libc.lookupFunction<Int32 Function(Int32), int Function(int)>('dup');
final int Function(Pointer<Utf8>, int) _open = _libc
    .lookupFunction<Int32 Function(Pointer<Utf8>, Int32), int Function(Pointer<Utf8>, int)>('open');
final int Function(int, Pointer<Uint8>, int, int) _recv = _libc.lookupFunction<
    IntPtr Function(Int32, Pointer<Uint8>, IntPtr, Int32),
    int Function(int, Pointer<Uint8>, int, int)>('recv');

const int _afUnix = 1;
const int _afInet = 2;
const int _sockStream = 1;
const int _sockDgram = 2;
const int _msgDontWait = 0x40;

bool get linuxSocketsAvailable => Platform.isLinux;

/// A listening TCP socket on 127.0.0.1 with an OS-chosen port, opened the
/// way a supervisor opens one: `(descriptor, port)`.
({int fd, int port}) listenTcpLoopback({int backlog = 512}) {
  final int fd = _socket(_afInet, _sockStream, 0);
  if (fd < 0) throw StateError('socket() failed');
  final Pointer<Uint8> address = calloc<Uint8>(16);
  final Pointer<Uint32> length = calloc<Uint32>()..value = 16;
  try {
    // struct sockaddr_in: family (host order), port (network order, 0 = any),
    // address 127.0.0.1 (network order), eight bytes of padding.
    address[0] = _afInet & 0xff;
    address[1] = _afInet >> 8;
    address[4] = 127;
    address[7] = 1;
    if (_bind(fd, address, 16) != 0) throw StateError('bind() failed');
    if (_listen(fd, backlog) != 0) throw StateError('listen() failed');
    if (_getsockname(fd, address, length) != 0) throw StateError('getsockname() failed');
    final int port = (address[2] << 8) | address[3];
    return (fd: fd, port: port);
  } finally {
    calloc.free(address);
    calloc.free(length);
  }
}

/// A second descriptor for the same socket, as a second process inheriting
/// it from the supervisor would hold.
int duplicateDescriptor(int fd) {
  final int copy = _dup(fd);
  if (copy < 0) throw StateError('dup() failed');
  return copy;
}

void closeDescriptor(int fd) => _close(fd);

/// A descriptor that is open and is not a socket at all.
int openDevNull() {
  final Pointer<Utf8> path = '/dev/null'.toNativeUtf8();
  try {
    return _open(path, 0);
  } finally {
    calloc.free(path);
  }
}

/// A Unix datagram socket bound at [path], the shape of systemd's
/// NOTIFY_SOCKET, so a test can read what a server sends its supervisor.
class NotifySocketReceiver {
  NotifySocketReceiver._(this.path, this._fd);

  factory NotifySocketReceiver.bind(String path) {
    final int fd = _socket(_afUnix, _sockDgram, 0);
    if (fd < 0) throw StateError('socket(AF_UNIX) failed');
    // struct sockaddr_un: family, then the path, NUL-terminated.
    final List<int> bytes = path.codeUnits;
    final int size = 2 + bytes.length + 1;
    final Pointer<Uint8> address = calloc<Uint8>(110);
    try {
      address[0] = _afUnix & 0xff;
      address[1] = _afUnix >> 8;
      for (int i = 0; i < bytes.length; i++) {
        address[2 + i] = bytes[i];
      }
      if (_bind(fd, address, size) != 0) throw StateError('bind($path) failed');
    } finally {
      calloc.free(address);
    }
    return NotifySocketReceiver._(path, fd);
  }

  final String path;
  final int _fd;

  /// Every message waiting, without blocking.
  List<String> drain() {
    final List<String> messages = <String>[];
    final Pointer<Uint8> buffer = calloc<Uint8>(4096);
    try {
      while (true) {
        final int read = _recv(_fd, buffer, 4096, _msgDontWait);
        if (read <= 0) break;
        messages.add(String.fromCharCodes(buffer.asTypedList(read)));
      }
    } finally {
      calloc.free(buffer);
    }
    return messages;
  }

  void close() => _close(_fd);
}
