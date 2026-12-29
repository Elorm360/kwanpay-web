import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// What a new password needs, ticked off as the person types it.
class PasswordRules extends StatelessWidget {
  final TextEditingController controller;

  const PasswordRules(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) => Wrap(
        spacing: AppSpacing.md,
        runSpacing: 6,
        children: [
          for (final (label, met) in AuthService.passwordRules)
            _Rule(label: label, met: met(value.text)),
        ],
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  final String label;
  final bool met;

  const _Rule({required this.label, required this.met});

  @override
  Widget build(BuildContext context) {
    final color = met ? AppColors.success : AppColors.textSecondary;
    return Semantics(
      label: met ? '$label, done' : '$label, still needed',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(met ? Icons.check_circle_rounded : Icons.circle_outlined, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(child: Text(label, style: AppTextStyles.caption.copyWith(color: color))),
        ],
      ),
    );
  }
}
