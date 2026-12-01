/// Telefon ve kod girdisi yardımcıları (müşteri ve işletme girişi ortak).
abstract final class PhoneInput {
  static final _mobile = RegExp(r'^5[0-9]{9}$');
  static final _otp = RegExp(r'^[0-9]{6}$');

  /// "0532 123 45 67", "532-123-4567", "+90 532…" → "+905321234567". Geçersizse null.
  static String? toE164(String input) {
    var digits = input.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 12 && digits.startsWith('90')) digits = digits.substring(2);
    if (digits.length == 11 && digits.startsWith('0')) digits = digits.substring(1);
    return _mobile.hasMatch(digits) ? '+90$digits' : null;
  }

  /// "+905321234567" → "+90 ••• ••• 45 67".
  static String mask(String e164) =>
      e164.length < 4 ? e164 : '+90 ••• ••• ${e164.substring(e164.length - 4, e164.length - 2)} ${e164.substring(e164.length - 2)}';

  static bool isOtp(String input) => _otp.hasMatch(input);

  static String? validatePhone(String? v) =>
      toE164(v ?? '') == null ? 'Geçerli bir cep telefonu gir (ör. 532 123 45 67)' : null;

  static String? validateName(String? v) =>
      (v == null || v.trim().length < 2) ? 'Adını gir' : null;
}
