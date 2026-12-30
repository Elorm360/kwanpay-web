
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/transaction_model.dart';
import '../utils/transaction_reference.dart';

class TransactionService {
  final _supabase = Supabase.instance.client;

  User? get currentUser => _supabase.auth.currentUser;

  Future<List<TransactionModel>> getTransactions() async {
    final user = currentUser;
    if (user == null) return [];
    final data = await _supabase
        .from('transactions')
        .select()
        .eq('wallet_id', user.id)
        .order('created_at', ascending: false);
    return (data as List).map((e) => TransactionModel.fromJson(e)).toList();
  }

  /// Latest pending GHS top-up from any payment gateway, so the Add Funds
  /// screen can resume (or explain) an unfinished payment.
  Future<TransactionModel?> getPendingTopUp() async {
    final user = currentUser;
    if (user == null) throw Exception('No authenticated user.');
    final data = await _supabase
        .from('transactions')
        .select()
        .eq('wallet_id', user.id)
        .eq('type', 'Top Up')
        .eq('status', 'Pending')
        .eq('currency', 'GHS')
        .order('created_at', ascending: false)
        .limit(1);
    if (data.isEmpty) return null;
    return TransactionModel.fromJson(Map<String, dynamic>.from(data.first as Map));
  }

  Future<void> refreshFxRates() async {
    final user = currentUser;
    if (user == null) throw Exception('No authenticated user.');
    final response = await _supabase.functions.invoke('refresh-fx-rates');
    final data = response.data;
    if (data is Map && data['error'] != null) throw Exception(data['error'].toString());
  }

  String generateTransactionReference() => newTransactionReference();
}
