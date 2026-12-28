import 'dart:math';

/// A new, unguessable KwanPay payment reference: KWP-TXN-….
String newTransactionReference() {
  final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36).toUpperCase();
  // 2^32 written out: in a browser, 1 << 32 is 0.
  final nonce = Random.secure().nextInt(0x100000000).toRadixString(36).toUpperCase();
  return 'KWP-TXN-$timestamp-$nonce';
}
