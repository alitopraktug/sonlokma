import 'package:flutter/material.dart';

import '../domain/package_form_validation.dart';
import '../domain/package_options.dart';

enum PackageFormStep {
  content('Paket oluştur'),
  allergens('Olası alerjenler'),
  pricing('Fiyat ve teslim');

  const PackageFormStep(this.title);

  final String title;
}

/// Paket formunun durumu: adım, girilen değerler ve teslim aralığı kuralı.
/// Widget ağacını bilmez; seçici açma ve gezinme ekranın işidir.
class PackageFormController extends ChangeNotifier {
  PackageFormController({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  final title = TextEditingController();
  final description = TextEditingController();
  final contentHints = TextEditingController();
  final photoUrl = TextEditingController();
  final originalPrice = TextEditingController();
  final salePrice = TextEditingController();
  final quantity = TextEditingController();

  PackageCategory? category;
  final _allergens = <PackageAllergen>{};
  PackageFormStep _step = PackageFormStep.content;
  DateTime? _pickupDate;
  TimeOfDay? _pickupStart;
  TimeOfDay? _pickupEnd;
  bool _suspendable = false;

  PackageFormStep get step => _step;
  Set<PackageAllergen> get allergens => Set.unmodifiable(_allergens);
  DateTime? get pickupDate => _pickupDate;
  TimeOfDay? get pickupStart => _pickupStart;
  TimeOfDay? get pickupEnd => _pickupEnd;
  bool get suspendable => _suspendable;

  /// Boş satırlar atılır, her satır bir ipucudur.
  List<String> get hintLines => contentHints.text
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();

  /// Seçim sırasından bağımsız, kontrattaki sırayla.
  List<PackageAllergen> get sortedAllergens =>
      PackageAllergen.values.where(_allergens.contains).toList();

  void goTo(PackageFormStep step) => _update(() => _step = step);

  void toggleAllergen(PackageAllergen allergen, bool selected) =>
      _update(() => selected ? _allergens.add(allergen) : _allergens.remove(allergen));

  void setPickupDate(DateTime date) => _update(() => _pickupDate = date);

  void setPickupTime(TimeOfDay time, {required bool start}) =>
      _update(() => start ? _pickupStart = time : _pickupEnd = time);

  void setSuspendable(bool value) => _update(() => _suspendable = value);

  String? pickupError() {
    final date = _pickupDate;
    final start = _pickupStart;
    final end = _pickupEnd;
    if (date == null || start == null || end == null) {
      return 'Teslim tarihini, başlangıç ve bitiş saatlerini seç.';
    }
    final startUtc = PackageFormValidation.pickupUtc(date, start.hour, start.minute);
    final endUtc = PackageFormValidation.pickupUtc(date, end.hour, end.minute);
    if (!PackageFormValidation.isPickupWindowValid(startUtc, endUtc)) {
      return 'Bitiş saati aynı gün içinde başlangıçtan sonra olmalı.';
    }
    if (!PackageFormValidation.isPickupEndFuture(endUtc, _clock())) {
      return 'Teslim bitişi şu andan sonra olmalı.';
    }
    return null;
  }

  void _update(void Function() change) {
    change();
    notifyListeners();
  }

  @override
  void dispose() {
    for (final field in [
      title, description, contentHints, photoUrl, originalPrice, salePrice, quantity,
    ]) {
      field.dispose();
    }
    super.dispose();
  }
}
