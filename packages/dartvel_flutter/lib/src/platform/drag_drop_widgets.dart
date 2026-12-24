/// Drag and drop on one widget, rather than the whole window.
///
/// `DVModifier().dropTarget(...)` makes a box take what is dropped on it, and
/// `DVModifier().draggable(...)` makes one carry something out. Both work on
/// every target: where the platform has its own drag and drop the drop or
/// drag is the operating system's, so it crosses into and out of other
/// applications; where it has none (some embedded displays), the same two
/// modifiers still move things between widgets inside the application.
library;

import 'dart:async';

import 'package:flutter/gestures.dart'
    show
        GestureMultiDragStartCallback,
        ImmediateMultiDragGestureRecognizer,
        MultiDragGestureRecognizer,
        PointerDeviceKind,
        PointerHoverEvent;
import 'package:flutter/widgets.dart';

import 'drag_drop.dart';
import 'incoming_file.dart';

/// What `.dropTarget(...)` was given.
class DVDropTargetSpec {
  const DVDropTargetSpec({
    required this.onDrop,
    this.types = const <DVDropType>{
      DVDropType.files,
      DVDropType.text,
      DVDropType.urls,
    },
    this.onHover,
  });

  final void Function(DVDropEvent event) onDrop;
  final Set<DVDropType> types;
  final void Function(bool hovering)? onHover;
}

/// Takes drops that land inside [child].
class DVDropTarget extends StatefulWidget {
  const DVDropTarget({super.key, required this.spec, required this.child});

  final DVDropTargetSpec spec;
  final Widget child;

  @override
  State<DVDropTarget> createState() => _DVDropTargetState();
}

class _DVDropTargetState extends State<DVDropTarget> {
  late final DVDropTargetRegistration _registration = DVDropTargetRegistration(
    bounds: _bounds,
    types: widget.spec.types,
    onDrop: (DVDropEvent event) => widget.spec.onDrop(event),
    onHover: (bool hovering) => widget.spec.onHover?.call(hovering),
  );

  Rect? _bounds() {
    if (!mounted) return null;
    final RenderObject? object = context.findRenderObject();
    if (object is! RenderBox || !object.hasSize || !object.attached) {
      return null;
    }
    return object.localToGlobal(Offset.zero) & object.size;
  }

  @override
  void initState() {
    super.initState();
    unawaited(DVDragDrop.addTarget(_registration));
  }

  @override
  void didUpdateWidget(covariant DVDropTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    _registration.types = widget.spec.types;
  }

  @override
  void dispose() {
    DVDragDrop.removeTarget(_registration);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Inside the application the drag is Flutter's own, so this also takes a
    // drag that never left the window, on a target with no system drag.
    return DragTarget<DVDragPayload>(
      onWillAcceptWithDetails: (DragTargetDetails<DVDragPayload> details) {
        final bool admits = dvDropEventFromPayload(
          details.data,
          details.offset,
        ).carriesAnyOf(widget.spec.types);
        if (admits) widget.spec.onHover?.call(true);
        return admits;
      },
      onLeave: (_) => widget.spec.onHover?.call(false),
      onAcceptWithDetails: (DragTargetDetails<DVDragPayload> details) {
        widget.spec.onHover?.call(false);
        widget.spec.onDrop(
          dvDropEventFromPayload(
            details.data,
            details.offset,
          ).onlyOf(widget.spec.types),
        );
      },
      builder: (
        BuildContext context,
        List<DVDragPayload?> candidates,
        List<dynamic> rejected,
      ) => widget.child,
    );
  }
}

/// A payload dragged inside the application, as the drop it would be.
DVDropEvent dvDropEventFromPayload(DVDragPayload payload, Offset at) =>
    DVDropEvent(
      text: payload.text,
      urls: payload.urls,
      files: <DVIncomingFile>[
        for (final DVOutgoingFile file in payload.files)
          DVIncomingFile(
            name: file.name,
            mimeType: file.mimeType ?? dvMimeTypeFor(file.name),
            path: file.path,
            size: file.bytes?.length,
            read: file.bytes == null
                ? null
                : () async => dvAsUint8List(file.bytes!),
          ),
      ],
      x: at.dx,
      y: at.dy,
    );

/// Carries [payload] out of [child] when it is dragged.
class DVDraggable extends StatefulWidget {
  const DVDraggable({super.key, required this.payload, required this.child});

  final DVDragPayload payload;
  final Widget child;

  @override
  State<DVDraggable> createState() => _DVDraggableState();
}

class _DVDraggableState extends State<DVDraggable> {
  bool _hovered = false;
  DVDragPayload? _armedPayload;

  /// In a browser: whether a widget in the application takes the payload, so
  /// a press here starts the application's own drag rather than the
  /// browser's. Asked again whenever a pointer comes over or presses, since
  /// drop targets come and go.
  bool _inApp = true;

  void _decide() {
    final bool inApp = DVDragDrop.takenInApp(widget.payload);
    if (inApp != _inApp) setState(() => _inApp = inApp);
    if (inApp) _disarm();
  }

  void _arm() {
    _armedPayload = widget.payload;
    if (!identical(DVDragDrop.pendingPayload, widget.payload)) {
      DVDragDrop.pendingPayload = widget.payload;
    }
  }

  void _disarm() {
    if (_armedPayload != null &&
        identical(DVDragDrop.pendingPayload, _armedPayload)) {
      DVDragDrop.pendingPayload = null;
    }
    _armedPayload = null;
  }

