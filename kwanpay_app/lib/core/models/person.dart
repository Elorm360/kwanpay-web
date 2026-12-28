/// Another KwanPay user, as found by their tag.
class Person {
  final String tag;
  final String name;

  /// False until they've set up a wallet that can hold money.
  final bool canReceive;

  const Person({required this.tag, required this.name, this.canReceive = true});

  String get handle => '@$tag';

  factory Person.fromJson(Map<String, dynamic> json) => Person(
    tag: json['tag'] as String? ?? '',
    name: json['full_name'] as String? ?? 'KwanPay user',
    canReceive: json['can_receive'] as bool? ?? true,
  );
}

/// One person asking another for money.
class MoneyRequest {
  final String id;

  /// True when someone is asking this user, false when this user asked.
  final bool incoming;
  final Person person;
  final double amount;
  final String? note;

  /// open, paid, declined, cancelled or expired.
  final String status;
  final DateTime createdAt;

  const MoneyRequest({
    required this.id,
    required this.incoming,
    required this.person,
    required this.amount,
    required this.status,
    required this.createdAt,
    this.note,
  });

  bool get isOpen => status == 'open';

  factory MoneyRequest.fromJson(Map<String, dynamic> json) => MoneyRequest(
    id: json['id'] as String,
    incoming: json['incoming'] as bool? ?? false,
    person: Person.fromJson(json),
    amount: double.tryParse(json['amount'].toString()) ?? 0,
    note: json['note'] as String?,
    status: json['status'] as String? ?? '',
    createdAt: DateTime.parse(json['created_at'] as String),
  );
}
