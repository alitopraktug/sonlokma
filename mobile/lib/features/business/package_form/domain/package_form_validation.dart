abstract final class PackageFormValidation {
  // Prisma Int maps to PostgreSQL's signed 32-bit integer.
  static const _maxInt = 2147483647;
  static final _lira = RegExp(r'^([0-9]+)(?:[,.]([0-9]{1,2}))?$');
  static final _digits = RegExp(r'^[0-9]+$');
  static const _turkeyOffset = Duration(hours: 3);

  static int? parseKurus(String value) {
    final match = _lira.firstMatch(value.trim());
    if (match == null) return null;
    final whole = int.tryParse(match[1]!);
    if (whole == null || whole > _maxInt ~/ 100) return null;
    final fraction = int.parse((match[2] ?? '').padRight(2, '0'));
    final kurus = whole * 100 + fraction;
    return kurus <= _maxInt ? kurus : null;
  }

  static String? salePriceError(String value, String original) {
    final saleKurus = parseKurus(value);
    if (saleKurus == null || saleKurus <= 0) {
      return 'Satış fiyatı 0 TL’den büyük olmalı.';
    }
    final originalKurus = parseKurus(original);
    if (originalKurus != null && saleKurus >= originalKurus) {
      return 'Satış fiyatı normal fiyattan düşük olmalı.';
    }
    return null;
  }

  static int? parseQuantity(String value) {
    final text = value.trim();
    if (!_digits.hasMatch(text)) return null;
    final quantity = int.tryParse(text);
    return quantity != null && quantity >= 1 && quantity <= _maxInt
        ? quantity
        : null;
  }

  static DateTime turkeyToday() {
    final turkeyNow = DateTime.now().toUtc().add(_turkeyOffset);
    return DateTime(turkeyNow.year, turkeyNow.month, turkeyNow.day);
  }

  static DateTime pickupUtc(DateTime date, int hour, int minute) =>
      DateTime.utc(
        date.year,
        date.month,
        date.day,
        hour,
        minute,
      ).subtract(_turkeyOffset);

  static bool isPickupWindowValid(DateTime start, DateTime end) =>
      end.isAfter(start);

  static bool isPickupEndFuture(DateTime end, DateTime now) => end.isAfter(now);

  static String? photoUrlError(String value) {
    final text = value.trim();
    if (text.isEmpty) return null;
    final uri = Uri.tryParse(text);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty ||
        RegExp(r'\s').hasMatch(text)) {
      return 'Geçerli bir HTTP veya HTTPS görsel bağlantısı gir.';
    }
    return null;
  }
}
