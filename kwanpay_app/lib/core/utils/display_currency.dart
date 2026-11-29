/// The currency code people see. Digital dollars (USDC) are shown as USD,
/// as on the website; every other code is shown as is.
String displayCurrency(String code) {
  final upper = code.trim().toUpperCase();
  return upper == 'USDC' ? 'USD' : upper;
}

/// "USD 5.00": the code first, two decimals.
String displayAmount(num amount, String code) =>
    '${displayCurrency(code)} ${amount.toStringAsFixed(2)}';
