import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/animated_mark.dart';
import '../../core/widgets/kwanpay_lockup.dart';
import '../auth/presentation/login_screen.dart';
import '../auth/presentation/signup_screen.dart';
import 'onboarding_data.dart';
import 'onboarding_illustrations.dart';

/// The first screen a signed-out person sees: story-style slides that move
/// on their own (swipe to go faster), with Create account and Sign in
/// always on screen, as leading fintech apps do. Replaces the old intro
/// pages and the separate welcome screen.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> with TickerProviderStateMixin {
  static const _slideDuration = Duration(seconds: 5);

  final _pages = PageController();
  late final AnimationController _progress = AnimationController(vsync: this, duration: _slideDuration)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _advance();
    });
  late final AnimationController _float = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );
  int _page = 0;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.of(context).disableAnimations;
    if (!_reduceMotion && !_float.isAnimating) _float.repeat();
    if (!_progress.isAnimating && _progress.value == 0) _progress.forward();
  }

  @override
  void dispose() {
    _progress.dispose();
    _float.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _advance() {
    final next = (_page + 1) % onboardingPages.length;
    _pages.animateToPage(next, duration: const Duration(milliseconds: 520), curve: Curves.easeInOutCubic);
  }

  void _onPageChanged(int index) {
    setState(() => _page = index);
    _progress
      ..reset()
      ..forward();
  }

  void _open(Widget screen) {
    _progress.stop();
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => screen))
        .then((_) {
      if (mounted) _progress.forward();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: AppColors.primary,
      ),
      child: Scaffold(
        backgroundColor: AppColors.primary,
        body: Stack(
          children: [
            // Soft amber light from the top, behind the product cards.
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, -0.55),
                    radius: 0.95,
                    colors: [Color(0x26D98E3B), Color(0x001E2340)],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                    child: Column(
                      children: [
                        _StoryBars(count: onboardingPages.length, current: _page, progress: _progress),
                        const SizedBox(height: 18),
                        const Row(
                          children: [
                            AnimatedKwanPayMark(size: 30),
                            SizedBox(width: 10),
                            KwanPayWordmark(fontSize: 20, onDark: true),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      // Hold to pause, like stories.
                      onLongPressStart: (_) => _progress.stop(),
                      onLongPressEnd: (_) => _progress.forward(),
                      child: PageView.builder(
                        controller: _pages,
                        onPageChanged: _onPageChanged,
                        itemCount: onboardingPages.length,
                        itemBuilder: (context, index) => _Slide(
                          index: index,
                          pages: _pages,
                          float: _float,
                          reduceMotion: _reduceMotion,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                    child: Column(
                      children: [
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.accent,
                              foregroundColor: AppColors.primary,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            onPressed: () => _open(const SignupScreen()),
                            child: const Text(
                              'Create account',
                              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: BorderSide(color: Colors.white.withValues(alpha: 0.28)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            onPressed: () => _open(const LoginScreen()),
                            child: const Text(
                              'I already have an account',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Private beta · Starting in Ghana',
                          style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.55)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One slide: the product card floats gently and slides with a little
/// parallax as you swipe; the words follow.
class _Slide extends StatelessWidget {
  final int index;
  final PageController pages;
  final AnimationController float;
  final bool reduceMotion;

  const _Slide({required this.index, required this.pages, required this.float, required this.reduceMotion});

  @override
  Widget build(BuildContext context) {
    final page = onboardingPages[index];
    return AnimatedBuilder(
      animation: Listenable.merge([pages, float]),
      builder: (context, _) {
        final position = pages.hasClients && pages.position.haveDimensions ? (pages.page ?? 0) : 0.0;
        final offset = (index - position).clamp(-1.0, 1.0);
        final bob = reduceMotion ? 0.0 : math.sin(float.value * 2 * math.pi) * 6;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Center(
                  child: Opacity(
                    opacity: (1 - offset.abs() * 0.6).clamp(0.0, 1.0),
                    child: Transform.translate(
                      // The card moves a little slower than the page.
                      offset: Offset(offset * 80, bob),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 340),
                        // Shrinks on short screens instead of overflowing.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(width: 340, child: OnboardingIllustration(art: page.art)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(offset * 30, 0),
                child: Opacity(
                  opacity: (1 - offset.abs()).clamp(0.0, 1.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        page.title,
                        style: const TextStyle(
                          fontSize: 32,
                          height: 1.12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        page.subtitle,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.5,
                          color: Colors.white.withValues(alpha: 0.72),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Thin bars at the top, one per slide; the current one fills over time.
class _StoryBars extends StatelessWidget {
  final int count;
  final int current;
  final Animation<double> progress;

  const _StoryBars({required this.count, required this.current, required this.progress});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Slide ${current + 1} of $count',
      child: AnimatedBuilder(
        animation: progress,
        builder: (_, _) => Row(
          children: [
            for (var i = 0; i < count; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    value: i < current ? 1 : i == current ? progress.value : 0,
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
