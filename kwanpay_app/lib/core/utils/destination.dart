import 'trip_link.dart';

/// What someone typed or scanned as the place money should go.
sealed class Destination {
  const Destination();

  /// Works out what [input] is. Null when it isn't anything yet.
  static Destination? parse(String input) {
    final text = input.trim();
    final link = _link(text);
    if (link != null) return link;
    final digits = text.replaceAll(RegExp(r'[\s-]'), '');
    if (RegExp(r'^(\+?233|0)\d{9}$').hasMatch(digits)) return const PhoneDestination();
    if (RegExp(r'^G[A-Z2-7]{55}$').hasMatch(text)) return const WalletDestination();
    final tag = cleanTag(text);
    return tag == null ? null : TagDestination(tag);
  }

  static Destination? _link(String text) {
    final uri = Uri.tryParse(text);
    if (uri == null || uri.scheme != 'https') return null;
    final trip = tripCode(uri);
    if (trip != null) return TripDestination(trip);
    if (uri.host != 'www.kwanpay.app' && uri.host != 'kwanpay.app') return null;
    final parts = uri.pathSegments;
    if (parts.length != 2 || parts.first != 'u') return null;
    final tag = cleanTag(parts.last);
    return tag == null ? null : TagDestination(tag, amount: parseAmount(uri.queryParameters['amount'] ?? ''));
  }
}

class TagDestination extends Destination {
  final String tag;
  final double? amount;
  const TagDestination(this.tag, {this.amount});
}

class TripDestination extends Destination {
  final String code;
  const TripDestination(this.code);
}

class PhoneDestination extends Destination {
  const PhoneDestination();
}

class WalletDestination extends Destination {
  const WalletDestination();
}

/// "@Lily28 " → "lily28", or null if it can't be a KwanPay tag.
String? cleanTag(String input) {
  final tag = input.trim().toLowerCase().replaceFirst(RegExp('^@'), '');
  final ok = RegExp(r'^[a-z][a-z0-9_]{2,19}$').hasMatch(tag) && !tag.contains('__') && !tag.endsWith('_');
  return ok ? tag : null;
}

/// An amount above zero with at most two decimals, or null.
double? parseAmount(String input) {
  final text = input.trim().replaceAll(',', '');
  if (!RegExp(r'^\d{1,7}(\.\d{1,2})?$').hasMatch(text)) return null;
  final amount = double.parse(text);
  return amount > 0 ? amount : null;
}

/// What a personal QR code holds. A normal phone camera opens it as a web
/// page that explains what to do; the app reads the tag straight from it.
String personLink(String tag, {double? amount}) => Uri.https(
  'www.kwanpay.app',
  '/u/$tag',
  amount == null ? null : {'amount': amount.toStringAsFixed(2)},
).toString();

/// "2.50 USDC".
String usdc(double amount) => '${amount.toStringAsFixed(2)} USDC';
