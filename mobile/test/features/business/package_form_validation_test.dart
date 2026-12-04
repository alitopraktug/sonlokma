import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/features/business/package_form/domain/package_form_validation.dart';

void main() {
  test('pickup must end strictly after now', () {
    final start = DateTime.utc(2026, 12, 3, 15);
    final now = DateTime.utc(2026, 12, 3, 16);
    expect(PackageFormValidation.isPickupEndFuture(now, now), isFalse);
    expect(PackageFormValidation.isPickupEndFuture(start, now), isFalse);
    expect(
      PackageFormValidation.isPickupEndFuture(
        now.add(const Duration(minutes: 1)),
        now,
      ),
      isTrue,
    );
  });

  test('sale price must be positive and use valid kuruş precision', () {
    for (final invalid in ['0', '0,00', '-1', '1,001', 'abc']) {
      expect(PackageFormValidation.salePriceError(invalid, '10'), isNotNull);
    }
    expect(PackageFormValidation.salePriceError('0,01', '10'), isNull);
  });

  test('parses lira as integer kuruş without rounding', () {
    expect(PackageFormValidation.parseKurus('89,90'), 8990);
    expect(PackageFormValidation.parseKurus(' 89.9 '), 8990);
    expect(PackageFormValidation.parseKurus('250'), 25000);
    expect(PackageFormValidation.parseKurus('0'), 0);
    expect(PackageFormValidation.parseKurus('21474836,47'), 2147483647);
    for (final value in ['', '-1', '1,001', '8e1', '21474836,48']) {
      expect(PackageFormValidation.parseKurus(value), isNull, reason: value);
    }
  });

  test('requires a real discount', () {
    expect(PackageFormValidation.salePriceError('89,90', '250'), isNull);
    expect(PackageFormValidation.salePriceError('250', '250'), isNotNull);
    expect(PackageFormValidation.salePriceError('251', '250'), isNotNull);
  });

  test('stock must be a positive integer within the database range', () {
    expect(PackageFormValidation.parseQuantity('3'), 3);
    for (final value in ['', '-1', '0', '1,5', '1e2', '2147483648']) {
      expect(PackageFormValidation.parseQuantity(value), isNull, reason: value);
    }
  });

  test('converts Turkey wall-clock times to UTC across a date boundary', () {
    final date = DateTime(2026, 12, 3);
    final start = PackageFormValidation.pickupUtc(date, 1, 30);
    final end = PackageFormValidation.pickupUtc(date, 4, 0);
    expect(start.toIso8601String(), '2026-12-02T22:30:00.000Z');
    expect(end.toIso8601String(), '2026-12-03T01:00:00.000Z');
    expect(PackageFormValidation.isPickupWindowValid(start, end), isTrue);
    expect(PackageFormValidation.isPickupWindowValid(end, start), isFalse);
    expect(PackageFormValidation.isPickupWindowValid(start, start), isFalse);
  });

  test('optional image accepts only an absolute HTTP or HTTPS URL', () {
    expect(PackageFormValidation.photoUrlError(''), isNull);
    expect(
      PackageFormValidation.photoUrlError('https://example.com/photo.jpg'),
      isNull,
    );
    for (final value in [
      'photo.jpg',
      'https://',
      'file:///photo.jpg',
      'https://example.com/a b',
    ]) {
      expect(
        PackageFormValidation.photoUrlError(value),
        isNotNull,
        reason: value,
      );
    }
  });
}
