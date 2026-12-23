/// `printing.print` on iOS and iPadOS: AirPrint, through
/// `UIPrintInteractionController`, over the Objective-C runtime with
/// dart:ffi. The pages become `UIImage`s and the controller's printing items,
/// and the system sheet that opens has the preview, the printer list
/// (AirPrint printers, and any printer an installed app provides through a
/// print service), copies and ranges.
///
/// UIKit wants the main thread, and on iOS Flutter's root isolate runs on
/// it, so these messages are sent from the isolate directly. The completion
/// block is built by hand over a NativeCallable, as the tracking prompt's is.
///
/// Unit-tested off the device for its shape only; see docs/build-targets.md
/// for what has not been run on an iPhone or iPad.
library;

import 'dart:async';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

typedef _Send0Native = Pointer<Void> Function(Pointer<Void>, Pointer<Void>);
typedef _Send0Dart = Pointer<Void> Function(Pointer<Void>, Pointer<Void>);
typedef _Send1Native = Pointer<Void> Function(Pointer<Void>, Pointer<Void>, Pointer<Void>);
typedef _Send1Dart = Pointer<Void> Function(Pointer<Void>, Pointer<Void>, Pointer<Void>);
typedef _SendStrNative = Pointer<Void> Function(Pointer<Void>, Pointer<Void>, Pointer<Utf8>);
typedef _SendStrDart = Pointer<Void> Function(Pointer<Void>, Pointer<Void>, Pointer<Utf8>);
typedef _SendBytesNative = Pointer<Void> Function(Pointer<Void>, Pointer<Void>, Pointer<Uint8>, UnsignedLong);
typedef _SendBytesDart = Pointer<Void> Function(Pointer<Void>, Pointer<Void>, Pointer<Uint8>, int);
typedef _SendLongNative = Void Function(Pointer<Void>, Pointer<Void>, Long);
typedef _SendLongDart = void Function(Pointer<Void>, Pointer<Void>, int);
typedef _SendPresentNative = Bool Function(Pointer<Void>, Pointer<Void>, Bool, Pointer<Void>);
typedef _SendPresentDart = bool Function(Pointer<Void>, Pointer<Void>, bool, Pointer<Void>);
typedef _SendBoolNative = Bool Function(Pointer<Void>, Pointer<Void>);
typedef _SendBoolDart = bool Function(Pointer<Void>, Pointer<Void>);
typedef _GetClassNative = Pointer<Void> Function(Pointer<Utf8>);
typedef _GetClassDart = Pointer<Void> Function(Pointer<Utf8>);

/// `void (^)(UIPrintInteractionController *, BOOL completed, NSError *)`;
/// a block's invoke function takes the block itself first.
typedef _PrintCompletionNative = Void Function(Pointer<Void> block, Pointer<Void> controller, Bool completed, Pointer<Void> error);

final class _BlockDescriptor extends Struct {
  @UnsignedLong()
  external int reserved;

  @UnsignedLong()
  external int size;
}

/// The Blocks ABI literal: isa, flags, reserved, invoke, descriptor.
final class _BlockLiteral extends Struct {
  external Pointer<Void> isa;

  @Int32()
  external int flags;

  @Int32()
  external int reserved;

  external Pointer<NativeFunction<_PrintCompletionNative>> invoke;

  external Pointer<_BlockDescriptor> descriptor;
}

/// `UIPrintInfoOutputGeneral`: text and graphics, the general case.
const int dvIosPrintOutputGeneral = 0;

/// `BLOCK_IS_GLOBAL`.
const int _blockIsGlobal = 1 << 28;

/// AirPrint for pictures, one per page.
class DVIosPrinting {
  DVIosPrinting(this._objc);

  final DynamicLibrary _objc;

  Pointer<Void> _class(String name) {
    final Pointer<Utf8> text = name.toNativeUtf8();
    try {
      return _objc.lookupFunction<_GetClassNative, _GetClassDart>('objc_getClass')(text);
    } finally {
      calloc.free(text);
    }
  }

  Pointer<Void> _selector(String name) {
    final Pointer<Utf8> text = name.toNativeUtf8();
    try {
      return _objc.lookupFunction<_GetClassNative, _GetClassDart>('sel_registerName')(text);
    } finally {
      calloc.free(text);
    }
  }

