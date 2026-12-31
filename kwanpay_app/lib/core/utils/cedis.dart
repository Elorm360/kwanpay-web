// Cedi amounts, for people in Ghana.
//
// KwanPay's money is digital dollars (USDC), so USDC is always the main
// figure. Cedis are a smaller guide under it, with "≈" or "about", because
// the rate changes daily.

/// Dollars to cedis at [cedisPerDollar], or null when there is no rate.
double? dollarsToCedis(double dollars, double? cedisPerDollar) {
  if (cedisPerDollar == null || !cedisPerDollar.isFinite || cedisPerDollar <= 0) {
    return null;
  }
  return dollars * cedisPerDollar;
}

/// "1,234.56", for any amount.
String groupedAmount(double amount) => _grouped(amount);

/// "about GH₵ 119" for sentences: whole cedis read more naturally there.
String? aboutCedis(double dollars, double? cedisPerDollar) {
  final cedis = dollarsToCedis(dollars, cedisPerDollar);
  if (cedis == null) return null;
  return 'about GH₵ ${_grouped(cedis, decimals: 0)}';
}

/// "≈ GH₵ 500", under a dollar amount.
String? roundCedis(double dollars, double? cedisPerDollar) {
  final cedis = dollarsToCedis(dollars, cedisPerDollar);
  return cedis == null ? null : '≈ GH₵ ${_grouped(cedis, decimals: 0)}';
}

String _grouped(double value, {int decimals = 2}) {
  final fixed = value.abs().toStringAsFixed(decimals);
  final parts = fixed.split('.');
  final whole = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  final sign = value < 0 ? '-' : '';
  return decimals == 0 ? '$sign$whole' : '$sign$whole.${parts[1]}';
}
