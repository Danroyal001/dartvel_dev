// Motion polish for DVBox: lift on hover, press feedback, pointer tilt with
// parallax layers, layered depth, and the settings an application sets once.
//
// Every effect here obeys three rules:
//
// * Only transform and opacity change. Nothing is laid out again, so a
//   sibling never moves and the page never shifts (no CLS), and the motion
//   stays on the compositor at 60 fps.
// * Reduced motion -- the system setting or DV.Accessibility -- turns the
//   movement off, as does `DVMotion(enabled: false)` for the app or a
//   subtree. The box simply sits still.
// * A keyboard or a screen reader meets the same control. None of these
//   widgets adds a semantics node, a focus node or a tooltip; at rest the
//   transform is the identity, so the server-rendered document captured from
//   the semantics tree is unchanged.
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../dartvel_flutter.dart' show DVScreenContextX;

/// How an application moves: one set of values for every motion modifier.
///
/// Set once for the whole app from `dartvel.motion` in `pubspec.yaml` (the
/// build writes it into [DVMotion.app]), and overridden for a page or a
/// section with `DVModifier().motion(const DVMotion(...))` on its root box.
/// The modifiers (`liftOnHover`, `pressScale`, `tilt`, `revealOnScroll`)
/// read their defaults from here unless they are given a value.
class const DVMotion({
  /// False turns every motion modifier off for the subtree: no lift, no
  /// press scale, no tilt, no reveal animation. Hover colours and the focus
  /// ring stay, because they are feedback, not movement.
  final bool enabled = true,

  /// How far `liftOnHover()` raises a box, in logical pixels.
  final double hoverLift = 3,

  /// The scale `pressScale()` gives a box while it is pressed.
  final double pressScale = 0.98,

  /// The largest turn `tilt()` gives a box, in degrees, at its corners.
  final double tiltDegrees = 4,

  /// The viewing distance for `tilt()`, in logical pixels. Larger is flatter.
  final double perspective = 1000,

  /// How long a lift, a press or a tilt takes to arrive.
  final Duration duration = const Duration(milliseconds: 200),

  /// The curve those changes follow.
  final Curve curve = Curves.easeOutCubic,

  /// The gap between `revealOnScroll(order: n)` siblings.
  final Duration revealStep = const Duration(milliseconds: 70),

  /// The ring keyboard focus draws round a control, or null for the
  /// framework's blue. Not movement, so reduced motion leaves it alone.
  final Color? focusRingColor,
}) {
  /// The application's settings, written at startup from `dartvel.motion`.
  static DVMotion app = const DVMotion();

  /// The settings for [context]: the nearest `.motion(...)` above it, else
  /// [app].
  static DVMotion of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DVMotionScope>()?.motion ?? app;

  /// Whether movement may run at [context]: motion is enabled there and the
  /// reader has not asked for less of it.
  static bool allowed(BuildContext context) =>
      of(context).enabled && !context.screen.reducedMotion;

  /// These settings with the given values replaced.
  DVMotion copyWith({
    bool? enabled,
    double? hoverLift,
    double? pressScale,
    double? tiltDegrees,
    double? perspective,
    Duration? duration,
    Curve? curve,
    Duration? revealStep,
    Color? focusRingColor,
  }) =>
      DVMotion(
        enabled: enabled ?? this.enabled,
        hoverLift: hoverLift ?? this.hoverLift,
        pressScale: pressScale ?? this.pressScale,
        tiltDegrees: tiltDegrees ?? this.tiltDegrees,
        perspective: perspective ?? this.perspective,
        duration: duration ?? this.duration,
        curve: curve ?? this.curve,
        revealStep: revealStep ?? this.revealStep,
        focusRingColor: focusRingColor ?? this.focusRingColor,
      );
}

/// The settings a `.motion(...)` modifier puts over its subtree.
///
/// Framework-internal: an application says `DVModifier().motion(...)`.
class DVMotionScope extends InheritedWidget {
  /// Puts [motion] over [child].
  const DVMotionScope({super.key, required this.motion, required super.child});

  /// The settings below this point.
  final DVMotion motion;

  @override
  bool updateShouldNotify(DVMotionScope oldWidget) => motion != oldWidget.motion;
}

