import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/auth_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_copy.dart';
import '../../core/widgets/animated_mark.dart';
import '../../core/widgets/kwanpay_lockup.dart';
import '../auth/presentation/email_verification_screen.dart';
import '../onboarding/onboarding_screen.dart';
import '../onboarding/setup/after_sign_in.dart';

/// Picks up where the system launch screen leaves off (same indigo, mark in
/// the same place): the route draws in, the name rises, and the app moves
/// on as soon as it knows where to go. No fixed wait.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  late final Future<Widget> _next = _decideNext();
  bool _left = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<Widget> _decideNext() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return const OnboardingScreen();
    if (!AuthService().isEmailVerified(user)) {
      return EmailVerificationScreen(email: user.email ?? '');
    }
    return screenAfterSignIn();
  }

  Future<void> _run() async {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion) {
      _controller.value = 1;
    } else {
      await _controller.forward();
    }
    Widget next;
    try {
      next = await _next;
    } catch (_) {
      next = const OnboardingScreen();
    }
    if (!mounted || _left) return;
    _left = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, _, _) => next,
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  double _interval(double begin, double end, Curve curve) =>
      curve.transform(((_controller.value - begin) / (end - begin)).clamp(0.0, 1.0));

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
            // A faint amber glow behind the mark, like light on a route.
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (_, _) => DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      radius: 0.9,
                      colors: [
                        AppColors.accent.withValues(alpha: 0.10 * _interval(0.2, 0.9, Curves.easeOut)),
                        AppColors.primary.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Center(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final rise = _interval(0.5, 0.92, Curves.easeOutCubic);
                  final tagline = _interval(0.75, 1, Curves.easeOut);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // The mark starts exactly where the launch screen left
                      // it, then lifts a little to make room for the name.
                      Transform.translate(
                        // 48 = half the height of the name and tagline below,
                        // which keeps the mark at screen centre until it lifts.
                        offset: Offset(0, 48 * (1 - rise)),
                        child: AnimatedKwanPayMark(
                          size: 96,
                          travel: _controller.value == 0 || _controller.value >= 0.75
                              ? -1
                              : _interval(0.05, 0.72, Curves.easeInOutSine),
                          glow: _interval(0.3, 0.9, Curves.easeOut),
                        ),
                      ),
                      const SizedBox(height: 28),
                      Opacity(
                        opacity: rise,
                        child: Transform.translate(
                          offset: Offset(0, 16 * (1 - rise)),
                          child: const KwanPayWordmark(fontSize: 34, onDark: true),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Opacity(
                        opacity: tagline,
                        child: Text(
                          AppCopy.tagline,
                          style: TextStyle(
                            fontSize: 15,
                            letterSpacing: 0.2,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
