import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_links.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/theme_colors.dart';
import '../../core/widgets/primary_button.dart';

/// What the person is telling us about.
enum FeedbackKind {
  problem('Something went wrong', Icons.error_outline_rounded),
  idea('An idea', Icons.lightbulb_outline_rounded),
  other('Something else', Icons.chat_bubble_outline_rounded);

  final String label;
  final IconData icon;
  const FeedbackKind(this.label, this.icon);
}

/// Sends feedback to the KwanPay team. [screen] says where it was opened
/// from, so a report like "it froze" comes with its context.
class FeedbackScreen extends StatefulWidget {
  final String? screen;

  /// Swappable in tests.
  final Future<void> Function(FeedbackKind kind, String message, String? screen)? send;

  const FeedbackScreen({super.key, this.screen, this.send});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _message = TextEditingController();
  FeedbackKind _kind = FeedbackKind.problem;
  bool _sending = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  static String _device() {
    if (kIsWeb) return 'web app, ${defaultTargetPlatform.name}';
    try {
      return '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
    } catch (_) {
      return 'unknown';
    }
  }

  Future<void> _defaultSend(FeedbackKind kind, String message, String? screen) async {
    await Supabase.instance.client.rpc('submit_app_feedback', params: {
      'p_kind': kind.name,
      'p_message': message,
      'p_screen': screen,
      'p_app_version': AppLinks.appVersion,
      'p_device': _device(),
    });
  }

  Future<void> _submit() async {
    final text = _message.text.trim();
    if (text.length < 3) {
      setState(() => _error = 'Tell us a little more, so we can act on it.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await (widget.send ?? _defaultSend)(_kind, text, widget.screen);
      if (mounted) setState(() => _sent = true);
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = "We couldn't send that. Check your connection and try again.");
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colorPaper,
      appBar: AppBar(
        title: const Text('Send feedback'),
        backgroundColor: context.colorPaper,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        child: _sent ? _thanks(context) : _form(context),
      ),
    );
  }

  Widget _form(BuildContext context) {
    return ListView(
      padding: AppSpacing.pagePadding,
      children: [
        Text(
          'Tell us what happened',
          style: AppTextStyles.title.copyWith(color: context.colorTextPrimary),
        ),
        const SizedBox(height: 6),
        Text(
          "A real person on the KwanPay team reads every message. Anything confusing, broken or slow helps.",
          style: AppTextStyles.body.copyWith(color: context.colorTextSecondary, height: 1.45),
        ),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final kind in FeedbackKind.values)
              ChoiceChip(
                avatar: Icon(kind.icon, size: 18, color: _kind == kind ? Colors.white : AppColors.primary),
                label: Text(kind.label),
                selected: _kind == kind,
                showCheckmark: false,
                selectedColor: AppColors.primary,
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: _kind == kind ? Colors.white : context.colorTextPrimary,
                ),
                backgroundColor: context.colorSurface,
                side: BorderSide(color: _kind == kind ? AppColors.primary : context.colorBorder),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill)),
                onSelected: (_) => setState(() => _kind = kind),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _message,
          minLines: 5,
          maxLines: 10,
          maxLength: 2000,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: _kind == FeedbackKind.problem
                ? 'What were you doing, and what happened?'
                : _kind == FeedbackKind.idea
                    ? 'What would make KwanPay better for you?'
                    : 'Your message',
            filled: true,
            fillColor: context.colorSurface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.medium),
              borderSide: BorderSide(color: context.colorBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.medium),
              borderSide: BorderSide(color: context.colorBorder),
            ),
          ),
        ),
        Text(
          "We'll also send your app version and phone type, so we can reproduce problems. Never your balance or passwords.",
          style: AppTextStyles.caption.copyWith(color: context.colorTextSecondary),
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(_error!, style: const TextStyle(color: AppColors.error)),
        ],
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(text: _sending ? 'Sending…' : 'Send feedback', onPressed: _sending ? () {} : _submit),
      ],
    );
  }

  Widget _thanks(BuildContext context) {
    return Padding(
      padding: AppSpacing.pagePadding,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check_rounded, size: 52, color: AppColors.success),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Thank you', style: AppTextStyles.headline.copyWith(color: context.colorTextPrimary)),
          const SizedBox(height: AppSpacing.sm),
          Text(
            "Your message reached the KwanPay team. If we need more detail, we'll email you.",
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: context.colorTextSecondary, height: 1.45),
          ),
          const SizedBox(height: AppSpacing.xl),
          PrimaryButton(text: 'Done', onPressed: () => Navigator.pop(context)),
        ],
      ),
    );
  }
}
