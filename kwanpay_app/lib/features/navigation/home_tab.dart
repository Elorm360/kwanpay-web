import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../business/data/business_provider.dart';
import '../business/presentation/business_home_screen.dart';
import '../home/presentation/home_screen.dart';

/// Travelers see their wallet. Business owners see their business first,
/// with their own wallet one tap away.
class HomeTab extends ConsumerStatefulWidget {
  const HomeTab({super.key});

  @override
  ConsumerState<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends ConsumerState<HomeTab> {
  bool? _chosen;

  Future<void> _notABusiness() async {
    try {
      await saveAccountUse(AccountUse.travel);
      ref.invalidate(accountUseProvider);
    } catch (_) {
      if (mounted) setState(() => _chosen = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Owners from before we asked: next time, open on their business at once.
    ref.listen(myBusinessProvider, (_, next) {
      final approved = next.valueOrNull?.isApproved ?? false;
      if (approved && ref.read(accountUseProvider) == null) {
        saveAccountUse(
          AccountUse.business,
        ).then((_) => mounted ? ref.invalidate(accountUseProvider) : null).catchError((_) => null);
      }
    });
    final business = ref.watch(myBusinessProvider).valueOrNull;
    if (business == null && ref.watch(accountUseProvider) != AccountUse.business) {
      return const HomeScreen();
    }
    final onBusiness = _chosen ?? business?.status != 'rejected';
    final sides = HomeSides(onBusiness: onBusiness, onChange: (value) => setState(() => _chosen = value));
    return IndexedStack(
      index: onBusiness ? 0 : 1,
      children: [
        BusinessHomeScreen(sides: sides, onNotABusiness: _notABusiness),
        HomeScreen(sides: sides),
      ],
    );
  }
}

/// "Business | My wallet".
class HomeSides extends StatelessWidget {
  final bool onBusiness;
  final ValueChanged<bool> onChange;

  const HomeSides({super.key, required this.onBusiness, required this.onChange});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(999)),
    child: Row(children: [_side('Business', true), _side('My wallet', false)]),
  );

  Widget _side(String label, bool business) {
    final selected = business == onBusiness;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? AppColors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => onChange(business),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? AppColors.primary : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
