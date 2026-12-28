/// The currency code people see: " usdc " → "USDC".
String displayCurrency(String code) => code.trim().toUpperCase();

/// "USDC 5.00": the code first, two decimals.
String displayAmount(num amount, String code) =>
    '${displayCurrency(code)} ${amount.toStringAsFixed(2)}';
