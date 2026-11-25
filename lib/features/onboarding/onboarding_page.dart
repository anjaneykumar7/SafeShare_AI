import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/widgets/common.dart';

class _Slide {
  const _Slide(this.icon, this.title, this.body, this.points);
  final IconData icon;
  final String title;
  final String body;
  final List<String> points;
}

const _slides = [
  _Slide(
    Icons.waving_hand_outlined,
    'Welcome to SafeShare AI',
    'Detect, permanently redact and safely share screenshots, documents, PDFs and text.',
    ['No account needed', 'Works offline for local workflows', 'Built for India-specific IDs and developer secrets'],
  ),
  _Slide(
    Icons.verified_user_outlined,
    'Privacy-first by design',
    'Your originals stay on your device. Analysis and redaction run locally.',
    [
      'Detects Aadhaar, PAN, cards, UPI, emails, API keys and more',
      'Redactions are burned into pixels, not overlays',
      'Metadata and PDF text layers are removed on export',
    ],
  ),
  _Slide(
    Icons.hub_outlined,
    'Hybrid AI, under your control',
    'On-device AI when your device supports it. Cloud AI only for sanitized text you approve.',
    [
      'You see the exact text before anything is sent',
      'Original content is never sent to the cloud',
      'The app always shows which AI actually ran',
    ],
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

  void _next() {
    if (_index < _slides.length - 1) {
      _controller.nextPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    } else {
      context.go('${Routes.compatibility}?onboarding=1');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                  child: Row(
                    children: [
                      const BrandTitle(logoSize: 30, fontSize: 18),
                      const Spacer(),
                      TextButton(
                        onPressed: () => context.go('${Routes.compatibility}?onboarding=1'),
                        child: const Text('Skip'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: _slides.length,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (context, i) => _SlideView(slide: _slides[i]),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _slides.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: i == _index ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == _index ? context.colors.primary : context.palette.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: GradientButton(
                    label: _index == _slides.length - 1 ? 'Check my device' : 'Next',
                    trailingIcon: Icons.arrow_forward_rounded,
                    onPressed: _next,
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

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});
  final _Slide slide;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 170,
            height: 170,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [context.colors.primary.withValues(alpha: 0.22), context.palette.tint.withValues(alpha: 0.0)],
              ),
            ),
            child: Center(
              child: Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  gradient: AppColors.heroGradient,
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10))],
                ),
                child: Icon(slide.icon, color: Colors.white, size: 54),
              ),
            ),
          ),
          const SizedBox(height: 28),
          Text(slide.title, textAlign: TextAlign.center, style: context.text.headlineSmall),
          const SizedBox(height: 10),
          Text(slide.body,
              textAlign: TextAlign.center, style: context.text.bodyLarge?.copyWith(color: context.palette.muted)),
          const SizedBox(height: 24),
          for (final p in slide.points)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_circle_rounded, color: context.colors.primary, size: 22),
                  const SizedBox(width: 12),
                  Expanded(child: Text(p, style: context.text.bodyLarge)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
