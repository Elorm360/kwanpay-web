import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/presentation/login_screen.dart';
import '../services/app_lock_service.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'kwanpay_lockup.dart';
import 'primary_button.dart';

/// Covers the app until the person unlocks with fingerprint or face (or
/// the phone's PIN): when the app opens, and when it comes back after
/// [lockAfter] in the background. Only while someone is signed in and has
/// turned unlock on.
class AppLockGate extends StatefulWidget {
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;
  final Duration lockAfter;

  const AppLockGate({
    super.key,
    required this.child,
    required this.navigatorKey,
    this.lockAfter = const Duration(minutes: 2),
  });

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  final _lock = AppLockService();
  bool _locked = false;
  bool _prompting = false;
  DateTime? _backgroundedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lockIfNeeded();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_prompting) return; // The system prompt itself pauses the app.
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _backgroundedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final away = _backgroundedAt;
      _backgroundedAt = null;
      if (away != null && DateTime.now().difference(away) >= widget.lockAfter) {
        _lockIfNeeded();
      }
    }
  }

  Future<void> _lockIfNeeded() async {
    if (Supabase.instance.client.auth.currentUser == null) return;
    if (!await _lock.isEnabled()) return;
    if (!mounted) return;
    setState(() => _locked = true);
    await _unlock();
  }

  Future<void> _unlock() async {
    if (_prompting) return;
    _prompting = true;
    final ok = await _lock.confirm('Unlock KwanPay');
    _prompting = false;
    _backgroundedAt = null;
    if (ok && mounted) setState(() => _locked = false);
  }

  Future<void> _usePassword() async {
    await AuthService().signOut();
    await _lock.disable();
    if (!mounted) return;
    setState(() => _locked = false);
    widget.navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_locked)
          Positioned.fill(
            child: Material(
              color: AppColors.primary,
              child: SafeArea(
                child: Padding(
                  padding: AppSpacing.pagePadding,
                  child: Column(
                    children: [
                      const Spacer(flex: 2),
                      const KwanPayLockup(onDark: true, showTagline: false, markSize: 64, wordmarkSize: 30),
                      const SizedBox(height: AppSpacing.xxl),
                      IconButton(
                        iconSize: 64,
                        onPressed: _unlock,
                        tooltip: 'Unlock',
                        icon: const Icon(Icons.fingerprint_rounded, color: AppColors.accent),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      const Text(
                        'KwanPay is locked',
                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
                      ),
                      const Spacer(flex: 3),
                      PrimaryButton(text: 'Unlock', onPressed: _unlock),
                      const SizedBox(height: AppSpacing.sm),
                      TextButton(
                        onPressed: _usePassword,
                        child: const Text(
                          'Sign in with password instead',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
