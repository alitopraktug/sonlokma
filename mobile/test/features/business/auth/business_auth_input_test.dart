import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/features/business/presentation/auth/business_auth_input.dart';

void main() {
  test('converts the Turkish mobile field to E.164', () {
    for (final input in [
      '5321234567',
      '532 123 45 67',
      '05321234567',
      ' 0532 123-45-67 ',
      '+905321234567',
      '+90 532-123-45-67',
    ]) {
      expect(businessPhone(input), '+905321234567', reason: input);
    }
  });

  test('rejects malformed and non-Turkish mobile numbers', () {
    expect(businessPhone('532123456'), isNull);
    expect(businessPhone('4321234567'), isNull);
    expect(businessPhone('+90 0532 123 45 67'), isNull);
    expect(businessPhone('+44 532 123 45 67'), isNull);
    expect(businessPhone('0532 123 45 67 ext 1'), isNull);
    expect(businessPhone('0532x1234567'), isNull);
  });

  test('accepts exactly six digits and preserves leading zeros', () {
    expect(isBusinessOtp('012345'), isTrue);
    expect(isBusinessOtp('12345'), isFalse);
    expect(isBusinessOtp('12a456'), isFalse);
    expect(isBusinessOtp('1234567'), isFalse);
  });
}
