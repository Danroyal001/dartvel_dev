// The Win32 numbers behind full screen on a chosen display. The calls
// themselves need Windows (and are measured there, see the README); what is
// settled here is the arithmetic, because a wrong bit or a wrong origin is a
// projector window with a title bar, or one on the wrong monitor.
import 'dart:ui' show Rect;

import 'package:dartvel_windowing/dartvel_windowing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const int visible = 0x10000000; // WS_VISIBLE
  const int clipChildren = 0x02000000; // WS_CLIPCHILDREN
  const int overlapped = 0x00CF0000; // WS_OVERLAPPEDWINDOW

  test('full screen takes the title bar, borders and buttons and nothing else', () {
    final int before = visible | clipChildren | overlapped;
    final int after = DVWindowsFullscreen.fullscreenStyle(before);
    expect(after & overlapped, 0, reason: 'no frame left');
    expect(after & visible, visible, reason: 'still shown');
    expect(after & clipChildren, clipChildren, reason: 'everything else kept');
  });

  test('a style with no frame is left as it is', () {
    expect(DVWindowsFullscreen.fullscreenStyle(visible), visible);
  });

  test('never taking the keyboard sets the no-activate bit, and taking it again clears just that bit', () {
    const int tool = 0x00000080; // WS_EX_TOOLWINDOW
    final int off = DVWindowsFullscreen.extendedStyle(tool, takesFocus: false);
    expect(off & DVWindowsFullscreen.noActivate, DVWindowsFullscreen.noActivate);
    expect(off & tool, tool);
    final int on = DVWindowsFullscreen.extendedStyle(off, takesFocus: true);
    expect(on, tool);
  });

  test('a window fills its whole monitor, taskbar included, wherever the monitor is', () {
    final cover = DVWindowsFullscreen.coverage(const Rect.fromLTWH(1920, 0, 1280, 1024));
    expect((cover.left, cover.top, cover.width, cover.height), (1920, 0, 1280, 1024));
  });

  test('a monitor to the left of the primary has a negative origin and keeps it', () {
    final cover = DVWindowsFullscreen.coverage(const Rect.fromLTWH(-1920, -120, 1920, 1080));
    expect((cover.left, cover.top), (-1920, -120));
  });

  test('a window is centred on a monitor it is moved to', () {
    final at = DVWindowsFullscreen.centred(const Rect.fromLTWH(1920, 0, 1920, 1080), 960, 540);
    expect((at.left, at.top), (1920 + 480, 270));
  });

  test('a window bigger than the monitor goes to its corner, never off it', () {
    final at = DVWindowsFullscreen.centred(const Rect.fromLTWH(1920, 0, 800, 600), 1600, 900);
    expect((at.left, at.top), (1920, 0));
  });

  // Moving a window onto a monitor with another scale (a laptop at 150%, the
  // projector at 100%) makes Windows send WM_DPICHANGED in the middle of the
  // move, and Flutter answers it by resizing the window to the rectangle
  // Windows suggests: a projector window a third smaller, or back across the
  // edge. Flutter's own full screen puts the window again when that happens;
  // so does Dartvel's.
  test('a window a scale change resized or moved is put again; one that covers its monitor is not', () {
    final cover = DVWindowsFullscreen.coverage(const Rect.fromLTWH(2880, 0, 1920, 1080));
    expect(DVWindowsFullscreen.needsReissue(const Rect.fromLTWH(2880, 0, 1920, 1080), cover), isFalse);
    expect(DVWindowsFullscreen.needsReissue(const Rect.fromLTWH(2880, 0, 1280, 720), cover), isTrue, reason: 'shrunk by 96/144');
    expect(DVWindowsFullscreen.needsReissue(const Rect.fromLTWH(0, 0, 1920, 1080), cover), isTrue, reason: 'back on the primary');
    expect(DVWindowsFullscreen.needsReissue(const Rect.fromLTWH(2881, 0, 1919, 1080), cover), isFalse, reason: 'a pixel of rounding is not a miss');
    expect(DVWindowsFullscreen.needsReissue(null, cover), isTrue, reason: 'no rectangle read back: put it again');
  });

  test('a monitor at a negative origin is covered exactly and is not put again', () {
    final cover = DVWindowsFullscreen.coverage(const Rect.fromLTWH(-1024, 0, 1024, 768));
    expect(DVWindowsFullscreen.needsReissue(const Rect.fromLTWH(-1024, 0, 1024, 768), cover), isFalse);
  });
}
