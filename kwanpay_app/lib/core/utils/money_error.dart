import 'package:supabase_flutter/supabase_flutter.dart';

/// Turns an error from a money action into a sentence for the user.
///
/// The wallet functions in the database raise their own plain-language
/// messages (limits, balance, bad amounts) with the default `P0001` code, so
/// those are shown as they are. Anything else is a fault the user cannot act
/// on, and gets a calm generic line instead of a stack of technical text.
String moneyErrorMessage(Object error) {
  if (error is PostgrestException) {
    if (error.code == 'P0001' && error.message.trim().isNotEmpty) {
      return error.message.trim();
    }
    return "We couldn't complete that. Check your connection and try again.";
  }
  if (error is AuthException) {
    return 'Your session has ended. Sign in again to continue.';
  }
  final text = error.toString().replaceFirst('Exception: ', '').trim();
  if (text.isEmpty) return "We couldn't complete that. Try again.";
  return plainMessage(text);
}

/// Server messages about the wallet that people can act on, in plain words.
const _plainWallet = {
  'open your recoverable wallet on stellar first':
      'Your wallet is being set up. Try again in a moment.',
  'create your recoverable wallet first':
      'Your wallet is being set up. Try again in a moment.',
  'your wallet is not on stellar':
      'Your wallet is being set up. Try again in a moment.',
  'your wallet has no stellar address yet':
      'Your wallet is still being set up. Try again in a moment.',
  'dfns has not assigned an address yet':
      'Your wallet is still being set up. Try again in a moment.',
};

/// Words that only make sense to engineers. A message containing one is
/// replaced with a calm line, since the user can't act on it.
final _technical = RegExp(
  r'stellar|horizon|dfns|xlm|trustline|memo|testnet|sep-?7|provider|json|http|exception|null',
  caseSensitive: false,
);

/// [text] as a sentence a user can read: known wallet messages are
/// rewritten, technical ones replaced, and everything else kept.
String plainMessage(String text) {
  final key = text.trim().replaceAll(RegExp(r'[.!]+$'), '').toLowerCase();
  final known = _plainWallet[key];
  if (known != null) return known;
  if (_technical.hasMatch(text)) {
    return "Something went wrong on our side. Check Activity before you try again.";
  }
  return text;
}

/// True when [error] is a KYC limit refusal, so a screen can offer
/// the way to raise the limit next to the message.
bool isLimitError(Object error) =>
    error is PostgrestException && (error.hint ?? '').startsWith('kyc_limit_');
