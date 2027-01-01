import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/providers/cedi_rate_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/cedis.dart';
import '../../core/utils/day_label.dart';
import '../../core/utils/money_error.dart';
import '../../core/utils/trip_link.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/road.dart';
import '../../core/widgets/road_card.dart';
import '../../core/widgets/road_sheet.dart';
import '../pay/presentation/pay_request_screen.dart';
import 'data/trip.dart';
import 'data/trip_service.dart';

String tripMoney(double amount) => '${groupedAmount(amount)} USDC';

/// One trip: what's in it, what's paid, and the one thing to do next. The
/// business shares it; anyone else pays it.
class TripScreen extends ConsumerStatefulWidget {
  final String code;

  /// Shown at once if it's already known.
  final Trip? trip;

  const TripScreen({super.key, required this.code, this.trip});

  @override
  ConsumerState<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends ConsumerState<TripScreen> {
  late final _service = ref.read(tripServiceProvider);
  late Trip? _trip = widget.trip;
  bool _missing = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final trip = await _service.open(widget.code);
      if (!mounted) return;
      setState(() {
        _trip = trip;
        _missing = trip == null;
        _error = null;
      });
      ref.invalidate(myTripsProvider);
    } catch (error) {
      if (mounted) setState(() => _error = moneyErrorMessage(error));
    }
  }

  Future<void> _do(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = moneyErrorMessage(error));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pay() => _do(() async {
    final code = await _service.paymentCode(widget.code);
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PayRequestScreen(initialCode: code)));
    if (mounted) await _load();
  });

  Future<void> _share(Trip trip) => SharePlus.instance.share(
    ShareParams(text: '${trip.title} with ${trip.businessName}. See it and pay here: ${tripLink(trip.code)}'),
  );

  void _showCode(Trip trip) => showRoadSheet<void>(
    context,
    title: 'Scan to open the trip',
    message: 'Any phone camera works.',
    children: (_) => [
      Center(
        child: QrImageView(data: tripLink(trip.code), size: 240, semanticsLabel: 'Trip QR code'),
      ),
    ],
  );

  Future<void> _cancel(Trip trip) async {
    final paid = trip.paidAmount;
    final yes = await confirmSheet(
      context,
      title: 'Cancel this trip?',
      message: paid > 0
          ? 'The link stops working. You have been paid ${tripMoney(paid)}, and it is up to you to return it.'
          : 'The link stops taking payments. You can\'t undo this.',
      yes: 'Cancel the trip',
      no: 'Keep it',
      danger: true,
    );
    if (yes != true || !mounted) return;
    await _do(() async {
      final changed = await _service.cancel(trip.code);
      ref.invalidate(myTripsProvider);
      if (mounted) setState(() => _trip = changed);
    });
  }

  @override
  Widget build(BuildContext context) {
    final trip = _trip;
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(
        title: const Text('Trip'),
        actions: [
          if (trip != null && trip.mine && !trip.cancelled)
            PopupMenuButton<void>(
              tooltip: 'More',
              enabled: !_busy,
              itemBuilder: (_) => [PopupMenuItem(onTap: () => _cancel(trip), child: const Text('Cancel trip'))],
            ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.xxl),
            children: trip == null ? _waiting() : _details(trip),
          ),
        ),
      ),
    );
  }

  List<Widget> _waiting() => [
    const SizedBox(height: 80),
    if (_missing) ...[
      Text("We couldn't find that trip", style: AppTextStyles.title, textAlign: TextAlign.center),
      const SizedBox(height: AppSpacing.sm),
      const Text(
        'Check the link, or ask the business to send it again.',
        style: AppTextStyles.body,
        textAlign: TextAlign.center,
      ),
    ] else if (_error != null) ...[
      Text(_error!, style: AppTextStyles.body, textAlign: TextAlign.center),
      TextButton(onPressed: _load, child: const Text('Try again')),
    ] else
      const Center(child: CircularProgressIndicator()),
  ];

  List<Widget> _details(Trip trip) {
    final rate = ref.watch(cediRateProvider).valueOrNull;
    return [
      _TripCard(trip: trip, cedis: roundCedis(trip.total, rate)),
      const SizedBox(height: AppSpacing.md),
      RoadPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Heading("What's included"),
            for (final item in trip.items) _ItemRow(item),
            if (trip.note != null) ...[
              const Divider(height: AppSpacing.lg),
              Text(trip.note!, style: AppTextStyles.body.copyWith(height: 1.45)),
            ],
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      RoadPanel(
        child: Column(
          children: [
            for (final (i, (part, amount)) in trip.parts.indexed)
              RoadStop(
                title: part.label,
                subtitle: switch (trip.paid[part]) {
                  final day? => 'Paid ${dayLabel(day)}',
                  null when trip.cancelled => 'Not paid',
                  null when part == trip.duePart && trip.mine => 'Waiting for payment',
                  null when part == trip.duePart => part == TripPart.deposit ? 'Due now, to book' : 'Due now',
                  null => 'After the deposit',
                },
                filled: trip.paid.containsKey(part),
                last: i == trip.parts.length - 1,
                trailing: Text(tripMoney(amount), style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600)),
              ),
          ],
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: AppSpacing.md),
        Text(_error!, style: AppTextStyles.body.copyWith(color: AppColors.error)),
      ],
      const SizedBox(height: AppSpacing.lg),
      ...trip.mine ? _forBusiness(trip) : _forTraveler(trip),
    ];
  }

  List<Widget> _forBusiness(Trip trip) => [
    if (trip.cancelled)
      _Note(
        trip.paidAmount > 0
            ? 'You cancelled this trip. You were paid ${tripMoney(trip.paidAmount)}, which is yours to return.'
            : 'You cancelled this trip.',
      )
    else if (trip.isPaid)
      const _Note('Paid in full.')
    else ...[
      PrimaryButton(text: 'Share link', onPressed: () => _share(trip)),
      const SizedBox(height: AppSpacing.sm),
      TextButton(
        onPressed: () => _showCode(trip),
        style: TextButton.styleFrom(minimumSize: const Size.fromHeight(52), foregroundColor: AppColors.textPrimary),
        child: const Text('Show QR code'),
      ),
    ],
  ];

  List<Widget> _forTraveler(Trip trip) => [
    if (trip.cancelled)
      _Note(
        trip.paidAmount > 0
            ? '${trip.businessName} cancelled this trip. Ask them to return the ${tripMoney(trip.paidAmount)} that was paid.'
            : '${trip.businessName} cancelled this trip.',
      )
    else if (trip.isPaid)
      const _Note('Paid in full. Enjoy your trip!')
    else if (!trip.businessActive)
      const _Note('This business is not taking payments right now.')
    else ...[
      IgnorePointer(
        ignoring: _busy,
        child: Opacity(
          opacity: _busy ? 0.6 : 1,
          child: PrimaryButton(
            text:
                'Pay ${trip.duePart == TripPart.full ? '' : '${trip.duePart!.label.toLowerCase()} · '}${tripMoney(trip.dueAmount!)}',
            onPressed: _pay,
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      _Note('Test money for now. It goes straight to ${trip.businessName}, so ask them about changes or refunds.'),
    ],
  ];
}

class _TripCard extends StatelessWidget {
  final Trip trip;
  final String? cedis;
  const _TripCard({required this.trip, required this.cedis});

  @override
  Widget build(BuildContext context) {
    final who = trip.mine ? trip.customer : trip.businessName;
    final under = [
      ?who,
      if (!trip.mine && trip.businessPlace.isNotEmpty) trip.businessPlace,
      if (trip.startsOn case final day?) dayLabel(day),
    ].join(' · ');
    return RoadCard(
      pulse: trip.paid.length,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(trip.title, style: AppTextStyles.title.copyWith(color: Colors.white)),
          if (under.isNotEmpty) Text(under, style: AppTextStyles.caption.copyWith(color: Colors.white70)),
          const SizedBox(height: AppSpacing.md),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(tripMoney(trip.total), style: AppTextStyles.headline.copyWith(color: Colors.white)),
          ),
          if (cedis != null) Text(cedis!, style: AppTextStyles.body.copyWith(color: Colors.white70)),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Text(text, style: AppTextStyles.caption),
  );
}

class _ItemRow extends StatelessWidget {
  final TripItem item;
  const _ItemRow(this.item);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Icon(item.kind.icon, size: 21, color: AppColors.accentInk, semanticLabel: item.kind.label),
        const SizedBox(width: 12),
        Expanded(child: Text(item.title, style: AppTextStyles.body)),
        const SizedBox(width: AppSpacing.sm),
        Text(groupedAmount(item.amount), style: AppTextStyles.body),
      ],
    ),
  );
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: AppTextStyles.body.copyWith(color: AppColors.textSecondary, height: 1.4),
  );
}
