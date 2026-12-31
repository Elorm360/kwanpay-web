import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_links.dart';
import '../../../core/providers/cedi_rate_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/cedis.dart';
import '../../../core/utils/money_error.dart';
import '../../../core/widgets/primary_button.dart';
import '../../notifications/notification_bell.dart';
import '../../statements/statement_screen.dart';
import '../../statements/statement_service.dart';
import '../data/business_models.dart';
import '../data/business_provider.dart';
import 'new_request_screen.dart';
import 'request_code_screen.dart';
import '../../../core/widgets/road_card.dart';

/// The business side of the app: what an owner sees, from "in review" to
/// taking payments. Registration and approval stay on the website.
class BusinessHomeScreen extends ConsumerStatefulWidget {
  /// Set when this is the owner's Home tab: the switch to their own wallet.
  final Widget? sides;

  /// For someone who picked "business" by mistake.
  final VoidCallback? onNotABusiness;

  const BusinessHomeScreen({super.key, this.sides, this.onNotABusiness});

  @override
  ConsumerState<BusinessHomeScreen> createState() => _BusinessHomeScreenState();
}

class _BusinessHomeScreenState extends ConsumerState<BusinessHomeScreen> {
  late final _service = ref.read(businessServiceProvider);

  OwnedBusiness? _business;
  List<BusinessPaymentRequest> _requests = const [];
  bool _loading = true;
  bool _settingUp = false;
  String? _error;
  RequestState? _filter; // null = all

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      var business = await _service.myBusiness();
      // First visit after approval: open the receiving account.
      if (business != null && business.isApproved && !business.canTakePayments) {
        if (mounted) setState(() => _settingUp = true);
        await _service.openReceivingAccount();
        business = await _service.myBusiness();
      }
      final requests = business != null && business.canTakePayments
          ? await _service.requests()
          : const <BusinessPaymentRequest>[];
      if (!mounted) return;
      setState(() {
        _business = business;
        _requests = requests;
      });
    } catch (error) {
      if (mounted) setState(() => _error = moneyErrorMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _settingUp = false;
        });
      }
    }
  }

  Future<void> _newRequest() async {
    final business = _business;
    if (business == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NewRequestScreen(businessName: business.name, inCedis: business.country == 'GH'),
      ),
    );
    await _load();
  }

  void _statements(OwnedBusiness business) {
    final service = StatementService();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StatementScreen(
          since: business.createdAt ?? DateTime.now(),
          load: (month) => service.forBusiness(business, month),
        ),
      ),
    );
  }

  Future<void> _open(BusinessPaymentRequest request) async {
    final business = _business;
    if (business == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            RequestCodeScreen(request: request, businessName: business.name, inCedis: business.country == 'GH'),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final business = _business;
    final sides = widget.sides;
    // As the Home tab it stays open, so look again whenever Home does.
    ref.listen(myBusinessProvider, (before, next) {
      if ((before?.hasValue ?? false) && !next.isLoading && !_loading) _load();
    });
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: sides != null
          ? null
          : AppBar(backgroundColor: AppColors.surface, elevation: 0, title: Text(business?.name ?? 'Your business')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            20,
            sides == null ? AppSpacing.md : MediaQuery.paddingOf(context).top + AppSpacing.sm,
            20,
            AppSpacing.xxl,
          ),
          children: [
            if (sides != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      business?.name ?? 'Your business',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.title.copyWith(fontSize: 22),
                    ),
                  ),
                  const NotificationBell(),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              sides,
              const SizedBox(height: AppSpacing.md),
            ],
            if (_loading && business == null)
              _Message(
                icon: Icons.storefront_outlined,
                title: _settingUp ? "You're approved!" : 'Loading your business…',
                body: _settingUp ? 'Getting your account ready to receive payments. This takes a few seconds.' : null,
                busy: true,
              )
            else if (_error != null && business == null)
              _Message(
                icon: Icons.cloud_off_rounded,
                title: "Couldn't load your business",
                body: _error,
                action: OutlinedButton(onPressed: _load, child: const Text('Try again')),
              )
            else if (business == null)
              _NotRegistered(onNotABusiness: widget.onNotABusiness)
            else if (business.isPending)
              _InReview(onCheck: _load, checking: _loading)
            else if (business.status == 'rejected')
              _Message(
                icon: Icons.block_rounded,
                title: "Your application wasn't approved",
                body: business.reviewNote ?? 'Contact KwanPay for details.',
                action: OutlinedButton(
                  onPressed: () => AppLinks.open(AppLinks.contact),
                  child: const Text('Contact us'),
                ),
              )
            else if (business.status == 'suspended')
              _Message(
                icon: Icons.pause_circle_outline_rounded,
                title: 'Payments are paused for your business',
                body: business.reviewNote ?? 'Contact KwanPay to restore payments.',
                action: OutlinedButton(
                  onPressed: () => AppLinks.open(AppLinks.contact),
                  child: const Text('Contact us'),
                ),
              )
            else if (!business.canTakePayments)
              _Message(
                icon: Icons.hourglass_top_rounded,
                title: 'Your account is almost ready',
                body: _error ?? "We couldn't finish setting up your account. Pull down or try again.",
                action: OutlinedButton(onPressed: _load, child: const Text('Try again')),
              )
            else
              ..._dashboard(business),
          ],
        ),
      ),
    );
  }

  List<Widget> _dashboard(OwnedBusiness business) {
    final rate = business.country == 'GH' ? ref.watch(cediRateProvider).valueOrNull : null;
    final today = TodaySummary.from(_requests);
    final visible = _filter == null ? _requests : _requests.where((r) => r.state == _filter).toList();
    return [
      _TodayCard(summary: today, rate: rate),
      const SizedBox(height: AppSpacing.lg),
      PrimaryButton(text: 'Ask for payment', onPressed: _newRequest),
      const SizedBox(height: AppSpacing.xl),
      Row(
        children: [
          Expanded(child: Text('Payments', style: AppTextStyles.title)),
          TextButton.icon(
            onPressed: () => _statements(business),
            icon: const Icon(Icons.description_outlined, size: 18),
            label: const Text('Statements'),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.sm),
      if (_requests.length > 5)
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final f in const [null, RequestState.paid, RequestState.waiting])
              ChoiceChip(
                label: Text(f == null ? 'All' : f.label),
                selected: _filter == f,
                onSelected: (_) => setState(() => _filter = f),
              ),
          ],
        ),
      const SizedBox(height: AppSpacing.md),
      if (visible.isEmpty)
        _Message(
          icon: Icons.inbox_outlined,
          title: _requests.isEmpty ? 'No payments yet' : 'Nothing here',
          body: _requests.isEmpty ? 'Tap Ask for payment to get your first one.' : 'No payments match this filter.',
        )
      else
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.large),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              for (var i = 0; i < visible.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: AppSpacing.md, endIndent: AppSpacing.md),
                _RequestRow(request: visible[i], rate: rate, onTap: () => _open(visible[i])),
              ],
            ],
          ),
        ),
      const SizedBox(height: AppSpacing.lg),
      Text(
        "You're using test money, which has no real value. Payments arrive as digital dollars (USDC); cedis are at today's rate.",
        style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
      ),
    ];
  }
}

