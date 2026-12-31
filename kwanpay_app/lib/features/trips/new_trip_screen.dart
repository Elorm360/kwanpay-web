import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/cedi_rate_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/cedis.dart';
import '../../core/utils/day_label.dart';
import '../../core/utils/destination.dart' show parseAmount;
import '../../core/utils/money_error.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/road_card.dart';
import '../../core/widgets/road_sheet.dart';
import '../people/big_field.dart';
import 'data/trip.dart';
import 'data/trip_service.dart';
import 'trip_screen.dart';

const _money = TextInputType.numberWithOptions(decimal: true);

/// A business puts a trip together: a name, what's in it, and how much to
/// take now. Then it has a link to share.
class NewTripScreen extends ConsumerStatefulWidget {
  /// Businesses in Ghana also see the total in cedis.
  final bool showCedis;
  const NewTripScreen({super.key, this.showCedis = false});

  @override
  ConsumerState<NewTripScreen> createState() => _NewTripScreenState();
}

class _NewTripScreenState extends ConsumerState<NewTripScreen> {
  final _title = TextEditingController();
  final _customer = TextEditingController();
  final _note = TextEditingController();
  final _items = <TripItem>[];
  int _percent = 30;
  DateTime? _day;
  bool _creating = false;
  String? _error;

  double get _total => _items.fold(0, (cents, item) => cents + (item.amount * 100).round()) / 100;

  @override
  void dispose() {
    _title.dispose();
    _customer.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _edit([int? index]) async {
    final old = index == null ? null : _items[index];
    final result = await showRoadSheet<_ItemResult>(
      context,
      title: old == null ? 'Add to the trip' : 'Change it',
      children: (_) => [_ItemForm(old)],
    );
    if (result == null || !mounted) return;
    setState(() {
      _error = null;
      if (index == null) {
        _items.add(result.item!);
      } else if (result.item == null) {
        _items.removeAt(index);
      } else {
        _items[index] = result.item!;
      }
    });
  }

  Future<void> _pickDay() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final day = await showDatePicker(
      context: context,
      initialDate: _day ?? today,
      firstDate: today,
      lastDate: DateTime(today.year + 2, today.month, today.day),
    );
    if (day != null && mounted) setState(() => _day = day);
  }

