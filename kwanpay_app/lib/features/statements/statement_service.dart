import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/transaction_model.dart';
import '../business/data/business_models.dart';
import 'statement.dart';

/// Reads what goes on a statement. Row-level security limits every read to
/// the signed-in person's own records.
class StatementService {
  final _supabase = Supabase.instance.client;

  // The database returns at most this many rows at a time.
  static const _page = 1000;

  /// When the signed-in person joined: their first possible statement.
  DateTime get joined =>
      DateTime.tryParse(_supabase.auth.currentUser?.createdAt ?? '') ??
      DateTime.now();

  Future<Statement> forPerson(String owner, StatementMonth month) async {
    final user = _supabase.auth.currentUser;
    if (user == null) throw Exception('No authenticated user.');
    final rows = await _all(
      (from, to) => _supabase
          .from('transactions')
          .select()
          .eq('wallet_id', user.id)
          .eq('status', 'Completed')
          .gte('created_at', month.start.toIso8601String())
          .lt('created_at', month.end.toIso8601String())
          .order('created_at', ascending: true)
          .order('id', ascending: true)
          .range(from, to),
    );
    return Statement.forPerson(
      owner: owner,
      month: month,
      transactions: rows.map(TransactionModel.fromJson).toList(),
    );
  }

  Future<Statement> forBusiness(
    OwnedBusiness business,
    StatementMonth month,
  ) async {
    final from = month.start.toIso8601String();
    final to = month.end.toIso8601String();
    final (paid, unmatched) = await (
      _all(
        (a, b) => _supabase
            .from('payment_requests')
            .select(
              'reference, amount, description, booking_reference, paid_at, paid_tx_hash',
            )
            .eq('business_id', business.id)
            .eq('status', 'paid')
            .gte('paid_at', from)
            .lt('paid_at', to)
            .order('paid_at', ascending: true)
            .order('id', ascending: true)
            .range(a, b),
      ),
      _all(
        (a, b) => _supabase
            .from('unmatched_payments')
            .select(
              'amount, reason, received_at, refunded_at, tx_hash, payment_requests(reference)',
            )
            .eq('business_id', business.id)
            .gte('received_at', from)
            .lt('received_at', to)
            .order('received_at', ascending: true)
            .order('id', ascending: true)
            .range(a, b),
      ),
    ).wait;
    return Statement.forBusiness(
      owner: business.name,
      month: month,
      paid: paid,
      unmatched: unmatched,
    );
  }

  /// Every page of a query: a statement must never be missing payments.
  Future<List<Map<String, dynamic>>> _all(
    Future<List<Map<String, dynamic>>> Function(int from, int to) page,
  ) async {
    final rows = <Map<String, dynamic>>[];
    while (true) {
      final next = await page(rows.length, rows.length + _page - 1);
      rows.addAll(next);
      if (next.length < _page) return rows;
    }
  }
}