class _TodayCard extends StatelessWidget {
  final TodaySummary summary;
  final double? rate;

  const _TodayCard({required this.summary, this.rate});

  @override
  Widget build(BuildContext context) {
    final cedis = roundCedis(summary.received, rate);
    final usdc = '${groupedAmount(summary.received)} USDC';
    return RoadCard(
      pulse: summary.received,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Received today', style: AppTextStyles.body.copyWith(color: Colors.white70)),
                const CardPill('Test money'),
              ],
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              summary.received == 0 && cedis != null ? 'GH₵ 0' : cedis ?? usdc,
              style: AppTextStyles.headline.copyWith(color: Colors.white, fontSize: 44, letterSpacing: -1.2),
            ),
          ),
          if (cedis != null) Text(usdc, style: AppTextStyles.body.copyWith(color: Colors.white70)),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.xl,
            runSpacing: AppSpacing.sm,
            children: [
              _Figure(label: 'Payments today', value: '${summary.paidCount}'),
              _Figure(label: 'Waiting to be paid', value: '${summary.waiting}'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  final String label;
  final String value;

  const _Figure({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: AppTextStyles.title.copyWith(color: Colors.white)),
        Text(label, style: AppTextStyles.caption.copyWith(color: Colors.white70)),
      ],
    );
  }
}

class _RequestRow extends StatelessWidget {
  final BusinessPaymentRequest request;
  final double? rate;
  final VoidCallback onTap;

