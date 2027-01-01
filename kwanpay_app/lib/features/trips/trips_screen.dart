import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/theme_colors.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/utils/day_label.dart';
import '../../core/widgets/road.dart';
import '../../core/widgets/road_card.dart';
import '../../core/widgets/road_sheet.dart';
import '../business/data/business_provider.dart';
import '../home/widgets/money_menus.dart';
import '../pay/models/listed_business.dart';
import '../pay/presentation/pay_request_screen.dart';
import 'data/trip.dart';
import 'data/trip_service.dart';
import 'new_trip_screen.dart';
import 'trip_screen.dart';

/// Trips: the ones this person sells or is going on, then the tours, stays,
/// rides and food anyone can pay with KwanPay.
/// Every listed business has been through onboarding (registered, reviewed,
/// approved, with a wallet); payments always go through the business's own
/// code, so the amount is the one the business set.
class TripsScreen extends ConsumerStatefulWidget {
  /// Swappable in tests.
  final Future<List<ListedBusiness>> Function()? loadBusinesses;

  const TripsScreen({super.key, this.loadBusinesses});

  @override
  ConsumerState<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends ConsumerState<TripsScreen> {
  final _search = TextEditingController();
  late Future<List<ListedBusiness>> _businesses = _load();
  String _query = '';
  String? _category;

  Future<List<ListedBusiness>> _load() => (widget.loadBusinesses ?? ListedBusinessService().list)();

  Future<void> _refresh() async {
    final next = _load();
    ref.invalidate(myTripsProvider);
    ref.invalidate(myBusinessProvider);
    setState(() => _businesses = next);
    await next.catchError((_) => <ListedBusiness>[]);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  void _showBusiness(ListedBusiness business) {
    showRoadSheet<void>(
      context,
      title: business.name,
      message: [business.categoryLabel, business.place].where((s) => s.isNotEmpty).join(' · '),
      children: (sheet) => [
        const _VerifiedNote(),
        const SizedBox(height: AppSpacing.md),
        Text(
          "Ask them for their KwanPay code. You'll see the amount they set before anything is paid.",
          style: AppTextStyles.body.copyWith(height: 1.45),
        ),
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(
          text: 'Scan their code',
          onPressed: () {
            Navigator.pop(sheet);
            scanToPay(context);
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          onPressed: () {
            Navigator.pop(sheet);
            _open(const PayRequestScreen());
          },
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(52), foregroundColor: AppColors.textPrimary),
          child: const Text('Type the code they sent'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final business = ref.watch(myBusinessProvider).valueOrNull;
    final trips = ref.watch(myTripsProvider);
    final mine = trips.valueOrNull ?? const <Trip>[];
    return Scaffold(
      backgroundColor: context.colorPaper,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.xl),
            children: [
              Text('Trips', style: AppTextStyles.headline.copyWith(color: context.colorTextPrimary)),
              const SizedBox(height: 4),
              Text(
                'Tours, stays, rides and food you can pay with KwanPay.',
                style: AppTextStyles.body.copyWith(color: context.colorTextSecondary),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (business != null && business.canTakePayments) ...[
                PrimaryButton(
                  text: 'Create a trip',
                  onPressed: () => _open(NewTripScreen(showCedis: business.country == 'GH')),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              if (trips.hasError && mine.isEmpty) ...[
                TextButton(
                  onPressed: () => ref.invalidate(myTripsProvider),
                  child: const Text("Couldn't load your trips. Try again"),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (mine.isNotEmpty) ...[
                const _SectionTitle('Your trips'),
                RoadPanel(
                  child: Column(
                    children: [
                      for (final (i, trip) in mine.indexed)
                        RoadStop(
                          title: trip.title,
                          subtitle: _tripLine(trip),
                          filled: trip.isPaid,
                          last: i == mine.length - 1,
                          onTap: () => _open(TripScreen(code: trip.code, trip: trip)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                const _SectionTitle('Businesses'),
              ],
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
        body:
            'Businesses appear here once KwanPay has reviewed and approved them. '
            'You can still pay any business that gives you a KwanPay code.',
      );
    }
    final categories = {for (final b in all) b.category}.toList()
      ..sort(
        (a, b) => ListedBusiness.categoryLabels.keys
            .toList()
            .indexOf(a)
            .compareTo(ListedBusiness.categoryLabels.keys.toList().indexOf(b)),
      );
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

/// "The Mensahs · 5 Jan 2027 · Deposit due 30.00 USDC".
String _tripLine(Trip trip) => [
  if (trip.mine) ?trip.customer else trip.businessName,
  if (trip.startsOn case final day?) dayLabel(day),
  if (trip.cancelled)
    'Cancelled'
  else if (trip.isPaid)
    'Paid'
  else
    '${trip.duePart!.label} due ${tripMoney(trip.dueAmount!)}',
].join(' · ');

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700, color: context.colorTextPrimary),
      ),
    ),
  );
}

class _BusinessAvatar extends StatelessWidget {
  final ListedBusiness business;
  static const size = 44.0;

  const _BusinessAvatar({required this.business});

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
                          style: AppTextStyles.body.copyWith(
                            fontWeight: FontWeight.w700,
                            color: context.colorTextPrimary,
                          ),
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
        labelStyle: TextStyle(fontWeight: FontWeight.w600, color: selected ? Colors.white : context.colorTextPrimary),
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
      decoration: BoxDecoration(color: context.colorSurface, borderRadius: BorderRadius.circular(AppRadius.large)),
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
      decoration: BoxDecoration(color: context.colorSurface, borderRadius: BorderRadius.circular(AppRadius.large)),
      child: Column(
        children: [
          Icon(icon, size: 30, color: context.colorTextSecondary),
          const SizedBox(height: AppSpacing.sm),
          Text(
            title,
            style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700, color: context.colorTextPrimary),
          ),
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
