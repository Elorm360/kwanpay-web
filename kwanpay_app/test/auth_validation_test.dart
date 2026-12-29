import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/services/auth_service.dart';

void main() {
  group('passwordProblem', () {
    test('rejects short passwords', () {
      expect(AuthService.passwordProblem('abc123'), isNotNull);
    });

    test('asks for what the server asks for, and says what is missing', () {
      expect(AuthService.passwordProblem('travel2026'), contains('a capital letter; a symbol'));
      expect(AuthService.passwordProblem('TRAVEL2026!'), contains('a small letter'));
      expect(AuthService.passwordProblem('Traveling!'), contains('a number'));
      // The server doesn't count these as symbols.
      expect(AuthService.passwordProblem('Travel 2026£'), contains('a symbol'));
    });

    test('accepts a sound password, with any symbol the server counts', () {
      const symbols = r'''!@#$%^&*()_+-=[]{};'\:"|<>?,./`~''';
      expect(symbols.length, 32);
      for (final symbol in symbols.split('')) {
        expect(AuthService.passwordProblem('Travel2026$symbol'), isNull, reason: symbol);
      }
    });
  });

  group('looksLikeEmail', () {
    test('accepts normal addresses', () {
      expect(AuthService.looksLikeEmail('ama@example.com'), isTrue);
    });

    test('rejects malformed addresses', () {
      expect(AuthService.looksLikeEmail('ama@example'), isFalse);
      expect(AuthService.looksLikeEmail('ama example.com'), isFalse);
    });
  });

  group('suggestEmailFix', () {
    test('catches common domain typos', () {
      expect(AuthService.suggestEmailFix('ama@gmaol.com'), 'ama@gmail.com');
      expect(AuthService.suggestEmailFix('ama@Yaho.com'), 'ama@yahoo.com');
    });

    test('leaves correct domains alone', () {
      expect(AuthService.suggestEmailFix('ama@gmail.com'), isNull);
      expect(AuthService.suggestEmailFix('ama@kwanpay.app'), isNull);
    });
  });
}