  const _RequestRow({required this.request, this.rate, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final state = request.state;
    final (bg, fg) = switch (state) {
      RequestState.paid => (AppColors.success.withValues(alpha: 0.1), AppColors.success),
      RequestState.waiting => (AppColors.accent.withValues(alpha: 0.15), AppColors.accentInk),
      _ => (AppColors.border, AppColors.textSecondary),
    };
    final when = request.createdAt;
    final date =
        '${when.day.toString().padLeft(2, '0')}/${when.month.toString().padLeft(2, '0')} ${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    roundCedis(request.amount, rate) ?? '${request.amount.toStringAsFixed(2)} USDC',
                    style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      ?request.description,
                      if (request.bookingReference != null) 'Booking ${request.bookingReference}',
                      date,
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.pill)),
              child: Text(
                state.label,
                style: AppTextStyles.caption.copyWith(color: fg, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Not a business yet: what it is, and sign-up on the website.
class _NotRegistered extends StatelessWidget {
  final VoidCallback? onNotABusiness;
  const _NotRegistered({this.onNotABusiness});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Take payments with KwanPay', style: AppTextStyles.headline),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Run a tour, stay, transport or restaurant? Show a payment code on your phone, and see it marked Paid within seconds.',
          style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.lg),
        for (final point in const [
          (Icons.qr_code_2_rounded, 'Show a payment code for any amount'),
          (Icons.verified_rounded, 'Paid shows only once it has really gone through'),
          (Icons.receipt_long_rounded, 'Every payment matched to its booking'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              children: [
                Icon(point.$1, color: AppColors.accent, size: 20),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(point.$2, style: AppTextStyles.body)),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.lg),
        PrimaryButton(text: 'Register your business', onPressed: () => AppLinks.open(AppLinks.businessSignUp)),
        const SizedBox(height: AppSpacing.sm),
        Text(
          "Sign up takes a few minutes on our website, with the same email. We check every business before it can take payments; once you're approved, come back here.",
          style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary),
        ),
        if (onNotABusiness != null)
          Center(
            child: TextButton(onPressed: onNotABusiness, child: const Text("I don't run a business")),
          ),
      ],
    );
  }
}

/// Registered, waiting for KwanPay's check.
class _InReview extends StatelessWidget {
  final VoidCallback onCheck;
  final bool checking;

  const _InReview({required this.onCheck, required this.checking});

  @override
  Widget build(BuildContext context) {
    const steps = [
      ('Business registered', 'We have your details.', 'done'),
      (
        "We're checking your business",
        'KwanPay reviews every business before it can take payments, so travelers can trust the name they see.',
        'current',
      ),
      ('Start taking payments', 'Show your first payment code.', 'next'),
    ];
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.large),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("You're almost ready", style: AppTextStyles.title),
          const SizedBox(height: AppSpacing.md),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: switch (steps[i].$3) {
                      'done' => AppColors.success,
                      'current' => AppColors.accent.withValues(alpha: 0.2),
                      _ => AppColors.paper,
                    },
                    child: switch (steps[i].$3) {
                      'done' => const Icon(Icons.check, size: 16, color: Colors.white),
                      'current' => const Icon(Icons.schedule, size: 16, color: AppColors.accentInk),
                      _ => Text('${i + 1}', style: AppTextStyles.caption),
                    },
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          steps[i].$1,
                          style: AppTextStyles.body.copyWith(
                            fontWeight: FontWeight.w700,
                            color: steps[i].$3 == 'next' ? AppColors.textSecondary : AppColors.textPrimary,
                          ),
                        ),
                        Text(steps[i].$2, style: AppTextStyles.caption.copyWith(color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          OutlinedButton(onPressed: checking ? null : onCheck, child: Text(checking ? 'Checking…' : 'Check again')),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;
  final bool busy;

  const _Message({required this.icon, required this.title, this.body, this.action, this.busy = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.large),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          if (busy)
            const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5))
          else
            Icon(icon, size: 40, color: AppColors.textSecondary),
          const SizedBox(height: AppSpacing.md),
          Text(title, style: AppTextStyles.title, textAlign: TextAlign.center),
          if (body != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              body!,
              style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
          if (action != null) ...[const SizedBox(height: AppSpacing.md), action!],
        ],
      ),
    );
  }
}
