import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/features/business/package_form/domain/package_options.dart';
import 'package:sonlokma/features/business/package_form/presentation/package_form_controller.dart';

void main() {
  late PackageFormController form;

  // 18 Aralık 2026, Türkiye saatiyle 19:00.
  setUp(() => form = PackageFormController(clock: () => DateTime.utc(2026, 12, 18, 16)));
  tearDown(() => form.dispose());

  void pickup(int start, int end) {
    form.setPickupDate(DateTime(2026, 12, 18));
    form.setPickupTime(TimeOfDay(hour: start, minute: 0), start: true);
    form.setPickupTime(TimeOfDay(hour: end, minute: 0), start: false);
  }

  test('teslim aralığı eksik, ters ya da geçmişse hata verir', () {
    expect(form.pickupError(), startsWith('Teslim tarihini'));
    pickup(21, 20);
    expect(form.pickupError(), startsWith('Bitiş saati'));
    pickup(18, 19);
    expect(form.pickupError(), startsWith('Teslim bitişi'));
    pickup(18, 20);
    expect(form.pickupError(), isNull);
  });

  test('alerjenler seçim sırasından bağımsız, ipuçları temiz döner', () {
    form
      ..toggleAllergen(PackageAllergen.milk, true)
      ..toggleAllergen(PackageAllergen.gluten, true)
      ..toggleAllergen(PackageAllergen.eggs, true)
      ..toggleAllergen(PackageAllergen.eggs, false);
    form.contentHints.text = ' Ekmek \n\n Simit';
    expect(form.sortedAllergens, [PackageAllergen.gluten, PackageAllergen.milk]);
    expect(form.hintLines, ['Ekmek', 'Simit']);
  });

  test('durum değişince dinleyiciler haberdar olur', () {
    var calls = 0;
    form.addListener(() => calls++);
    form
      ..goTo(PackageFormStep.pricing)
      ..setSuspendable(true);
    expect(calls, 2);
    expect(form.step, PackageFormStep.pricing);
    expect(form.suspendable, isTrue);
  });
}
