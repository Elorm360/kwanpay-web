import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/person.dart';
import '../../../core/providers/cedi_rate_provider.dart';
import '../../../core/providers/test_dollars_provider.dart';
import '../../../core/providers/wallet_dashboard_provider.dart';
import '../../../core/services/people_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/cedis.dart';
import '../../../core/utils/destination.dart';
import '../../../core/utils/money_error.dart';
import '../../../core/utils/transaction_reference.dart';
import '../../../core/widgets/road.dart';
import '../../people/done_screen.dart';

/// Check who and how much, then slide the coin to send.
class ConfirmSendScreen extends ConsumerStatefulWidget {
  final Person person;
  final double amount;
  final String? note;

  /// The request this answers, if any.
  final String? requestId;

  /// How long to wait between checks while a payment is being confirmed.
  final Duration checkEvery;

  const ConfirmSendScreen({
    super.key,
    required this.person,
    required this.amount,
    this.note,
    this.requestId,
    this.checkEvery = const Duration(seconds: 5),
  });

  @override
  ConsumerState<ConfirmSendScreen> createState() => _ConfirmSendScreenState();
}

class _ConfirmSendScreenState extends ConsumerState<ConfirmSendScreen> {
  // One payment, one reference. It changes only when the server says the
  // payment certainly didn't happen, so trying again can never pay twice.
  String _reference = newTransactionReference();
  bool _busy = false;
  String? _error;

  Future<void> _send() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      var result = SendResult.checking;
      for (var tries = 0; tries < 6; tries++) {
        if (tries > 0) await Future<void>.delayed(widget.checkEvery);
        if (!mounted) return;
        result = await ref.read(peopleServiceProvider).send(
          tag: widget.person.tag,
          amount: widget.amount,
          reference: _reference,
          note: widget.note,
          requestId: widget.requestId,
        );
        if (result == SendResult.sent) break;
      }
      if (mounted) _finish(result);
    } on SendRefused catch (refusal) {
      _reference = newTransactionReference();
      _stop(plainMessage(refusal.message));
    } catch (error) {
      _stop(moneyErrorMessage(error));
    }
  }

  void _stop(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = message;
    });
  }

  void _finish(SendResult result) {
    ref.invalidate(testDollarsProvider);
    ref.invalidate(moneyRequestsProvider);
    ref.invalidate(recentPeopleProvider);
    ref.read(walletDashboardProvider.notifier).refresh();
    final sent = result == SendResult.sent;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => DoneScreen(
          title: sent ? 'It arrived' : 'On its way',
          message: sent
              ? '${widget.person.name} has your ${usdc(widget.amount)}.'
              : "We're still confirming your ${usdc(widget.amount)} to ${widget.person.name}. "
                    "Activity will show when it arrives. Don't send it again.",
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cedis = aboutCedis(widget.amount, ref.watch(cediRateProvider).valueOrNull);
    final soft = AppTextStyles.body.copyWith(color: Colors.white70);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: AppColors.primary,
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          // The theme's title is dark, for light bars.
          title: const Text('Check and send', style: TextStyle(color: Colors.white)),
        ),
        body: SafeArea(
          child: ListView(
            // The road takes the drag; the page itself scrolls around it.
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.lg),
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.amount.toStringAsFixed(2),
                  style: AppTextStyles.headline.copyWith(color: Colors.white, fontSize: 60, letterSpacing: -2),
                ),
              ),
              Text(
                ['USDC', ?cedis].join(' · '),
                textAlign: TextAlign.center,
                style: soft,
              ),
              if (widget.note != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text('“${widget.note}”', textAlign: TextAlign.center, style: soft),
                ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                widget.person.name,
                textAlign: TextAlign.end,
                style: AppTextStyles.title.copyWith(color: Colors.white),
              ),
              Text(widget.person.handle, textAlign: TextAlign.end, style: soft),
              RoadSlider(label: 'Send ${usdc(widget.amount)}', busy: _busy, onSend: _send),
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error ??
                      (_busy
                          ? 'Sending. Keep this open for a moment.'
                          : "Slide the coin to the ring. Check the name first: money you send can't be taken back."),
                  textAlign: TextAlign.center,
                  style: soft.copyWith(color: _error == null ? Colors.white70 : const Color(0xFFFFB4A9)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
