import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'trip.dart';

/// Trips live in the database, which adds up the total and works out what is
/// due. Paying one is an ordinary payment request (PayRequestScreen).
class TripService {
  SupabaseClient get _supabase => Supabase.instance.client;

  /// Trips this person sells or has opened, newest first.
  Future<List<Trip>> mine() async {
    final rows = await _supabase.rpc('my_trips') as List;
    return [for (final row in rows) _trip(row)!];
  }

  /// The trip behind a link, or null if there isn't one.
  Future<Trip?> open(String code) async => _trip(await _supabase.rpc('open_trip', params: {'p_code': code}));

  Future<Trip> create({
    required String title,
    required List<TripItem> items,
    double deposit = 0,
    DateTime? startsOn,
    String customer = '',
    String note = '',
  }) async => _trip(
    await _supabase.rpc(
      'create_trip',
      params: {
        'p_title': title,
        'p_items': [for (final item in items) item.toJson()],
        'p_deposit': deposit,
        'p_starts_on': startsOn?.toIso8601String().substring(0, 10),
        'p_customer': customer,
        'p_note': note,
      },
    ),
  )!;

  Future<Trip> cancel(String code) async => _trip(await _supabase.rpc('cancel_trip', params: {'p_code': code}))!;

  /// The payment code for whatever is due now.
  Future<String> paymentCode(String code) async =>
      await _supabase.rpc('trip_payment_code', params: {'p_code': code}) as String;

  static Trip? _trip(Object? row) => row == null ? null : Trip.fromJson(Map<String, dynamic>.from(row as Map));
}

final tripServiceProvider = Provider<TripService>((ref) => TripService());

final myTripsProvider = FutureProvider.autoDispose<List<Trip>>((ref) => ref.watch(tripServiceProvider).mine());
