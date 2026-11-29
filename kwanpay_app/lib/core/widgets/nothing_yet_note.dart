import 'package:flutter/material.dart';

import '../../features/home/presentation/add_funds_screen.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';

/// Shown when there's no balance to use yet (top-ups aren't live), instead
/// of letting people fill in a form that can only fail.
class NothingYetNote extends StatelessWidget {
  final String text;

  const NothingYetNote({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline_rounded, color: AppColors.accentInk, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(text, style: AppTextStyles.body)),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AddFundsScreen()),
              ),
              child: const Text('See Add funds'),
            ),
          ),
        ],
      ),
    );
  }
}
