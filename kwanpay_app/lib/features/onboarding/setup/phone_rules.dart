/// Turns what someone typed into an international (E.164) phone number for
/// the chosen country's dial code, or null if it can't be a real number.
///
/// Accepts spaces, dashes and brackets, a leading national 0 (024 555 1234
/// in Ghana) and a number pasted with its own +code. Italy keeps its 0.
String? e164Phone(String dialCode, String input) {
  final code = dialCode.replaceAll(RegExp(r'\D'), '');
  if (code.isEmpty) return null;
  final trimmed = input.trim();
  var digits = trimmed.replaceAll(RegExp(r'\D'), '');
  if (trimmed.startsWith('+') || trimmed.startsWith('00')) {
    if (trimmed.startsWith('00')) digits = digits.substring(2);
    if (!digits.startsWith(code)) return null;
    digits = digits.substring(code.length);
  }
  if (digits.startsWith('0') && code != '39') digits = digits.substring(1);
  if (digits.length < 6) return null;
  final full = '$code$digits';
  if (full.length > 15) return null;
  return '+$full';
}