  @override
  void didUpdateWidget(covariant DVDraggable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_armedPayload != null &&
        identical(DVDragDrop.pendingPayload, _armedPayload)) {
      _arm();
    }
  }

  @override
  void dispose() {
    _disarm();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const DVDragDrop dragDrop = DVDragDrop();
    final DVDragPayload payload = widget.payload;
    final Widget child = widget.child;
    if (!dragDrop.canDragOut) {
      // No system drag on this target: a drag inside the application, so
      // `.dropTarget(...)` elsewhere in it still takes it.
      return _dvInAppDraggable(payload, child);
    }
    final bool startsDrags = dragDrop.startsDrags;
    if (startsDrags) {
      // Dart starts the platform's drag (the desktops, iPadOS, Android), and
      // the platform hands a drop inside the window back as a drop.
      return Listener(
        // Set before the platform asks: iPadOS starts its own drag from the
        // pointer and asks what it carries at that moment. Taken back when
        // the press ends, or a later long press on something else would
        // drag this; a drag the platform started has read it by then.
        onPointerDown: (_) => _arm(),
        onPointerUp: (_) => _disarm(),
        onPointerCancel: (_) => _disarm(),
        child: GestureDetector(
          // A finger holds before it drags, so a scroll stays a scroll; a
          // mouse drags at once, as it does on a desktop.
          onLongPressStart: (LongPressStartDetails details) => unawaited(
            dragDrop.startDrag(
              payload,
              x: details.globalPosition.dx,
              y: details.globalPosition.dy,
            ),
          ),
          onPanStart: (DragStartDetails details) {
            if (details.kind == PointerDeviceKind.mouse) {
              unawaited(
                dragDrop.startDrag(
                  payload,
                  x: details.globalPosition.dx,
                  y: details.globalPosition.dy,
                ),
              );
            }
          },
          child: child,
        ),
      );
    }
    // A browser. It starts its own drag from a press on an element marked
    // draggable, and only from the press: a drag already under way cannot
    // become the browser's, and the browser's drag shows the whole page and
    // reaches the page's widgets only through its own drop events. So the
    // choice is made before the press. When a widget in the application
    // takes the payload the drag is Flutter's own (at once for a mouse,
    // after a hold for a finger) and lands on that widget; when nothing here
    // takes it the page is marked draggable and the drag goes out to another
    // tab or application.
    return MouseRegion(
      // A browser decides at the press whether a movement is a drag, and the
      // press is Flutter's before it is this widget's: so a mouse over the
      // draggable sets the payload ahead of the press.
      onEnter: (_) {
        _hovered = true;
        _decide();
        if (!_inApp) _arm();
      },
      onHover: (PointerHoverEvent _) {
        _decide();
        // Re-armed after a drag ended with the mouse still here.
        if (!_inApp && DVDragDrop.pendingPayload == null) _arm();
      },
      onExit: (_) {
        _hovered = false;
        _disarm();
      },
      child: Listener(
        onPointerDown: (_) {
          _decide();
          if (!_inApp) _arm();
        },
        // Taken back when the press ends, or a later long press on something
        // else would drag this. A drag the browser started has already read
        // it by then. A mouse still over it stays armed.
        onPointerUp: (_) => _hovered && !_inApp ? _arm() : _disarm(),
        onPointerCancel: (_) => _disarm(),
        // Flutter's drag floats in an overlay; with none above (a draggable
        // outside any app shell) there is nowhere in the page to drag it to,
        // and only the browser's drag is left.
        child: Overlay.maybeOf(context) == null
            ? child
            : _dvInAppDraggable(payload, child, enabled: _inApp),
      ),
    );
  }
}

/// Flutter's own drag of [payload]: at once for a mouse, as on a desktop,
/// and after a hold for a finger or a pen, so a swipe stays a scroll.
Widget _dvInAppDraggable(
  DVDragPayload payload,
  Widget child, {
  bool enabled = true,
}) {
  final Widget feedback = Opacity(opacity: 0.7, child: child);
  final Widget whenDragging = Opacity(opacity: 0.4, child: child);
  final int? drags = enabled ? null : 0;
  return _DVMouseDraggable(
    data: payload,
    feedback: feedback,
    childWhenDragging: whenDragging,
    maxSimultaneousDrags: drags,
    child: LongPressDraggable<DVDragPayload>(
      data: payload,
      feedback: feedback,
      childWhenDragging: whenDragging,
      maxSimultaneousDrags: drags,
      child: child,
    ),
  );
}

/// A [Draggable] that only a mouse starts, and at once.
class _DVMouseDraggable extends Draggable<DVDragPayload> {
  const _DVMouseDraggable({
    required super.data,
    required super.feedback,
    super.childWhenDragging,
    super.maxSimultaneousDrags,
    required super.child,
  });

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) => ImmediateMultiDragGestureRecognizer(
    supportedDevices: const <PointerDeviceKind>{PointerDeviceKind.mouse},
  )..onStart = onStart;
}

/// [child] as a drop target and/or a draggable, as the modifier asked.
Widget dvWrapDragDrop(
  Widget child,
  DVDropTargetSpec? dropTarget,
  DVDragPayload? draggable,
) {
  Widget result = child;
  if (draggable != null) {
    result = DVDraggable(payload: draggable, child: result);
  }
  if (dropTarget != null) {
    result = DVDropTarget(spec: dropTarget, child: result);
  }
  return result;
}