/// What a box asked for of the motion modifiers. Every field is unset until a
/// modifier sets it; [merge] layers one over another the way DVModifier does.
class const DVMotionSpec({
  /// `liftOnHover()`: rise under the mouse.
  final bool lift = false,

  /// The distance given to `liftOnHover(distance)`, or null for the app's.
  final double? liftDistance,

  /// `pressScale()`: give under a press.
  final bool press = false,

  /// The scale given to `pressScale(scale)`, or null for the app's.
  final double? pressScaleValue,

  /// `tilt()`: turn toward the mouse.
  final bool tilt = false,

  /// The degrees given to `tilt(maxDegrees: ...)`, or null for the app's.
  final double? tiltDegrees,

  /// `parallax(depth)`: drift with the pointer inside a tilted box.
  final double? parallaxDepth,

  /// `depth(level)`: the resting depth, which a lift deepens by one level.
  final int? depthLevel,

  /// `motion(...)`: settings for this box's subtree.
  final DVMotion? scope,

  /// `focusRing(color)`: this control's focus ring colour.
  final Color? focusRingColor,

  /// `revealOnScroll(order: n)`: the place in a staggered row.
  final int revealOrder = 0,
}) {
  /// Whether this box needs the motion layer (pointer tracking + transform).
  bool get moves => lift || press || tilt;

  /// [other]'s set fields over this one's.
  DVMotionSpec merge(DVMotionSpec? other) => other == null
      ? this
      : DVMotionSpec(
          lift: other.lift || lift,
          liftDistance: other.liftDistance ?? liftDistance,
          press: other.press || press,
          pressScaleValue: other.pressScaleValue ?? pressScaleValue,
          tilt: other.tilt || tilt,
          tiltDegrees: other.tiltDegrees ?? tiltDegrees,
          parallaxDepth: other.parallaxDepth ?? parallaxDepth,
          depthLevel: other.depthLevel ?? depthLevel,
          scope: other.scope ?? scope,
          focusRingColor: other.focusRingColor ?? focusRingColor,
          revealOrder: other.revealOrder != 0 ? other.revealOrder : revealOrder,
        );
}

/// The soft, layered shadow for depth [level], 0 (flat) to 5 (floating).
///
/// Two layers per level -- a tight contact shadow and a wide ambient one --
/// because one hard shadow reads as a sticker and two read as distance.
/// [tint] colours them; a warm brand looks better with warm shadows than
/// with grey.
List<BoxShadow> dvDepthShadows(int level, {Color tint = const Color(0xFF0B1230)}) {
  final int clamped = level.clamp(0, 5);
  if (clamped == 0) return const <BoxShadow>[];
  final double step = clamped.toDouble();
  Color alpha(double opacity) => tint.withValues(alpha: opacity);
  return <BoxShadow>[
    BoxShadow(
      color: alpha(0.05 + 0.01 * step),
      offset: Offset(0, step * 0.5),
      blurRadius: step * 1.5,
    ),
    BoxShadow(
      color: alpha(0.06 + 0.012 * step),
      offset: Offset(0, step * 3),
      blurRadius: step * 6,
      spreadRadius: -step * 0.5,
    ),
  ];
}

/// Where the pointer is over the nearest tilted box, from (-1, -1) at its top
/// left to (1, 1) at its bottom right; zero when it is not over it.
class _DVTiltPointer extends InheritedWidget {
  const _DVTiltPointer({required this.at, required super.child});

  final Offset at;

  @override
  bool updateShouldNotify(_DVTiltPointer oldWidget) => at != oldWidget.at;
}

/// The pose the motion layer animates between.
class const _DVPose(final double lift, final double scale, final Offset tilt) {
  static const _DVPose rest = _DVPose(0, 1, Offset.zero);

  _DVPose lerpTo(_DVPose other, double t) => _DVPose(
        lift + (other.lift - lift) * t,
        scale + (other.scale - scale) * t,
        Offset.lerp(tilt, other.tilt, t)!,
      );

  @override
  bool operator ==(Object other) =>
      other is _DVPose && other.lift == lift && other.scale == scale && other.tilt == tilt;

  @override
  int get hashCode => Object.hash(lift, scale, tilt);
}

class _DVPoseTween extends Tween<_DVPose> {
  _DVPoseTween({super.end});

  @override
  _DVPose lerp(double t) => begin!.lerpTo(end!, t);
}

/// Tracks the pointer over a box and moves it: lift, press, tilt.
///
/// Framework-internal: DVBox puts one round a box whose modifier asks for
/// `liftOnHover`, `pressScale` or `tilt`. Pass-through for layout, hit
/// testing (the Listener does not claim the gesture) and semantics.
class DVMotionLayer extends StatefulWidget {
  /// Moves [child] as [spec] asks.
  const DVMotionLayer({super.key, required this.spec, required this.child, this.onHoverChanged});

  /// What the box asked for.
  final DVMotionSpec spec;

  /// The box.
  final Widget child;

