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
    Icons.visibility_off_outlined,
    'Hide personal details before you share',
    'Black out Aadhaar numbers, addresses, card numbers and API keys in screenshots, PDFs and text.',
    ['No sign-in', 'Works without internet', 'Reads Aadhaar, PAN, UPI, passports and API keys'],
  ),
  _Slide(
    Icons.smartphone_outlined,
    'Your file stays on this phone',
    'Text recognition, detection and redaction all run here.',
    [
      'Black boxes are written into the pixels, so they can’t be peeled off',
      'Exports drop photo location data and a PDF’s hidden text',
    ],
  ),
  _Slide(
    Icons.cloud_off_outlined,
    'Cloud AI only when you say so',
    'Summaries run on the phone when it has a model. For a cloud summary you see the exact redacted text first, and the app shows which AI wrote each result.',
    [],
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
      _controller.nextPage(duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                  child: Row(
                    children: [
                      const BrandTitle(),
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Row(
                    children: [
                      Text('${_index + 1} of ${_slides.length}', style: context.text.bodySmall),
                      const Spacer(),
                      SizedBox(
                        width: 160,
                        child: GradientButton(
                          label: _index == _slides.length - 1 ? 'Check my phone' : 'Next',
                          onPressed: _next,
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

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});
  final _Slide slide;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 48, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(slide.icon, size: 40, color: AppColors.primary),
          const SizedBox(height: 24),
          Text(slide.title, style: context.text.headlineMedium),
          const SizedBox(height: 12),
          Text(slide.body, style: context.text.bodyLarge?.copyWith(color: context.palette.muted)),
          if (slide.points.isNotEmpty) const SizedBox(height: 24),
          for (final p in slide.points)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.check, color: context.colors.primary, size: 20),
                  ),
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
