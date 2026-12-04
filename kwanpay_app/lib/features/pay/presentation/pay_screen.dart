import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/theme_colors.dart';
import '../../business/presentation/business_home_screen.dart';
import '../../../core/services/stellar/recoverable_wallet_service.dart';
import '../../../core/utils/money_error.dart';
import '../models/listed_business.dart';
import 'pay_request_screen.dart';

/// Pay: scan or type a business's payment code, or find a business on
/// KwanPay. Every listed business has been through onboarding (registered,
/// reviewed, approved, with a wallet); payments always go through the
/// business's own code, so the amount is the one the business set.
class PayScreen extends StatefulWidget {
  /// Swappable in tests.
  final Future<List<ListedBusiness>> Function()? loadBusinesses;

  const PayScreen({super.key, this.loadBusinesses});

  @override
  State<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<PayScreen> {
  final _search = TextEditingController();
  late Future<List<ListedBusiness>> _businesses = _load();
  String _query = '';
  String? _category;

  Future<List<ListedBusiness>> _load() =>
      (widget.loadBusinesses ?? ListedBusinessService().list)();

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _businesses = next);
    await next.catchError((_) => <ListedBusiness>[]);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _demoBusy = false;

  /// Private beta: gets a code from KwanPay Demo Café and opens it, so a
  /// tester can try a whole payment with test dollars on their own.
  Future<void> _tryDemo() async {
    if (_demoBusy) return;
    setState(() => _demoBusy = true);
    try {
      final code = await RecoverableWalletService().demoPaymentCode();
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PayRequestScreen(initialCode: code)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(moneyErrorMessage(error))));
    } finally {
      if (mounted) setState(() => _demoBusy = false);
    }
  }

  void _openCode({bool scan = false}) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PayRequestScreen(startWithScan: scan)),
      );

  void _showBusiness(ListedBusiness business) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: context.colorSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _BusinessAvatar(business: business, size: 52),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(business.name, style: AppTextStyles.title.copyWith(color: context.colorTextPrimary)),
                        const SizedBox(height: 2),
                        Text(
                          [business.categoryLabel, business.place].where((s) => s.isNotEmpty).join(' · '),
                          style: AppTextStyles.caption.copyWith(color: context.colorTextSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              const _VerifiedNote(),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'To pay ${business.name}, ask them for their KwanPay code. '
                "You'll see the amount they set before anything is paid.",
                style: AppTextStyles.body.copyWith(height: 1.45, color: context.colorTextPrimary),
              ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.medium)),
                  ),
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('Scan their code', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _openCode(scan: true);
                  },
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.medium)),
                  ),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _openCode();
                  },
                  child: const Text('Type the code they sent', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // A tab at the bottom of the app; also opened from "How do you want to
    // pay?", where it needs a way back.
    final pushed = Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: context.colorPaper,
      appBar: pushed ? AppBar(backgroundColor: context.colorPaper, elevation: 0, scrolledUnderElevation: 0) : null,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.xl),
            children: [
              Text('Pay', style: AppTextStyles.headline.copyWith(color: context.colorTextPrimary)),
              const SizedBox(height: 4),
              Text(
                'Pay a business with their KwanPay code.',
                style: AppTextStyles.body.copyWith(color: context.colorTextSecondary),
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: _ActionTile(
                      icon: Icons.qr_code_scanner_rounded,
                      title: 'Scan code',
                      subtitle: 'At the counter',
                      primary: true,
                      onTap: () => _openCode(scan: true),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: _ActionTile(
                      icon: Icons.keyboard_alt_outlined,
                      title: 'Enter code',
                      subtitle: 'Sent to you',
                      onTap: _openCode,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _DemoPaymentCard(busy: _demoBusy, onTap: _tryDemo),
              const SizedBox(height: AppSpacing.xl),
              Text(
                'Businesses on KwanPay',
                style: AppTextStyles.title.copyWith(color: context.colorTextPrimary),
              ),
              const SizedBox(height: AppSpacing.md),
              FutureBuilder<List<ListedBusiness>>(
                future: _businesses,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const _Loading();
                  }
                  if (snapshot.hasError) {
                    return _Message(
                      icon: Icons.wifi_off_rounded,
                      title: "We couldn't load businesses",
                      body: 'Check your connection, then try again.',
                      action: TextButton(onPressed: _refresh, child: const Text('Try again')),
                    );
                  }
                  return _list(snapshot.data ?? const []);
                },
              ),
              const SizedBox(height: AppSpacing.xl),
              _OwnBusinessLink(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const BusinessHomeScreen()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(List<ListedBusiness> all) {
    if (all.isEmpty) {
      return const _Message(
        icon: Icons.storefront_outlined,
        title: 'No businesses listed yet',
        body: 'Businesses appear here once KwanPay has reviewed and approved them. '
            'You can still pay any business that gives you a KwanPay code.',
      );
    }
    final categories = {for (final b in all) b.category}.toList()
      ..sort((a, b) => ListedBusiness.categoryLabels.keys.toList().indexOf(a)
          .compareTo(ListedBusiness.categoryLabels.keys.toList().indexOf(b)));
    final shown = all.where((b) => (_category == null || b.category == _category) && b.matches(_query)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (all.length > 4) ...[
          TextField(
            controller: _search,
            onChanged: (value) => setState(() => _query = value),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search by name, type or city',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: context.colorSurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.medium),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (categories.length > 1) ...[
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _Chip(label: 'All', selected: _category == null, onTap: () => setState(() => _category = null)),
                for (final c in categories)
                  _Chip(
                    label: ListedBusiness.categoryLabels[c] ?? 'Other',
                    selected: _category == c,
                    onTap: () => setState(() => _category = _category == c ? null : c),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (shown.isEmpty)
          const _Message(icon: Icons.search_off_rounded, title: 'No matches', body: 'Try another name or type.')
        else
          Container(
            decoration: BoxDecoration(
              color: context.colorSurface,
              borderRadius: BorderRadius.circular(AppRadius.large),
            ),
            child: Column(
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) Divider(height: 1, indent: 76, color: context.colorBorder),
                  _BusinessRow(business: shown[i], onTap: () => _showBusiness(shown[i])),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// "New here? Try a demo payment": pay a pretend café with test dollars.
class _DemoPaymentCard extends StatelessWidget {
  final bool busy;
  final VoidCallback onTap;

  const _DemoPaymentCard({required this.busy, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(AppRadius.large),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.large),
        onTap: busy ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md + 2),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(AppRadius.small),
                ),
                child: busy
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accent),
                      )
                    : const Icon(Icons.local_cafe_outlined, color: AppColors.accent),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      busy ? 'Getting a code from the café…' : 'New here? Try a demo payment',
                      style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Pay KwanPay Demo Café with your test money and see how paying works.',
                      style: AppTextStyles.caption.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white54),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool primary;
  final VoidCallback onTap;

  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.primary = false,
  });

  @override
  Widget build(BuildContext context) {
    final foreground = primary ? AppColors.primary : context.colorTextPrimary;
    return Material(
      color: primary ? AppColors.accent : context.colorSurface,
      borderRadius: BorderRadius.circular(AppRadius.large),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.large),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md + 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: primary ? AppColors.primary.withValues(alpha: 0.12) : AppColors.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.small),
                ),
                child: Icon(icon, color: primary ? AppColors.primary : AppColors.accentInk),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(title, style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700, color: foreground)),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: AppTextStyles.caption.copyWith(
                  color: primary ? AppColors.primary.withValues(alpha: 0.8) : context.colorTextSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BusinessAvatar extends StatelessWidget {
  final ListedBusiness business;
  final double size;

  const _BusinessAvatar({required this.business, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(business.icon, color: AppColors.primary, size: size * 0.48),
    );
  }
}

class _BusinessRow extends StatelessWidget {
  final ListedBusiness business;
  final VoidCallback onTap;

  const _BusinessRow({required this.business, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.md),
        child: Row(
          children: [
            _BusinessAvatar(business: business),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          business.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700, color: context.colorTextPrimary),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.verified_rounded, size: 16, color: AppColors.success, semanticLabel: 'Approved'),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [business.categoryLabel, business.place].where((s) => s.isNotEmpty).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(color: context.colorTextSecondary),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: context.colorTextSecondary),
          ],
        ),
      ),
    );
  }
}