  Future<void> _create() async {
    final problem = _title.text.trim().length < 2
        ? 'Give the trip a name.'
        : _items.isEmpty
        ? 'Add at least one thing to the trip.'
        : null;
    if (problem != null) return setState(() => _error = problem);
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final trip = await ref
          .read(tripServiceProvider)
          .create(
            title: _title.text,
            items: _items,
            deposit: depositOf(_total, _percent),
            startsOn: _day,
            customer: _customer.text,
            note: _note.text,
          );
      if (!mounted) return;
      ref.invalidate(myTripsProvider);
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => TripScreen(code: trip.code, trip: trip),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _creating = false;
          _error = moneyErrorMessage(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _total;
    final deposit = depositOf(total, _percent);
    final cedis = widget.showCedis ? roundCedis(total, ref.watch(cediRateProvider).valueOrNull) : null;
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(title: const Text('New trip')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.xxl),
          children: [
            BigField(label: 'Trip name', hint: 'Cape Coast day trip', controller: _title, maxLength: 80),
            const SizedBox(height: AppSpacing.lg),
            RoadPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, item) in _items.indexed)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(item.kind.icon, color: AppColors.accentInk),
                      title: Text(item.title, style: AppTextStyles.body),
                      trailing: Text(groupedAmount(item.amount), style: AppTextStyles.body),
                      onTap: () => _edit(i),
                    ),
                  if (_items.length < 12)
                    TextButton.icon(
                      onPressed: _edit,
                      icon: const Icon(Icons.add_rounded),
                      label: Text(_items.isEmpty ? "Add what's included" : 'Add something else'),
                    ),
                  if (_items.isNotEmpty) ...[
                    const Divider(height: AppSpacing.lg),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Expanded(child: Text('Total', style: AppTextStyles.body)),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(tripMoney(total), style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700)),
                            if (cedis != null) Text(cedis, style: AppTextStyles.caption),
                          ],
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Deposit to book', style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final percent in const [0, 20, 30, 50])
                  ChoiceChip(
                    label: Text(percent == 0 ? 'None' : '$percent%'),
                    selected: _percent == percent,
                    onSelected: (_) => setState(() => _percent = percent),
                  ),
              ],
            ),
            if (total > 0) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                deposit == 0
                    ? 'They pay ${tripMoney(total)} in one go.'
                    : 'They pay ${tripMoney(deposit)} now and ${tripMoney((total * 100 - deposit * 100).round() / 100)} later.',
                style: AppTextStyles.caption,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            RoadPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('If you like', style: AppTextStyles.caption),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_day == null ? 'Choose a date' : dayLabel(_day!), style: AppTextStyles.body),
                    trailing: _day == null
                        ? const Icon(Icons.calendar_today_outlined, size: 20)
                        : IconButton(
                            tooltip: 'Remove the date',
                            onPressed: () => setState(() => _day = null),
                            icon: const Icon(Icons.close_rounded, size: 20),
                          ),
                    onTap: _pickDay,
                  ),
                  BigField(
                    label: 'Who is it for?',
                    help: 'Only you see this.',
                    controller: _customer,
                    small: true,
                    maxLength: 80,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  BigField(
                    label: 'Note for them',
                    hint: 'Pick-up at 7am, bring water',
                    controller: _note,
                    small: true,
                    maxLength: 500,
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(_error!, style: AppTextStyles.body.copyWith(color: AppColors.error)),
            ],
            const SizedBox(height: AppSpacing.lg),
            IgnorePointer(
              ignoring: _creating,
              child: Opacity(
                opacity: _creating ? 0.6 : 1,
                child: PrimaryButton(text: _creating ? 'Creating…' : 'Create trip', onPressed: _create),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the form gave back. A null [item] means remove it.
class _ItemResult {
  final TripItem? item;
  const _ItemResult(this.item);
}

class _ItemForm extends StatefulWidget {
  final TripItem? old;
  const _ItemForm(this.old);

  @override
  State<_ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends State<_ItemForm> {
  late var _kind = widget.old?.kind ?? TripItemKind.tour;
  late final _what = TextEditingController(text: widget.old?.title);
  late final _price = TextEditingController(text: widget.old?.amount.toStringAsFixed(2));
  String? _whatError;
  String? _priceError;

  @override
  void dispose() {
    _what.dispose();
    _price.dispose();
    super.dispose();
  }

  void _done() {
    final what = _what.text.trim();
    final price = parseAmount(_price.text);
    setState(() {
      _whatError = what.isEmpty ? 'Say what it is.' : null;
      _priceError = price == null ? 'Enter a price, like 25.00.' : null;
    });
    if (what.isNotEmpty && price != null) Navigator.pop(context, _ItemResult(TripItem(_kind, what, price)));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        children: [
          for (final kind in TripItemKind.values)
            ChoiceChip(
              avatar: Icon(kind.icon, size: 18),
              showCheckmark: false,
              label: Text(kind.label),
              selected: _kind == kind,
              onSelected: (_) => setState(() => _kind = kind),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      BigField(
        label: 'What is it?',
        hint: switch (_kind) {
          TripItemKind.tour => 'Castle tour for 2',
          TripItemKind.stay => '2 nights, double room',
          TripItemKind.driver => 'Driver for the day',
          TripItemKind.meals => 'Lunch by the beach',
          TripItemKind.other => 'Park tickets',
        },
        controller: _what,
        error: _whatError,
        small: true,
        maxLength: 80,
      ),
      const SizedBox(height: AppSpacing.sm),
      BigField(
        label: 'Price',
        hint: '0.00',
        suffix: 'USDC',
        controller: _price,
        error: _priceError,
        keyboardType: _money,
        onSubmitted: (_) => _done(),
      ),
      const SizedBox(height: AppSpacing.lg),
      PrimaryButton(text: widget.old == null ? 'Add' : 'Save', onPressed: _done),
      if (widget.old != null)
        TextButton(onPressed: () => Navigator.pop(context, const _ItemResult(null)), child: const Text('Remove it')),
    ],
  );
}
