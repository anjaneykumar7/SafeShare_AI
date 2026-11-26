import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/dependencies.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/motion.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.forward();
    }
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      final done = context.services.settings.state.onboardingDone;
      context.go(done ? Routes.home : Routes.onboarding);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget rise(Widget child, double from) => AnimatedBuilder(
      animation: _c,
      child: child,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(((_c.value - from) / (1 - from)).clamp(0.0, 1.0));
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, 10 * (1 - t)), child: child),
        );
      },
    );
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ScaleTransition(
              scale: Tween(begin: 0.86, end: 1.0).animate(
                CurvedAnimation(
                  parent: _c,
                  curve: const Interval(0, 0.5, curve: Curves.easeOutBack),
                ),
              ),
              child: AppLogo(size: 72, progress: _c),
            ),
            const SizedBox(height: 18),
            rise(Text('ShareLess', style: Theme.of(context).textTheme.headlineMedium), 0.45),
            const SizedBox(height: 6),
            rise(
              Text(
                'Share everything. Expose nothing.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.muted),
              ),
              0.6,
            ),
          ],
        ),
      ),
    );
  }
}
