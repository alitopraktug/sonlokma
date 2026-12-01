final _turkishMobile = RegExp(r'^5[0-9]{9}$');
final _otp = RegExp(r'^[0-9]{6}$');

/// Normalizes the national number entered beside the fixed +90 prefix.
String? businessPhone(String input) {
  final digits = input.replaceAll(' ', '');
  return _turkishMobile.hasMatch(digits) ? '+90$digits' : null;
}

bool isBusinessOtp(String input) => _otp.hasMatch(input);