  Pointer<Void> _string(String value) {
    final Pointer<Utf8> text = value.toNativeUtf8();
    try {
      return _objc.lookupFunction<_SendStrNative, _SendStrDart>('objc_msgSend')(
          _class('NSString'), _selector('stringWithUTF8String:'), text);
    } finally {
      calloc.free(text);
    }
  }

  /// Whether this device can print at all: `+[UIPrintInteractionController
  /// isPrintingAvailable]`, false on a device with no AirPrint support.
  bool get available {
    final Pointer<Void> controller = _class('UIPrintInteractionController');
    if (controller == nullptr) return false;
    return _objc.lookupFunction<_SendBoolNative, _SendBoolDart>('objc_msgSend')(
        controller, _selector('isPrintingAvailable'));
  }

  /// Opens the print sheet for [pages] (PNG bytes) and answers
  /// `{'pages': n}` when it was printed and `{'pages': 0}` when cancelled.
  Future<Map<String, Object?>> print(List<Uint8List> pages, {String? title}) {
    final _Send0Dart send0 = _objc.lookupFunction<_Send0Native, _Send0Dart>('objc_msgSend');
    final _Send1Dart send1 = _objc.lookupFunction<_Send1Native, _Send1Dart>('objc_msgSend');
    final _SendBytesDart sendBytes = _objc.lookupFunction<_SendBytesNative, _SendBytesDart>('objc_msgSend');
    final _SendLongDart sendLong = _objc.lookupFunction<_SendLongNative, _SendLongDart>('objc_msgSend');
    final _SendPresentDart present = _objc.lookupFunction<_SendPresentNative, _SendPresentDart>('objc_msgSend');

    if (!available) {
      throw StateError('This device has no AirPrint support (UIPrintInteractionController.isPrintingAvailable is false).');
    }
    final Pointer<Void> controller = send0(_class('UIPrintInteractionController'), _selector('sharedPrintController'));
    final Pointer<Void> info = send0(_class('UIPrintInfo'), _selector('printInfo'));
    send1(info, _selector('setJobName:'), _string(title ?? 'Document'));
    sendLong(info, _selector('setOutputType:'), dvIosPrintOutputGeneral);
    send1(controller, _selector('setPrintInfo:'), info);

    final Pointer<Void> items = send0(_class('NSMutableArray'), _selector('array'));
    for (final Uint8List page in pages) {
      final Pointer<Uint8> bytes = calloc<Uint8>(page.length);
      try {
        bytes.asTypedList(page.length).setAll(0, page);
        // dataWithBytes:length: copies, so the buffer is freed straight after.
        final Pointer<Void> data = sendBytes(_class('NSData'), _selector('dataWithBytes:length:'), bytes, page.length);
        final Pointer<Void> image = send1(_class('UIImage'), _selector('imageWithData:'), data);
        if (image == nullptr) throw ArgumentError('A page is not an image UIKit can decode.');
        send1(items, _selector('addObject:'), image);
      } finally {
        calloc.free(bytes);
      }
    }
    send1(controller, _selector('setPrintingItems:'), items);

    final Completer<Map<String, Object?>> closed = Completer<Map<String, Object?>>();
    final NativeCallable<_PrintCompletionNative> completion = NativeCallable<_PrintCompletionNative>.listener(
      (Pointer<Void> block, Pointer<Void> controller, bool completed, Pointer<Void> error) {
        if (!closed.isCompleted) closed.complete(<String, Object?>{'pages': completed ? pages.length : 0});
      },
    )..keepIsolateAlive = false;

    // Not freed: UIKit may hold the block past the call. One small
    // allocation per print.
    final Pointer<_BlockDescriptor> descriptor = calloc<_BlockDescriptor>();
    descriptor.ref
      ..reserved = 0
      ..size = sizeOf<_BlockLiteral>();
    final Pointer<_BlockLiteral> block = calloc<_BlockLiteral>();
    block.ref
      ..isa = _objc.lookup<Void>('_NSConcreteGlobalBlock')
      ..flags = _blockIsGlobal
      ..reserved = 0
      ..invoke = completion.nativeFunction
      ..descriptor = descriptor;

    final bool shown = present(controller, _selector('presentAnimated:completionHandler:'), true, block.cast<Void>());
    if (!shown) {
      completion.close();
      throw StateError('iOS did not show the print sheet.');
    }
    return closed.future;
  }
}
