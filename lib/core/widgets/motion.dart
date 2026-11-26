import 'package:material_ui/material_ui.dart';

/// Motion helpers. Every animation here respects the system "remove
/// animations" setting and jumps straight to its end state when it is on.
bool reduceMotion(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

abstract final class Motion {
  static const fast = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 320);
  static const slow = Duration(milliseconds: 520);
  static const ease = Curves.easeOutCubic;
}

/// Fades and lifts its child into place once, after [delay].
/// Use increasing delays on siblings for a staggered entrance.
class Entrance extends StatefulWidget {
  const Entrance({super.key, required this.child, this.delay = Duration.zero, this.offset = 14});
  final Widget child;
  final Duration delay;

  /// How far below its final position the child starts, in logical pixels.
  final double offset;

  /// Convenience for list items: 60 ms between siblings, capped.
  static Duration step(int index) => Duration(milliseconds: 60 * (index > 8 ? 8 : index));

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.slow);
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _c.value = 1;
    } else if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = Motion.ease.transform(_c.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, widget.offset * (1 - t)), child: child),
        );
      },
    );
  }
}

/// Shrinks its child slightly while a finger is down, like a physical key.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.enabled = true, this.scale = 0.97});
  final Widget child;
  final bool enabled;
  final double scale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  var _down = false;

  void _set(bool v) {
    if (_down != v && widget.enabled) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Motion.fast,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Fades the child in whenever [changeKey] changes, without rebuilding the
/// child's subtree (so tab state is kept).
class FadeOnChange extends StatefulWidget {
  const FadeOnChange({super.key, required this.changeKey, required this.child});
  final Object changeKey;
  final Widget child;

  @override
  State<FadeOnChange> createState() => _FadeOnChangeState();
}

class _FadeOnChangeState extends State<FadeOnChange> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.medium, value: 1);

  @override
  void didUpdateWidget(FadeOnChange old) {
    super.didUpdateWidget(old);
    if (old.changeKey != widget.changeKey && !reduceMotion(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = Motion.ease.transform(_c.value);
        return Opacity(
          opacity: 0.2 + 0.8 * t,
          child: Transform.translate(offset: Offset(0, 8 * (1 - t)), child: child),
        );
      },
    );
  }
}

/// Screen-to-screen transition: the new screen slides in a short way from
/// the right and fades up while the old one drifts left. iOS keeps its
/// native swipe-back transition (it is not overridden in the theme).
class FadeSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const FadeSlidePageTransitionsBuilder();

  static final _inSlide = Tween<Offset>(
    begin: const Offset(0.07, 0),
    end: Offset.zero,
  ).chain(CurveTween(curve: Curves.easeOutCubic));
  static final _inFade = CurveTween(curve: const Interval(0, 0.7, curve: Curves.easeOut));
  static final _outSlide = Tween<Offset>(
    begin: Offset.zero,
    end: const Offset(-0.05, 0),
  ).chain(CurveTween(curve: Curves.easeOutCubic));

  @override
  Duration get transitionDuration => const Duration(milliseconds: 340);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (reduceMotion(context)) return child;
    return SlideTransition(
      position: secondaryAnimation.drive(_outSlide),
      child: SlideTransition(
        position: animation.drive(_inSlide),
        child: FadeTransition(opacity: animation.drive(_inFade), child: child),
      ),
    );
  }
}

/// A controller that loops a fixed-length timeline while [active], and
/// rests at [restAt] when motion is reduced.
mixin LoopingTimeline<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  late final AnimationController timeline = AnimationController(vsync: this, duration: loopDuration);

  Duration get loopDuration;
  double get restAt => 1;
  bool get loopActive => true;

  void syncTimeline() {
    if (reduceMotion(context)) {
      timeline.stop();
      timeline.value = restAt;
      return;
    }
    if (loopActive) {
      if (!timeline.isAnimating) timeline.repeat();
    } else {
      timeline.stop();
      timeline.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    syncTimeline();
  }

  @override
  void dispose() {
    timeline.dispose();
    super.dispose();
  }
}

/// Maps [t] into the 0..1 progress of the window [a, b], eased.
double phase(double t, double a, double b, [Curve curve = Curves.easeInOutCubic]) {
  if (t <= a) return 0;
  if (t >= b) return 1;
  return curve.transform((t - a) / (b - a));
}