  /// Told when the mouse enters or leaves, so a lift can deepen the box's
  /// shadow through its own decoration.
  final ValueChanged<bool>? onHoverChanged;

  @override
  State<DVMotionLayer> createState() => _DVMotionLayerState();
}

class _DVMotionLayerState extends State<DVMotionLayer> {
  bool _hovered = false;
  bool _pressed = false;
  Offset _pointer = Offset.zero;

  void _hover(bool over) {
    if (_hovered == over) return;
    setState(() {
      _hovered = over;
      if (!over) _pointer = Offset.zero;
    });
    widget.onHoverChanged?.call(over);
  }

  void _track(PointerEvent event) {
    // Mouse only: a finger has no hover, and a tilt that follows a scrolling
    // thumb is a page that lurches under the reader.
    if (event.kind != PointerDeviceKind.mouse || !widget.spec.tilt) return;
    final RenderObject? box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
    final Offset local = event.localPosition;
    final Offset at = Offset(
      ((local.dx / box.size.width) * 2 - 1).clamp(-1.0, 1.0),
      ((local.dy / box.size.height) * 2 - 1).clamp(-1.0, 1.0),
    );
    if (at != _pointer) setState(() => _pointer = at);
  }

  @override
  Widget build(BuildContext context) {
    final DVMotion motion = DVMotion.of(context);
    final bool allowed = DVMotion.allowed(context);
    final DVMotionSpec spec = widget.spec;

    final _DVPose target = !allowed
        ? _DVPose.rest
        : _DVPose(
            spec.lift && _hovered ? (spec.liftDistance ?? motion.hoverLift) : 0,
            spec.press && _pressed ? (spec.pressScaleValue ?? motion.pressScale) : 1,
            spec.tilt && _hovered ? _pointer : Offset.zero,
          );
    final double maxRadians = (spec.tiltDegrees ?? motion.tiltDegrees) * math.pi / 180;

    final Widget moving = TweenAnimationBuilder<_DVPose>(
      tween: _DVPoseTween(end: target),
      duration: allowed ? motion.duration : Duration.zero,
      curve: motion.curve,
      child: widget.child,
      builder: (BuildContext context, _DVPose pose, Widget? child) {
        final Matrix4 matrix = Matrix4.identity();
        if (pose.tilt != Offset.zero) {
          matrix.setEntry(3, 2, 1 / motion.perspective);
          // Toward the pointer: the corner under it dips away from the eye.
          matrix.rotateX(-pose.tilt.dy * maxRadians);
          matrix.rotateY(pose.tilt.dx * maxRadians);
        }
        if (pose.lift != 0) matrix.translateByDouble(0, -pose.lift, 0, 1);
        if (pose.scale != 1) matrix.scaleByDouble(pose.scale, pose.scale, 1, 1);
        return Transform(
          key: const ValueKey<String>('dv-motion'),
          alignment: Alignment.center,
          transform: matrix,
          // Hits follow what is drawn: a lifted card is pressed where it is.
          child: spec.tilt ? _DVTiltPointer(at: pose.tilt, child: child!) : child,
        );
      },
    );

    return MouseRegion(
      // No cursor of its own: a control under it sets the click cursor.
      opaque: false,
      onEnter: (PointerEnterEvent event) {
        if (event.kind == PointerDeviceKind.mouse) _hover(true);
      },
      onExit: (_) => _hover(false),
      onHover: _track,
      child: Listener(
        // Watching, not claiming: the tap still reaches the control.
        behavior: HitTestBehavior.translucent,
        onPointerDown: spec.press ? (_) => setState(() => _pressed = true) : null,
        onPointerUp: spec.press ? (_) => setState(() => _pressed = false) : null,
        onPointerCancel: spec.press ? (_) => setState(() => _pressed = false) : null,
        child: moving,
      ),
    );
  }
}

/// Drifts [child] with the pointer over the nearest tilted box, by up to
/// [depth] logical pixels; still when there is none, or motion is off.
class DVParallaxLayer extends StatelessWidget {
  /// A layer [depth] pixels deep.
  const DVParallaxLayer({super.key, required this.depth, required this.child});

  /// The farthest it drifts, in logical pixels. Negative drifts against the
  /// pointer, which reads as a layer further back.
  final double depth;

  /// The layer.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final Offset at = context.dependOnInheritedWidgetOfExactType<_DVTiltPointer>()?.at ?? Offset.zero;
    final Offset shift = DVMotion.allowed(context) ? at * depth : Offset.zero;
    return Transform(
      key: const ValueKey<String>('dv-parallax'),
      transform: Matrix4.translationValues(shift.dx, shift.dy, 0),
      child: child,
    );
  }
}
