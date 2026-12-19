import '../../../core/network/api_client.dart';
import '../package_form/domain/package_form_validation.dart';
import '../package_form/domain/package_options.dart';

/// Snapshot returned by the authenticated owner list, not the public catalog.
class ManagedPackage {
  ManagedPackage(Map<String, dynamic> row)
    : id = row['id'] as String,
      title = row['title'] as String,
      category = PackageCategory.values.firstWhere(
        (c) => c.code == row['category'],
      ),
      price = row['price'] as int,
      original = row['originalPrice'] as int,
      quantity = row['quantity'] as int,
      available = row['available'] as int,
      start = DateTime.parse(row['pickupStart'] as String).toUtc(),
      end = DateTime.parse(row['pickupEnd'] as String).toUtc(),
      expired = row['status'] == 'EXPIRED',
      suspendable = row['suspendable'] as bool,
      hints = List<String>.from(row['contentHints'] as List<dynamic>),
      allergens = (row['allergens'] as List<dynamic>)
          .map(
            (a) => PackageAllergen.values.firstWhere((item) => item.code == a),
          )
          .toSet(),
      photo = row['photoUrl'] as String? {
    if (!RegExp(r'^[a-fA-F0-9]{8}(-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}$')
            .hasMatch(id) ||
        available < 0 ||
        available > quantity) {
      throw const FormatException();
    }
  }

  final String id, title;
  final PackageCategory category;
  final int price, original, quantity, available;
  final DateTime start, end;
  final bool expired, suspendable;
  final List<String> hints;
  final Set<PackageAllergen> allergens;
  final String? photo;
  int get committed => quantity - available;
  String get path => '/business/packages/$id';

  static String lira(int amount) =>
      '${amount ~/ 100},${(amount % 100).toString().padLeft(2, '0')}';

  String? quantityError(String value) {
    final next = PackageFormValidation.parseQuantity(value);
    if (next == null) return 'Pozitif bir tam sayı gir.';
    if (next < committed)
      return 'Ayrılmış stok nedeniyle en az $committed olmalı.';
    return null;
  }

  String? priceError(String value, String normal) {
    final sale = PackageFormValidation.parseKurus(value);
    final base = PackageFormValidation.parseKurus(normal);
    if (sale == null || sale < 1) return 'En az 0,01 TL olmalı.';
    if (base == null || sale > base) return 'Normal fiyatı aşamaz.';
    return null;
  }

  Future<void> update(
    ApiClient api, {
    required String name,
    required String normal,
    required String sale,
    required String units,
    required bool acceptsDonations,
    required PackageCategory kind,
    required Set<PackageAllergen> selected,
    required List<String> content,
    required String image,
    required DateTime from,
    required DateTime until,
  }) async {
    if (expired ||
        name.trim().isEmpty ||
        quantityError(units) != null ||
        priceError(sale, normal) != null ||
        !until.isAfter(from) ||
        !until.isAfter(DateTime.now()) ||
        PackageFormValidation.photoUrlError(image) != null) {
      throw const FormatException();
    }
    final result = await api.patch<Map<String, dynamic>>(
      path,
      data: {
        'title': name.trim(),
        'category': kind.code,
        'originalPrice': PackageFormValidation.parseKurus(normal),
        'price': PackageFormValidation.parseKurus(sale),
        'quantity': PackageFormValidation.parseQuantity(units),
        'pickupStart': from.toUtc().toIso8601String(),
        'pickupEnd': until.toUtc().toIso8601String(),
        'suspendable': acceptsDonations,
        'allergens': selected.map((item) => item.code).toList(),
        'contentHints': content,
        'photoUrl': image.trim().isEmpty ? null : image.trim(),
      },
    );
    if (result['id'] != id) throw const FormatException();
  }

  Future<void> remove(ApiClient api) async {
    if (expired) throw const FormatException();
    await api.delete<void>(path);
  }
}
