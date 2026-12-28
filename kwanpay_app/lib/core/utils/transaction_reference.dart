import 'dart:math';

/// A new, unguessable KwanPay payment reference: KWP-TXN-….
String newTransactionReference() {
  final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36).toUpperCase();
  final nonce = Random.secure().nextInt(1 << 32).toRadixString(36).toUpperCase();
  return 'KWP-TXN-$timestamp-$nonce';
}
