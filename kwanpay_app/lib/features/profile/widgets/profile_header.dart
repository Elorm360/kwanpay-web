import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/road_card.dart';

class ProfileHeader extends StatelessWidget {
  final String userName;

  /// Without the @. Null if they have none, or it isn't known yet.
  final String? tag;

  /// The KYC tier name, e.g. "Basic" or "ID verified".
  final String tierName;

  const ProfileHeader({super.key, required this.userName, this.tag, this.tierName = 'Basic'});

  @override
  Widget build(BuildContext context) {
    final name = userName.trim().isEmpty ? 'User' : userName.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Profile', style: AppTextStyles.headline),
          const SizedBox(height: AppSpacing.md),
          RoadCard(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: AppColors.accent,
                  child: ExcludeSemantics(
                    child: Text(
                      name.characters.first.toUpperCase(),
                      style: AppTextStyles.headline.copyWith(color: AppColors.primary),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.title.copyWith(color: Colors.white),
                      ),
                      if (tag != null)
                        Text('@$tag', style: AppTextStyles.body.copyWith(color: Colors.white70)),
                      const SizedBox(height: AppSpacing.sm),
                      CardPill('$tierName account'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
