import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/models/profile_model.dart';
import 'package:kwanpay_app/features/onboarding/setup/after_sign_in.dart';
import 'package:kwanpay_app/features/onboarding/setup/phone_rules.dart';

ProfileModel _profile({String country = '', String phone = ''}) => ProfileModel(
      id: 'u1',
      fullName: 'Ama Mensah',
      email: 'ama@example.com',
      phone: phone,
      country: country,
      avatarUrl: '',
      walletAddress: '',
    );

void main() {
  group('e164Phone', () {
    test('drops the national 0 and adds the dial code', () {
      expect(e164Phone('233', '024 555 1234'), '+233245551234');
    });

    test('accepts a number typed without the 0', () {
      expect(e164Phone('233', '245551234'), '+233245551234');
    });

    test('accepts a pasted international number with spaces and dashes', () {
      expect(e164Phone('233', '+233 24-555-1234'), '+233245551234');
      expect(e164Phone('44', '0044 7700 900123'), '+447700900123');
    });

    test('refuses a pasted number from another country', () {
      expect(e164Phone('233', '+234 803 123 4567'), isNull);
    });

    test('keeps Italy\'s leading 0', () {
      expect(e164Phone('39', '06 1234 5678'), '+390612345678');
    });

    test('refuses numbers too short or too long', () {
      expect(e164Phone('233', '1234'), isNull);
      expect(e164Phone('233', '1234567890123456'), isNull);
      expect(e164Phone('233', ''), isNull);
    });
  });

  group('needsSetup', () {
    test('true while country or phone is missing', () {
      expect(needsSetup(_profile()), isTrue);
      expect(needsSetup(_profile(country: 'Ghana')), isTrue);
      expect(needsSetup(_profile(phone: '+233245551234')), isTrue);
    });

    test('false once both are saved', () {
      expect(needsSetup(_profile(country: 'Ghana', phone: '+233245551234')), isFalse);
    });
  });
}
