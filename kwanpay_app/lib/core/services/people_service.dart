import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/person.dart';
import 'stellar/recoverable_wallet_service.dart';

enum SendResult {
  sent,

  /// It may still arrive: ask again with the same reference, never a new one.
  checking,
}

/// The server said the payment did not and will not happen.
class SendRefused implements Exception {
  final String message;
  const SendRefused(this.message);

  @override
  String toString() => message;
}

/// Tags, sending to a tag and asking a tag for money.
class PeopleService {
  SupabaseClient get _supabase => Supabase.instance.client;

  Future<String?> myTag() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return null;
    final row = await _supabase.from('wallet_tags').select('tag').eq('user_id', user.id).maybeSingle();
    return row?['tag'] as String?;
  }

  Future<String> setTag(String tag) async =>
      await _supabase.rpc('set_my_tag', params: {'p_tag': tag}) as String;

  Future<Person?> find(String tag) async {
    final rows = await _supabase.rpc('find_tag', params: {'p_tag': tag}) as List;
    return rows.isEmpty ? null : Person.fromJson(Map<String, dynamic>.from(rows.first as Map));
  }

  Future<List<Person>> recent() async {
    final rows = await _supabase.rpc('recent_people') as List;
    return [for (final row in rows) Person.fromJson(Map<String, dynamic>.from(row as Map))];
  }

  Future<List<MoneyRequest>> requests() async {
    final rows = await _supabase.rpc('my_money_requests') as List;
    return [for (final row in rows) MoneyRequest.fromJson(Map<String, dynamic>.from(row as Map))];
  }

  /// Asks someone for money, setting up this person's wallet first if they
  /// don't have one yet, so there is somewhere for it to land.
  Future<void> ask({required String tag, required double amount, String? note}) async {
    await RecoverableWalletService().ready();
    await _supabase.rpc('request_money', params: {'p_tag': tag, 'p_amount': amount, 'p_note': note});
  }

  /// Declines a request made to this user, or cancels one they made.
  Future<void> closeRequest(String id) => _supabase.rpc('close_money_request', params: {'p_id': id});

  /// Sends USDC. Safe to repeat with the same [reference]: it can only ever
  /// pay once. Sets up this person's wallet first if they don't have one
  /// yet. Throws [SendRefused] when it certainly didn't happen.
  Future<SendResult> send({
    required String tag,
    required double amount,
    required String reference,
    String? note,
    String? requestId,
  }) async {
    await RecoverableWalletService().ready();
    try {
      final response = await _supabase.functions.invoke('dfns-wallet', body: {
        'action': 'send-to-tag',
        'tag': tag,
        'amount': amount,
        'reference': reference,
        'note': ?note,
        'requestId': ?requestId,
      });
      final data = response.data;
      if (data is Map && data['status'] == 'sent') return SendResult.sent;
      return SendResult.checking;
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map && details['error'] is String) {
        final message = details['error'] as String;
        if (details['status'] == 'failed') throw SendRefused(message);
        throw Exception(message);
      }
      rethrow;
    }
  }
}

final peopleServiceProvider = Provider<PeopleService>((ref) => PeopleService());

final myTagProvider = FutureProvider.autoDispose<String?>((ref) => ref.watch(peopleServiceProvider).myTag());

final recentPeopleProvider =
    FutureProvider.autoDispose<List<Person>>((ref) => ref.watch(peopleServiceProvider).recent());

final moneyRequestsProvider =
    FutureProvider.autoDispose<List<MoneyRequest>>((ref) => ref.watch(peopleServiceProvider).requests());
