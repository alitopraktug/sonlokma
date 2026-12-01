final _turkishMobile = RegExp(r'^(?:\+90|0)?(5[0-9]{9})$');
final _phoneSeparators = RegExp(r'[\s-]');
final _otp = RegExp(r'^[0-9]{6}$');

/// Accepts Turkish mobile numbers in national or +90 form and returns E.164.
String? businessPhone(String input) {
  final compact = input.replaceAll(_phoneSeparators, '');
  final nationalNumber = _turkishMobile.firstMatch(compact)?.group(1);
  return nationalNumber == null ? null : '+90$nationalNumber';
}

bool isBusinessOtp(String input) => _otp.hasMatch(input);
