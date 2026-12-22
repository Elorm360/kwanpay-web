import 'package:supabase_flutter/supabase_flutter.dart';

import 'business_models.dart';

/// The business portal's backend calls, the same ones the website portal
/// uses: row-level security limits every read to the signed-in owner.
class BusinessService {
  final _supabase = Supabase.instance.client;

  /// The business this person owns, or null if they haven't registered one.
  Future<OwnedBusiness?> myBusiness() async {
    final row = await _supabase
        .from('businesses')
        .select(
          'id, display_name, status, review_note, stellar_receiving_key, receiving_key_source, city, country, created_at',
        )
        .maybeSingle();
    return row == null ? null : OwnedBusiness.fromJson(row);
  }

  /// After approval: KwanPay opens the account that receives payments.
  /// Safe to repeat.
  Future<void> openReceivingAccount() async {
    final data = await _invoke(
      {'action': 'ensure-business-wallet'},
      "We couldn't get your account ready. Try again in a moment.",
    );
    if (data['address'] == null) {
      throw Exception("We couldn't get your account ready. Try again in a moment.");
    }
  }

  /// The latest payment requests, newest first.
  Future<List<BusinessPaymentRequest>> requests({int limit = 50}) async {
    final rows = await _supabase
        .from('payment_requests')
        .select(BusinessPaymentRequest.columns)
        .order('created_at', ascending: false)
        .limit(limit);
    return (rows as List)
        .whereType<Map>()
        .map((r) => BusinessPaymentRequest.fromJson(Map<String, dynamic>.from(r)))
        .toList();
  }

  /// One request, fresh from the server.
  Future<BusinessPaymentRequest> request(String id) async {
    final row = await _supabase
        .from('payment_requests')
        .select(BusinessPaymentRequest.columns)
        .eq('id', id)
        .single();
    return BusinessPaymentRequest.fromJson(row);
  }

  /// Creates a payment code for [amount] US dollars.
  Future<BusinessPaymentRequest> create({
    required double amount,
    String? description,
    String? bookingReference,
    int validForMinutes = 30,
  }) async {
    final data = await _supabase.rpc(
      'create_payment_request',
      params: {
        'p_amount': amount,
        'p_description': _orNull(description),
        'p_booking_reference': _orNull(bookingReference),
        'p_expires_in_minutes': validForMinutes,
      },
    );
    return BusinessPaymentRequest.fromJson(_row(data));
  }

  Future<BusinessPaymentRequest> cancel(String requestId) async {
    final data = await _supabase.rpc(
      'cancel_payment_request',
      params: {'p_request_id': requestId},
    );
    return BusinessPaymentRequest.fromJson(_row(data));
  }

  /// Asks KwanPay to look for a payment to [reference] (from any wallet)
  /// and mark it paid once verified. The caller reloads the request.
  /// Returns how many payments arrived after the code was cancelled or had
  /// expired: money in the business's account that matches no open code.
  Future<int> checkForPayment(String reference) async {
    final data = await _invoke(
      {'action': 'check-request', 'reference': reference},
      "We couldn't check for the payment.",
    );
    final unmatched = data['unmatched'];
    return unmatched is List ? unmatched.length : 0;
  }

  static String? _orNull(String? s) {
    final t = s?.trim() ?? '';
    return t.isEmpty ? null : t;
  }

  static Map<String, dynamic> _row(dynamic data) {
    if (data is List && data.isNotEmpty && data.first is Map) {
      return Map<String, dynamic>.from(data.first as Map);
    }
    if (data is Map) return Map<String, dynamic>.from(data);
    throw Exception('We couldn\'t complete that. Try again.');
  }

  Future<Map<String, dynamic>> _invoke(
    Map<String, dynamic> body,
    String fallback,
  ) async {
    try {
      final response = await _supabase.functions.invoke('dfns-wallet', body: body);
      final data = response.data;
      if (data is Map && data['error'] != null) {
        throw Exception(data['error'].toString());
      }
      return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map && details['error'] != null) {
        throw Exception(details['error'].toString());
      }
      throw Exception(fallback);
    }
  }
}
