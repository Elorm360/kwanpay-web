import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/people_service.dart';
import '../../../core/services/stellar/payment_request_service.dart';
import '../../../core/utils/destination.dart';
import '../../../core/widgets/road_sheet.dart';
import '../../business/data/business_models.dart';
import '../../business/presentation/new_request_screen.dart';
import '../../pay/presentation/pay_request_screen.dart';
import '../../pay/presentation/qr_scanner_screen.dart';
import '../../people/choose_tag_screen.dart';
import '../../receive/ask_screen.dart';
import '../../receive/receive_screen.dart';
import '../../receive/wallet_address_screen.dart';
import '../../send/presentation/send_screen.dart';
import '../../trips/trip_screen.dart';
import '../presentation/add_funds_screen.dart';

Future<T?> _open<T>(BuildContext context, Widget screen) =>
    Navigator.push<T>(context, MaterialPageRoute(builder: (_) => screen));

/// Every way in. True if one was chosen, once it's finished. An approved
/// [business] can also make a code for a customer.
Future<bool> showReceiveMenu(BuildContext context, WidgetRef ref, {OwnedBusiness? business}) => showRoadOptions(
  context,
  title: 'Receive money',
  message: 'How should it reach you?',
  options: [
    if (business != null && business.canTakePayments)
      RoadOption(
        icon: Icons.storefront_outlined,
        title: 'Ask for payment',
        subtitle: 'A QR code for your customers',
        onTap: () => _open(context, NewRequestScreen(businessName: business.name, showCedis: business.country == 'GH')),
      ),
    RoadOption(
      icon: Icons.qr_code_2_rounded,
      title: 'My tag and QR code',
      subtitle: 'Show it, or share your link',
      onTap: () => _open(context, const ReceiveScreen()),
    ),
    RoadOption(
      icon: Icons.waving_hand_outlined,
      title: 'Request money',
      subtitle: 'Ask someone by their KwanPay tag',
      onTap: () => askForMoney(context, ref),
    ),
    RoadOption(
      icon: Icons.account_balance_wallet_outlined,
      title: 'USDC wallet',
      subtitle: 'From another wallet app',
      onTap: () => _open(context, const WalletAddressScreen()),
    ),
    RoadOption(
      icon: Icons.card_giftcard_rounded,
      title: 'Free test money',
      subtitle: 'To try KwanPay out',
      onTap: () => _open(context, const AddFundsScreen()),
    ),
    const RoadOption(icon: Icons.phone_android_rounded, title: 'Mobile Money', subtitle: 'MTN, Telecel or AirtelTigo'),
    const RoadOption(icon: Icons.account_balance_outlined, title: 'Bank transfer', subtitle: 'From a bank account'),
  ],
);

/// Every way out. True if one was chosen, once it's finished.
Future<bool> showSendMenu(BuildContext context) => showRoadOptions(
  context,
  title: 'Send money',
  message: 'Where is it going?',
  options: [
    RoadOption(
      icon: Icons.qr_code_scanner_rounded,
      title: 'Scan to pay',
      subtitle: 'A person or business QR code',
      onTap: () => scanToPay(context),
    ),
    RoadOption(
      icon: Icons.alternate_email_rounded,
      title: 'KwanPay tag',
      subtitle: 'To anyone on KwanPay',
      onTap: () => _open(context, const SendScreen()),
    ),
    const RoadOption(
      icon: Icons.phone_android_rounded,
      title: 'Mobile Money',
      subtitle: 'They get cedis on their phone',
    ),
    const RoadOption(icon: Icons.account_balance_outlined, title: 'Bank account', subtitle: 'It arrives in their bank'),
    const RoadOption(
      icon: Icons.account_balance_wallet_outlined,
      title: 'USDC wallet',
      subtitle: 'To another wallet app',
    ),
  ],
);

/// They pay to your tag, so you need one first.
Future<void> askForMoney(BuildContext context, WidgetRef ref) async {
  String? tag;
  try {
    tag = await ref.read(myTagProvider.future);
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text("Couldn't load your tag. Try again in a moment.")));
    return;
  }
  if (!context.mounted) return;
  tag ??= await _open<String>(context, const ChooseTagScreen());
  if (tag != null && context.mounted) await _open(context, const AskScreen());
}

/// Opens the right screen for a person's or a business's code.
Future<void> scanToPay(BuildContext context) async {
  final scanned = await _open<String>(
    context,
    const QrScannerScreen(hint: 'Point the camera at a KwanPay QR code', canType: true),
  );
  if (scanned == null || !context.mounted) return;
  if (scanned == QrScannerScreen.typeInstead) {
    await _open(context, const PayRequestScreen());
    return;
  }
  final to = Destination.parse(scanned);
  if (to is TagDestination) {
    await _open(context, SendScreen(tag: to.tag, amount: to.amount));
  } else if (to is TripDestination) {
    await _open(context, TripScreen(code: to.code));
  } else if (paymentRequestKey(scanned) != null) {
    await _open(context, PayRequestScreen(initialCode: scanned));
  } else {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("That isn't a KwanPay code.")));
  }
}
