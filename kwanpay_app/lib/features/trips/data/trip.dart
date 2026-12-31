import 'package:flutter/material.dart';

/// What a trip can include. The names are the database's.
enum TripItemKind {
  tour('Tour', Icons.map_outlined),
  stay('Stay', Icons.bed_outlined),
  driver('Driver', Icons.directions_car_outlined),
  meals('Meals', Icons.restaurant_outlined),
  other('Other', Icons.local_activity_outlined);

  final String label;
  final IconData icon;
  const TripItemKind(this.label, this.icon);

  static TripItemKind parse(Object? name) => values.where((k) => k.name == name).firstOrNull ?? other;
}

class TripItem {
  final TripItemKind kind;
  final String title;
  final double amount;
  const TripItem(this.kind, this.title, this.amount);

  Map<String, dynamic> toJson() => {'kind': kind.name, 'title': title, 'amount': amount};
}

/// The deposit, the balance, or everything at once.
enum TripPart {
  deposit('Deposit'),
  balance('Balance'),
  full('Payment');

  final String label;
  const TripPart(this.label);

  static TripPart? parse(Object? name) => values.where((p) => p.name == name).firstOrNull;
}

/// Something a business sells to one customer or group. Whoever has its link
/// can see it and pay it.
class Trip {
  final String code;
  final String title;

  /// Who it is for. Only the business sees this.
  final String? customer;
  final String? note;
  final DateTime? startsOn;
  final List<TripItem> items;
  final double total;
  final double deposit;

  /// When each part was paid.
  final Map<TripPart, DateTime> paid;

  /// What to pay next. Null when it's all paid or the trip is cancelled.
  final TripPart? duePart;
  final double? dueAmount;
  final bool cancelled;
  final String businessName;
  final String businessPlace;
  final bool businessActive;

  /// This person's business is selling it.
  final bool mine;

  const Trip({
    required this.code,
    required this.title,
    this.customer,
    this.note,
    this.startsOn,
    required this.items,
    required this.total,
    this.deposit = 0,
    this.paid = const {},
    this.duePart,
    this.dueAmount,
    this.cancelled = false,
    required this.businessName,
    this.businessPlace = '',
    this.businessActive = true,
    this.mine = false,
  });

  factory Trip.fromJson(Map<String, dynamic> json) {
    double number(Object? value) => double.tryParse('$value') ?? 0;
    return Trip(
      code: json['code'] as String,
      title: json['title'] as String,
      customer: json['customer'] as String?,
      note: json['note'] as String?,
      startsOn: DateTime.tryParse('${json['starts_on']}'),
      items: [
        for (final item in json['items'] as List)
          TripItem(TripItemKind.parse(item['kind']), item['title'] as String, number(item['amount'])),
      ],
      total: number(json['total']),
      deposit: number(json['deposit']),
      paid: {
        for (final payment in json['payments'] as List)
          ?TripPart.parse(payment['part']): DateTime.tryParse('${payment['paid_at']}')?.toLocal() ?? DateTime.now(),
      },
      duePart: TripPart.parse(json['due_part']),
      dueAmount: json['due_amount'] == null ? null : number(json['due_amount']),
      cancelled: json['cancelled'] == true,
      businessName: json['business_name'] as String? ?? 'Business',
      businessPlace: json['business_city'] as String? ?? '',
      businessActive: json['business_active'] == true,
      mine: json['mine'] == true,
    );
  }

  bool get isPaid => !cancelled && duePart == null;

  /// The payments it takes, in order.
  List<(TripPart, double)> get parts => deposit > 0
      ? [(TripPart.deposit, deposit), (TripPart.balance, (total * 100 - deposit * 100).roundToDouble() / 100)]
      : [(TripPart.full, total)];

  double get paidAmount => [
    for (final (part, amount) in parts)
      if (paid.containsKey(part)) amount,
  ].fold(0, (sum, amount) => sum + amount);
}

/// [percent] of [total] to the cent, or 0 if that leaves nothing for later.
double depositOf(double total, int percent) {
  final deposit = (total * percent).roundToDouble() / 100;
  return deposit < total ? deposit : 0;
}
