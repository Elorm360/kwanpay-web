import 'package:supabase_flutter/supabase_flutter.dart';

/// What a traveler sees after scanning a business's KwanPay QR code.
class PaymentRequest {
  final String reference;
  final String businessName;
  final String? businessCity;
  final String businessCountry;
  final bool businessActive;
  final double amount;
  final String assetCode;
  final String? description;
  final String? bookingReference;

  /// open, paid, cancelled or expired.
  final String status;
  final DateTime? expiresAt;

  const PaymentRequest({
    required this.reference,
    required this.businessName,
    required this.businessCity,
    required this.businessCountry,
    required this.businessActive,
    required this.amount,
    required this.assetCode,
    required this.description,
    required this.bookingReference,
    required this.status,
    required this.expiresAt,
  });

  bool get canPay => status == 'open' && businessActive;

  factory PaymentRequest.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final value = json[key];
      return value is String && value.isNotEmpty ? value : null;
    }

    final reference = text('reference');
    if (reference == null) {
      throw const FormatException('Payment request has no reference.');
    }
    final expires = text('expires_at');
    return PaymentRequest(
      reference: reference,
      businessName: text('business_name') ?? 'Business',
      businessCity: text('business_city'),
      businessCountry: text('business_country') ?? '',
      businessActive: json['business_active'] == true,
      amount: double.tryParse('${json['amount']}') ?? 0,
      assetCode: text('asset_code') ?? 'USDC',
      description: text('description'),
      bookingReference: text('booking_reference'),
      status: text('status') ?? 'open',
      expiresAt: expires == null ? null : DateTime.tryParse(expires),
    );
  }
}

/// Reads what a traveler scanned or typed: a SEP-7 payment URI from a
/// KwanPay QR code (looked up by its memo), or a request code such as
/// KWP-REQ-0123456789ABCDEF. Returns null when it is neither.
String? paymentRequestKey(String scanned) {
  final value = scanned.trim();
  final code = RegExp(
    r'^KWP-REQ-[A-F0-9]{16}$',
  ).firstMatch(value.toUpperCase().replaceAll(RegExp(r'\s'), ''));
  if (code != null) return code.group(0);

  if (!value.toLowerCase().startsWith('web+stellar:pay')) return null;
  final query = value.indexOf('?');
  if (query < 0) return null;
  // SEP-7 values are URL-encoded; the memo is base64 and may hold + / =.
  final params = Uri.splitQueryString(value.substring(query + 1));
  if ((params['memo_type'] ?? '').toUpperCase() != 'MEMO_HASH') return null;
  final memo = params['memo'];
  if (memo == null || memo.isEmpty) return null;
  return memo;
}

class PaymentRequestService {
  final _supabase = Supabase.instance.client;

  /// The request behind a scanned QR or typed code.
  Future<PaymentRequest> lookUp(String key) async {
    final data = await _supabase.rpc(
      'get_payment_request_for_payer',
      params: {'p_memo_or_reference': key},
    );
    if (data is Map) {
      return PaymentRequest.fromJson(Map<String, dynamic>.from(data));
    }
    throw Exception('Payment request not found.');
  }

  /// Pays [reference] from the user's recoverable wallet. The server takes
  /// the amount and business account from the request, checks the payment
  /// on Stellar and marks the request paid. Returns the Stellar hash.
  Future<String> pay(String reference) async {
    try {
      final response = await _supabase.functions.invoke(
        'dfns-wallet',
        body: {'action': 'pay-request', 'reference': reference},
      );
      final data = response.data;
      if (data is Map && data['txHash'] is String && data['error'] == null) {
        return data['txHash'] as String;
      }
      if (data is Map && data['error'] != null) {
        throw Exception(data['error'].toString());
      }
      throw Exception('Could not complete the payment. Try again.');
    } on FunctionException catch (error) {
      final details = error.details;
      // A retry after a lost answer: the server says this person's payment
      // already went through (or was sent and is being confirmed). That's a
      // success, not an error. Someone else's payment never counts here.
      final hash = paidByThisUser(details);
      if (hash != null) return hash;
      if (details is Map && details['error'] != null) {
        throw Exception(details['error'].toString());
      }
      throw Exception('Could not complete the payment. Try again.');
    }
  }
}

/// The transaction hash when a pay-request error response says the payment
/// is this user's own (paid earlier, or sent and still confirming).
String? paidByThisUser(Object? details) {
  if (details is! Map) return null;
  final hash = details['txHash'];
  if (hash is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) return null;
  return details['paidByYou'] == true || details['sent'] == true ? hash : null;
}
