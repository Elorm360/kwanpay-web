import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

class DashboardHeader extends StatelessWidget {
  final String userName;

  /// While true and the name isn't known yet, a placeholder stands in for
  /// it instead of a generic welcome line.
  final bool loading;

  /// Sits beside the profile tile (the notification bell on Home).
  final Widget? action;

  const DashboardHeader({
    super.key,
    this.action,
    required this.userName,
    this.loading = false,
  });

  String getGreeting() {
    final hour = DateTime.now().hour;

    if (hour < 5) return "Good evening";
    if (hour < 12) return "Good morning";
    if (hour < 17) return "Good afternoon";
    return "Good evening";
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  getGreeting(),
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (userName.isEmpty && loading)
                  Container(
                    width: 140,
                    height: 20,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  )
                else
                  Text(
                    userName.isEmpty ? "Welcome to KwanPay" : userName,
                    style: AppTextStyles.title,
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          ?action,
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(AppRadius.large),
            ),
            child: const Icon(
              Icons.person_outline,
              color: AppColors.accent,
            ),
          ),
        ],
      ),
    );
  }
}