class _VerifiedNote extends StatelessWidget {
  const _VerifiedNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified_rounded, size: 18, color: AppColors.success),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Reviewed and approved by KwanPay',
              style: AppTextStyles.caption.copyWith(color: AppColors.success, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Chip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
        selectedColor: AppColors.primary,
        labelStyle: TextStyle(
          fontWeight: FontWeight.w600,
          color: selected ? Colors.white : context.colorTextPrimary,
        ),
        backgroundColor: context.colorSurface,
        side: BorderSide(color: selected ? AppColors.primary : context.colorBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill)),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 150,
      decoration: BoxDecoration(
        color: context.colorSurface,
        borderRadius: BorderRadius.circular(AppRadius.large),
      ),
      child: const Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  const _Message({required this.icon, required this.title, required this.body, this.action});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.colorSurface,
        borderRadius: BorderRadius.circular(AppRadius.large),
      ),
      child: Column(
        children: [
          Icon(icon, size: 30, color: context.colorTextSecondary),
          const SizedBox(height: AppSpacing.sm),
          Text(title, style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700, color: context.colorTextPrimary)),
          const SizedBox(height: 4),
          Text(
            body,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(color: context.colorTextSecondary),
          ),
          if (action != null) ...[const SizedBox(height: AppSpacing.sm), action!],
        ],
      ),
    );
  }
}

class _OwnBusinessLink extends StatelessWidget {
  final VoidCallback onTap;

  const _OwnBusinessLink({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.medium),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.medium),
            border: Border.all(color: context.colorBorder),
          ),
          child: Row(
            children: [
              const Icon(Icons.storefront_outlined, color: AppColors.accentInk),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Run a tourism business?',
                      style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700, color: context.colorTextPrimary),
                    ),
                    Text(
                      'Apply to take payments with KwanPay',
                      style: AppTextStyles.caption.copyWith(color: context.colorTextSecondary),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: context.colorTextSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
