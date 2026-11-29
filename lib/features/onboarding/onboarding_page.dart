import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/illustrations.dart';
import '../../core/widgets/motion.dart';
import '../../core/platform/device_words.dart';

enum _Art { redact, onDevice, consent }

class _Slide {
  const _Slide(this.art, this.title, this.body, this.loop);
  final _Art art;
  final String title;
  final String body;
  final Duration loop;
}

const _slides = [
  _Slide(
    _Art.redact,
    'Hide what you don’t want to share.',
    'Black out ID numbers, addresses and keys in screenshots, PDFs and text.',
    Duration(milliseconds: 4200),
  ),
  _Slide(
    _Art.onDevice,
    'It stays on your ${Here.device}.',
    'Reading, finding and blacking out all happen here. No sign-in.',
    Duration(milliseconds: 4600),
  ),
  _Slide(
    _Art.consent,
    'Cloud AI only if you say yes.',
    'You see the exact text before anything is sent.',
    Duration(milliseconds: 4600),
  ),
];

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _controller = PageController();
  var _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _finish() => context.go('${Routes.compatibility}?onboarding=1');

  void _next() {
    if (_index < _slides.length - 1) {
      _controller.nextPage(duration: const Duration(milliseconds: 420), curve: Curves.easeInOutCubic);
    } else {
      _finish();
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = _index == _slides.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                  child: Row(
                    children: [
                      const BrandTitle(),
                      const Spacer(),
                      AnimatedOpacity(
                        opacity: last ? 0 : 1,
                        duration: Motion.fast,
                        child: TextButton(onPressed: last ? null : _finish, child: const Text('Skip')),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: _slides.length,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (context, i) => AnimatedBuilder(
                      animation: _controller,
                      builder: (context, child) {
                        final page = _controller.hasClients && _controller.position.haveDimensions
                            ? _controller.page ?? _index.toDouble()
                            : _index.toDouble();
                        return _SlideView(slide: _slides[i], offset: i - page, active: i == _index);
                      },
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Row(
                    children: [
                      _Dots(
                        count: _slides.length,
                        index: _index,
                        onTap: (i) {
                          _controller.animateToPage(
                            i,
                            duration: const Duration(milliseconds: 420),
                            curve: Curves.easeInOutCubic,
                          );
                        },
                      ),
                      const Spacer(),
                      AnimatedSize(
                        duration: Motion.medium,
                        curve: Motion.ease,
                        child: SizedBox(
                          width: last ? 180 : 132,
                          child: GradientButton(
                            label: last ? 'Start' : 'Next',
                            trailingIcon: Icons.arrow_forward,
                            onPressed: _next,
                          ),
                        ),
                      ),
                    ],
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

/// Page position: a short bar for each slide, the current one long and ink.
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index, required this.onTap});
  final int count;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Page ${index + 1} of $count',
      child: Row(
        children: [
          for (var i = 0; i < count; i++)
            GestureDetector(
              onTap: () => onTap(i),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 12),
                child: AnimatedContainer(
                  duration: Motion.medium,
                  curve: Motion.ease,
                  width: i == index ? 26 : 8,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == index ? context.colors.primary : context.palette.border,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SlideView extends StatefulWidget {
  const _SlideView({required this.slide, required this.offset, required this.active});
  final _Slide slide;

  /// Distance from the centre of the viewport in pages (-1..1 while swiping).
  final double offset;
  final bool active;

  @override
  State<_SlideView> createState() => _SlideViewState();
}

class _SlideViewState extends State<_SlideView> with SingleTickerProviderStateMixin, LoopingTimeline {
  @override
  Duration get loopDuration => widget.slide.loop;

  @override
  double get restAt => 0.85;

  @override
  bool get loopActive => widget.active;

  @override
  void didUpdateWidget(_SlideView old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) {
      // Start the drawing from the beginning each time its page arrives.
      timeline.stop();
      timeline.value = 0;
      syncTimeline();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.offset.clamp(-1.0, 1.0);
    final width = MediaQuery.sizeOf(context).width.clamp(0, 560).toDouble();
    final art = switch (widget.slide.art) {
      _Art.redact => SizedBox(width: 300, child: RedactDemo(progress: timeline, loop: true)),
      _Art.onDevice => SizedBox(width: 280, height: 250, child: OnDeviceDemo(progress: timeline)),
      _Art.consent => SizedBox(width: 280, height: 250, child: ConsentDemo(progress: timeline)),
    };
    final fade = (1 - d.abs() * 1.6).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The drawing moves a little slower than the page: depth.
          Expanded(
            child: Transform.translate(
              offset: Offset(-d * width * 0.35, 0),
              child: Opacity(
                opacity: (1 - d.abs() * 0.9).clamp(0.0, 1.0),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360, maxHeight: 330),
                    // Full width, so the drawing scales up to fill it.
                    child: SizedBox(
                      width: double.infinity,
                      child: FittedBox(child: art),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Transform.translate(
            offset: Offset(d * width * 0.18, 0),
            child: Opacity(
              opacity: fade,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.slide.title, style: context.text.headlineLarge),
                  const SizedBox(height: 10),
                  Text(widget.slide.body, style: context.text.bodyLarge?.copyWith(color: context.palette.muted)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
