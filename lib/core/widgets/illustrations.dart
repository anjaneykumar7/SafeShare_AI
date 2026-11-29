import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import 'motion.dart';

/// Drawings used on onboarding, home and empty screens. They are built from
/// the same three things as the app itself: grey text lines, the marker
/// highlight for something found, and the black bar that replaces it.

Color _textLine(BuildContext context) => context.palette.title.withValues(alpha: context.isDark ? 0.22 : 0.13);
Color _redactColor(BuildContext context) => context.isDark ? Colors.black : AppColors.ink;

Widget _line(double w, Color c, {double h = 9}) => Container(
  height: h,
  width: w,
  decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(1.5)),
);

/// A grey text line that a highlighter sweeps over ([found] 0..1) and that
/// is then blacked out ([black] 0..1).
class _RedactableLine extends StatelessWidget {
  const _RedactableLine({required this.width, required this.found, required this.black});
  final double width;
  final double found;
  final double black;

  @override
  Widget build(BuildContext context) {
    const h = 15.0;
    final grey = _textLine(context);
    final inked = AppColors.ink.withValues(alpha: 0.3);
    return SizedBox(
      width: width + 8,
      height: h,
      child: Stack(
        children: [
          if (found > 0)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: (width + 8) * found,
              child: DecoratedBox(
                decoration: BoxDecoration(color: context.palette.marker, borderRadius: BorderRadius.circular(2)),
              ),
            ),
          Positioned(left: 4, top: 3, child: _line(width, Color.lerp(grey, inked, found)!)),
          if (black > 0)
            Positioned.fill(
              child: Opacity(
                opacity: black,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: _redactColor(context), borderRadius: BorderRadius.circular(2)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A small form: the app finds three private lines and blacks them out.
///
/// [progress] runs 0..1. With [loop] the marks fade away at the end so the
/// timeline can repeat; with [blackenAll] false the last line stays
/// highlighted (found, not yet removed), which is the home screen's rest state.
class RedactDemo extends StatelessWidget {
  const RedactDemo({super.key, required this.progress, this.blackenAll = true, this.loop = false});
  final Animation<double> progress;
  final bool blackenAll;
  final bool loop;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final grey = _textLine(context);
    Widget label(String t) =>
        SizedBox(width: 74, child: Text(t, style: context.text.labelSmall?.copyWith(fontSize: 11, letterSpacing: 0.2)));
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(
          color: p.card,
          border: Border.all(color: p.border),
          borderRadius: BorderRadius.circular(AppRadii.card),
        ),
        child: AnimatedBuilder(
          animation: progress,
          builder: (context, _) {
            final t = progress.value;
            final reset = loop ? 1 - phase(t, 0.9, 1) : 1.0;
            double found(int i) => phase(t, 0.10 + i * 0.13, 0.22 + i * 0.13) * reset;
            double black(int i) => (!blackenAll && i == 2) ? 0 : phase(t, 0.58 + i * 0.08, 0.68 + i * 0.08) * reset;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [_line(120, grey), const Spacer(), _line(44, grey)]),
                const SizedBox(height: 12),
                Row(
                  children: [
                    label('Name'),
                    _RedactableLine(width: 132, found: found(0), black: black(0)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    label('Aadhaar'),
                    _RedactableLine(width: 112, found: found(1), black: black(1)),
                    const SizedBox(width: 6),
                    _line(34, grey),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    label('Address'),
                    _RedactableLine(width: 150, found: found(2), black: black(2)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(children: [label('Amount'), const SizedBox(width: 4), _line(58, grey)]),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Onboarding 2: a phone reads its own page. A scan line passes, private
/// lines are marked and blacked out, and a lock closes. The cloud stays off.
class OnDeviceDemo extends StatelessWidget {
  const OnDeviceDemo({super.key, required this.progress});
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: FittedBox(
        child: SizedBox(
          width: 280,
          height: 250,
          child: AnimatedBuilder(
            animation: progress,
            builder: (context, _) {
              final t = progress.value;
              final reset = 1 - phase(t, 0.9, 1);
              final lock = Curves.easeOutBack.transform(phase(t, 0.7, 0.8, Curves.linear)) * reset;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 80,
                    top: 10,
                    width: 120,
                    height: 216,
                    child: CustomPaint(
                      painter: _PhonePainter(
                        t: t,
                        frame: p.title,
                        screen: p.card,
                        text: _textLine(context),
                        marker: p.marker,
                        redact: _redactColor(context),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    top: 4,
                    child: Icon(Icons.cloud_off_outlined, size: 44, color: p.muted.withValues(alpha: 0.7)),
                  ),
                  Positioned(
                    left: 140 - 20,
                    top: 206,
                    child: Transform.scale(
                      scale: lock,
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: p.title,
                          shape: BoxShape.circle,
                          border: Border.all(color: context.colors.surface, width: 3),
                        ),
                        child: Icon(Icons.lock, size: 18, color: context.colors.surface),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PhonePainter extends CustomPainter {
  _PhonePainter({
    required this.t,
    required this.frame,
    required this.screen,
    required this.text,
    required this.marker,
    required this.redact,
  });

  final double t;
  final Color frame;
  final Color screen;
  final Color text;
  final Color marker;
  final Color redact;

  static const _lines = [0.78, 0.62, 0.9, 0.55, 0.82, 0.7, 0.48];
  static const _private = {1: 0, 3: 1, 5: 2};

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(20));
    canvas.drawRRect(body, Paint()..color = screen);
    canvas.drawRRect(
      body.deflate(1.25),
      Paint()
        ..color = frame
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(size.width / 2, 12), width: 28, height: 4),
        const Radius.circular(2),
      ),
      Paint()..color = frame.withValues(alpha: 0.5),
    );

    final reset = 1 - phase(t, 0.9, 1);
    const left = 16.0;
    final inner = size.width - left * 2;
    const top = 34.0;
    const gap = 22.0;
    final scanY = top - 8 + (gap * _lines.length + 8) * phase(t, 0.06, 0.56, Curves.easeInOut);
    final scanning = t > 0.06 && t < 0.56;

    for (var i = 0; i < _lines.length; i++) {
      final y = top + i * gap;
      final w = inner * _lines[i];
      final rect = Rect.fromLTWH(left, y, w, 8);
      final k = _private[i];
      if (k == null) {
        canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(1.5)), Paint()..color = text);
        continue;
      }
      final box = rect.inflate(3);
      // Marked when the scan line reaches it, blacked out in order after.
      final crossT = 0.06 + 0.5 * ((y + 4 - (top - 8)) / (gap * _lines.length + 8));
      final found = phase(t, crossT, crossT + 0.05) * reset;
      final black = phase(t, 0.6 + k * 0.04, 0.66 + k * 0.04) * reset;
      if (found > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(box.left, box.top, box.width * found, box.height),
            const Radius.circular(2),
          ),
          Paint()..color = marker,
        );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(1.5)),
        Paint()..color = Color.lerp(text, AppColors.ink.withValues(alpha: 0.3), found)!,
      );
      if (black > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(box, const Radius.circular(2)),
          Paint()..color = redact.withValues(alpha: black),
        );
      }
    }

    if (scanning) {
      final band = Rect.fromLTWH(6, scanY - 22, size.width - 12, 22);
      canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [marker.withValues(alpha: 0), marker.withValues(alpha: 0.35)],
          ).createShader(band),
      );
      canvas.drawRect(Rect.fromLTWH(6, scanY - 1, size.width - 12, 2), Paint()..color = marker);
    }
  }

  @override
  bool shouldRepaint(_PhonePainter old) =>
      old.t != t || old.frame != frame || old.screen != screen || old.text != text || old.marker != marker;
}

/// Onboarding 3: the blacked-out page goes to the cloud only after "Send"
/// is tapped.
class ConsentDemo extends StatelessWidget {
  const ConsentDemo({super.key, required this.progress});
  final Animation<double> progress;

  static const _cardRect = Rect.fromLTWH(14, 74, 150, 104);
  static const _pill = Rect.fromLTWH(14, 192, 150, 38);
  static const _cloud = Offset(222, 52);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final grey = _textLine(context);
    final redact = _redactColor(context);

    Widget page({required double scale}) => Container(
      width: 150 * scale,
      height: 104 * scale,
      padding: EdgeInsets.all(14 * scale),
      decoration: BoxDecoration(
        color: p.card,
        border: Border.all(color: p.border),
        borderRadius: BorderRadius.circular(10 * scale),
        boxShadow: scale < 1
            ? [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 10, offset: const Offset(0, 4))]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _line(90 * scale, grey, h: 8 * scale),
          _line(108 * scale, redact, h: 12 * scale),
          _line(70 * scale, grey, h: 8 * scale),
          _line(96 * scale, redact, h: 12 * scale),
        ],
      ),
    );

    return ExcludeSemantics(
      child: FittedBox(
        child: SizedBox(
          width: 280,
          height: 250,
          child: AnimatedBuilder(
            animation: progress,
            builder: (context, _) {
              final t = progress.value;
              final reset = 1 - phase(t, 0.9, 1);
              final tap = phase(t, 0.16, 0.34, Curves.easeOut);
              final press = 1 - 0.06 * math.sin(math.pi * phase(t, 0.17, 0.29, Curves.linear));
              final fly = phase(t, 0.32, 0.7);
              final flying = t > 0.32 && t < 0.7;
              final arrived = phase(t, 0.66, 0.78, Curves.linear);
              final check = Curves.easeOutBack.transform(arrived) * reset;

              // Quadratic path from the page up and over to the cloud.
              final start = _cardRect.center;
              const control = Offset(120, -10);
              Offset at(double u) => Offset(
                (1 - u) * (1 - u) * start.dx + 2 * (1 - u) * u * control.dx + u * u * _cloud.dx,
                (1 - u) * (1 - u) * start.dy + 2 * (1 - u) * u * control.dy + u * u * _cloud.dy,
              );
              final pos = at(fly);
              final packetScale = 1 - 0.65 * fly;
              final packetOpacity = 1 - phase(fly, 0.8, 1, Curves.linear);
              final cloudColor = Color.lerp(p.muted.withValues(alpha: 0.6), p.title, arrived * reset)!;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: _cloud.dx - 44,
                    top: _cloud.dy - 40,
                    child: Icon(Icons.cloud_outlined, size: 88, color: cloudColor),
                  ),
                  Positioned(
                    left: _cloud.dx + 14,
                    top: _cloud.dy + 6,
                    child: Transform.scale(
                      scale: check,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(color: p.marker, shape: BoxShape.circle),
                        child: const Icon(Icons.check, size: 16, color: AppColors.ink),
                      ),
                    ),
                  ),
                  Positioned.fromRect(rect: _cardRect, child: page(scale: 1)),
                  Positioned.fromRect(
                    rect: _pill,
                    child: Transform.scale(
                      scale: press,
                      child: Container(
                        decoration: BoxDecoration(color: p.title, borderRadius: BorderRadius.circular(8)),
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.arrow_upward, size: 16, color: context.colors.surface),
                            const SizedBox(width: 6),
                            Text(
                              'Send',
                              style: context.text.labelLarge?.copyWith(color: context.colors.surface, fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (tap > 0 && tap < 1)
                    Positioned(
                      left: _pill.center.dx + 20 - 30 * tap,
                      top: _pill.center.dy - 30 * tap,
                      child: Container(
                        width: 60 * tap,
                        height: 60 * tap,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.marker.withValues(alpha: 0.55 * (1 - tap)),
                        ),
                      ),
                    ),
                  if (flying)
                    Positioned(
                      left: pos.dx - 75 * packetScale,
                      top: pos.dy - 52 * packetScale,
                      child: Opacity(
                        opacity: packetOpacity,
                        child: page(scale: packetScale),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A highlighter-yellow line that sweeps up and down over [child] while
/// [running], the way a page is read.
class ScanSweep extends StatefulWidget {
  const ScanSweep({super.key, required this.running, required this.child});
  final bool running;
  final Widget child;

  @override
  State<ScanSweep> createState() => _ScanSweepState();
}

class _ScanSweepState extends State<ScanSweep> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));

  void _sync() {
    if (widget.running && !reduceMotion(context)) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ScanSweep old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final marker = context.palette.marker;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: widget.running && !reduceMotion(context) ? 1 : 0,
              duration: Motion.medium,
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final down = _c.status != AnimationStatus.reverse;
                  return CustomPaint(
                    painter: _SweepPainter(y: Curves.easeInOut.transform(_c.value), down: down, color: marker),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SweepPainter extends CustomPainter {
  _SweepPainter({required this.y, required this.down, required this.color});
  final double y;
  final bool down;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final ly = size.height * y;
    const tail = 46.0;
    final band = down ? Rect.fromLTWH(0, ly - tail, size.width, tail) : Rect.fromLTWH(0, ly, size.width, tail);
    canvas.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: down
              ? [color.withValues(alpha: 0), color.withValues(alpha: 0.32)]
              : [color.withValues(alpha: 0.32), color.withValues(alpha: 0)],
        ).createShader(band),
    );
    canvas.drawRect(Rect.fromLTWH(0, ly - 1.5, size.width, 3), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.y != y || old.down != down || old.color != color;
}

/// Two kept pages, slightly fanned: for empty Library/History screens.
class StackedPages extends StatelessWidget {
  const StackedPages({super.key, this.size = 120});
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final grey = _textLine(context);
    Widget sheet(List<Widget> lines) => Container(
      width: 78,
      height: 96,
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      decoration: BoxDecoration(
        color: p.card,
        border: Border.all(color: p.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final l in lines) ...[l, const SizedBox(height: 8)],
        ],
      ),
    );
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: FittedBox(
          child: SizedBox(
            width: 120,
            height: 120,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.rotate(
                  angle: -0.14,
                  child: Transform.translate(
                    offset: const Offset(-14, 2),
                    child: sheet([_line(40, grey, h: 7), _line(50, grey, h: 7), _line(32, grey, h: 7)]),
                  ),
                ),
                Transform.rotate(
                  angle: 0.08,
                  child: Transform.translate(
                    offset: const Offset(12, 0),
                    child: sheet([
                      _line(44, grey, h: 7),
                      _line(54, _redactColor(context), h: 10),
                      _line(36, grey, h: 7),
                      _line(48, p.marker, h: 10),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
