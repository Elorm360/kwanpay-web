import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Cedis per US dollar from today's rates (fx_rates, refreshed daily), or
/// null if it can't be read. Screens then show dollars alone.
final cediRateProvider = FutureProvider<double?>((ref) async {
  try {
    final row = await Supabase.instance.client
        .from('fx_rates')
        .select('rate')
        .eq('base_currency', 'USD')
        .eq('quote_currency', 'GHS')
        .maybeSingle();
    final rate = double.tryParse(row?['rate']?.toString() ?? '');
    return rate != null && rate > 0 ? rate : null;
  } catch (_) {
    return null;
  }
});
