/// A business the signed-in person owns, as the business portal sees it.
class OwnedBusiness {
  final String id;
  final String name;
  final String status; // pending | approved | rejected | suspended
  final String? reviewNote;
  final String? receivingAddress;
  final String? city;
  final String country;

  /// When it registered: its first possible statement.
  final DateTime? createdAt;

  const OwnedBusiness({
    required this.id,
    required this.name,
    required this.status,
    this.reviewNote,
    this.receivingAddress,
    this.city,
    required this.country,
    this.createdAt,
  });

  bool get isApproved => status == 'approved';
  bool get isPending => status == 'pending';

  /// Approved and its account is ready to receive payments.
  bool get canTakePayments =>
      isApproved && (receivingAddress ?? '').isNotEmpty;

  factory OwnedBusiness.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final value = json[key];
      if (value == null) return null;
      final s = value.toString().trim();
      return s.isEmpty ? null : s;
    }

    final id = text('id');
    if (id == null) throw const FormatException('Business without an id');
    return OwnedBusiness(
      id: id,
      name: text('display_name') ?? 'Your business',
      status: text('status') ?? 'pending',
      reviewNote: text('review_note'),
      receivingAddress: text('stellar_receiving_key'),
      city: text('city'),
      country: text('country') ?? 'GH',
      createdAt: DateTime.tryParse(text('created_at') ?? ''),
    );
  }
}

/// What a request looks like to its business: an open request past its
/// time is expired.
enum RequestState { waiting, paid, cancelled, expired }

extension RequestStateLabel on RequestState {
  String get label => switch (this) {
    RequestState.waiting => 'Waiting',
    RequestState.paid => 'Paid',
    RequestState.cancelled => 'Cancelled',
    RequestState.expired => 'Expired',
  };
}

/// A payment request the business created (one payment code).
class BusinessPaymentRequest {
  final String id;
  final String reference;
  final double amount;
  final String? description;
  final String? bookingReference;
  final String paymentUri;
  final String status; // open | paid | cancelled
  final DateTime expiresAt;
  final String? paidTxHash;
  final DateTime? paidAt;
  final DateTime createdAt;

  const BusinessPaymentRequest({
    required this.id,
    required this.reference,
    required this.amount,
    this.description,
    this.bookingReference,
    required this.paymentUri,
    required this.status,
    required this.expiresAt,
    this.paidTxHash,
    this.paidAt,
    required this.createdAt,
  });

  static const columns =
      'id, reference, amount, description, booking_reference, sep7_uri, status, expires_at, paid_tx_hash, paid_at, created_at';

  RequestState stateAt(DateTime now) {
    if (status == 'paid') return RequestState.paid;
    if (status == 'cancelled') return RequestState.cancelled;
    return expiresAt.isAfter(now) ? RequestState.waiting : RequestState.expired;
  }

  RequestState get state => stateAt(DateTime.now());

  factory BusinessPaymentRequest.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final value = json[key];
      if (value == null) return null;
      final s = value.toString().trim();
      return s.isEmpty ? null : s;
    }

    DateTime? time(String key) {
      final s = text(key);
      return s == null ? null : DateTime.tryParse(s)?.toLocal();
    }

    final id = text('id');
    final reference = text('reference');
    final uri = text('sep7_uri');
    if (id == null || reference == null || uri == null) {
      throw const FormatException('Incomplete payment request');
    }
    final amount = json['amount'];
    return BusinessPaymentRequest(
      id: id,
      reference: reference,
      amount: amount is num ? amount.toDouble() : double.tryParse('$amount') ?? 0,
      description: text('description'),
      bookingReference: text('booking_reference'),
      paymentUri: uri,
      status: text('status') ?? 'open',
      expiresAt: time('expires_at') ?? DateTime.now(),
      paidTxHash: text('paid_tx_hash'),
      paidAt: time('paid_at'),
      createdAt: time('created_at') ?? DateTime.now(),
    );
  }
}

/// Today's totals from the loaded requests, using the device's local day.
class TodaySummary {
  final double received;
  final int paidCount;
  final int waiting;

  const TodaySummary({
    required this.received,
    required this.paidCount,
    required this.waiting,
  });

  factory TodaySummary.from(
    List<BusinessPaymentRequest> requests, {
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    var received = 0.0;
    var paid = 0;
    var waiting = 0;
    for (final r in requests) {
      final state = r.stateAt(at);
      final paidAt = r.paidAt;
      if (state == RequestState.paid &&
          paidAt != null &&
          paidAt.year == at.year &&
          paidAt.month == at.month &&
          paidAt.day == at.day) {
        received += r.amount;
        paid += 1;
      }
      if (state == RequestState.waiting) waiting += 1;
    }
    return TodaySummary(
      received: (received * 100).roundToDouble() / 100,
      paidCount: paid,
      waiting: waiting,
    );
  }
}
