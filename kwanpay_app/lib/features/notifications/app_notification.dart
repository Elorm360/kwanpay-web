/// One entry under the bell. Written by the database when money moves.
class AppNotification {
  final String id;
  final String kind;
  final String title;
  final String body;

  /// The transaction or payment request it is about.
  final String reference;
  final DateTime createdAt;
  final bool isRead;

  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.reference,
    required this.createdAt,
    required this.isRead,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
    id: json['id'] as String,
    kind: json['kind'] as String? ?? '',
    title: json['title'] as String? ?? '',
    body: json['body'] as String? ?? '',
    reference: json['reference'] as String? ?? '',
    createdAt: DateTime.parse(json['created_at'] as String),
    isRead: json['read_at'] != null,
  );

  /// About the person's business, not their own wallet.
  bool get isForBusiness => kind == 'payment_received' || kind == 'payment_unmatched';

  bool get needsAttention => kind == 'payment_unmatched';
}
