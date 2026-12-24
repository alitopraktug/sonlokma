import 'package:flutter/material.dart';

import '../../../../../core/theme/app_tokens.dart';
import '../../../presentation/widgets/business_section.dart';
import '../../domain/package_form_validation.dart';
import '../package_form_controller.dart';
import 'package_form_fields.dart';

/// 1. adım: başlık, kategori, içerik ipuçları ve görsel.
class PackageContentStep extends StatelessWidget {
  const PackageContentStep({
    super.key,
    required this.form,
    required this.onNext,
    required this.onBack,
  });

  final PackageFormController form;
  final VoidCallback onNext;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => _StepColumn([
    PackageTextField(
      controller: form.title,
      label: 'Paket başlığı',
      validator: (value) =>
          value == null || value.trim().isEmpty ? 'Paket başlığını gir.' : null,
    ),
    const SizedBox(height: AppSizes.space2),
    CategoryField(initial: form.category, onChanged: (c) => form.category = c),
    const SizedBox(height: AppSizes.space2),
    PackageTextField(
      controller: form.contentHints,
      label: 'Genellikle içinde',
      maxLines: 3,
    ),
    const SizedBox(height: AppSizes.space1),
    const _Hint(
      'Her satıra bir içerik ipucu yaz. İçerik gün sonunda kalan ürünlere göre değişebilir.',
    ),
    const SizedBox(height: AppSizes.space2),
    PackageTextField(
      controller: form.description,
      label: 'Açıklama (isteğe bağlı)',
      maxLines: 2,
    ),
    const SizedBox(height: AppSizes.space2),
    PackageTextField(
      controller: form.photoUrl,
      label: 'Görsel bağlantısı (isteğe bağlı)',
      keyboardType: TextInputType.url,
      validator: (value) => PackageFormValidation.photoUrlError(value ?? ''),
    ),
    const SizedBox(height: AppSizes.space3),
    BusinessAction(label: 'Alerjenleri seç', onPressed: onNext),
    const SizedBox(height: AppSizes.space1),
    BusinessAction(label: 'Paketlere dön', secondary: true, onPressed: onBack),
  ]);
}

/// 2. adım: alerjen seçimi.
class PackageAllergensStep extends StatelessWidget {
  const PackageAllergensStep({
    super.key,
    required this.form,
    required this.onNext,
    required this.onBack,
  });

  final PackageFormController form;
  final VoidCallback onNext;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => _StepColumn([
    const _Hint('Pakette bulunabilecek tüm alerjenleri seç.'),
    const SizedBox(height: AppSizes.space2),
    AllergenGrid(selected: form.allergens, onToggle: form.toggleAllergen),
    const SizedBox(height: AppSizes.space2),
    Text('${form.allergens.length} alerjen seçili'),
    const SizedBox(height: AppSizes.space3),
    BusinessAction(label: 'Fiyat ve teslime geç', onPressed: onNext),
    const SizedBox(height: AppSizes.space1),
    BusinessAction(label: 'İçeriğe dön', secondary: true, onPressed: onBack),
  ]);
}

/// 3. adım: fiyat, adet, teslim aralığı ve askı.
class PackagePricingStep extends StatelessWidget {
  const PackagePricingStep({
    super.key,
    required this.form,
    required this.onNext,
    required this.onBack,
  });

  final PackageFormController form;
  final VoidCallback onNext;
  final VoidCallback onBack;

  Future<void> _chooseDate(FormFieldState<DateTime> field) async {
    final today = PackageFormValidation.turkeyToday();
    final current = form.pickupDate;
    final selected = await showDatePicker(
      context: field.context,
      currentDate: today,
      initialDate: current != null && !current.isBefore(today) ? current : today,
      firstDate: today,
      lastDate: DateTime(today.year + 5, 12, 31),
    );
    if (!field.mounted || selected == null) return;
    form.setPickupDate(selected);
    field.didChange(selected);
  }

  Future<void> _chooseTime(FormFieldState<DateTime> field, {required bool start}) async {
    final selected = await showTimePicker(
      context: field.context,
      initialTime:
          (start ? form.pickupStart : form.pickupEnd) ??
          TimeOfDay(hour: start ? 18 : 20, minute: 0),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!field.mounted || selected == null) return;
    form.setPickupTime(selected, start: start);
    field.didChange(form.pickupDate);
  }

  @override
  Widget build(BuildContext context) => _StepColumn([
    FieldPair(
      PackageTextField(
        controller: form.originalPrice,
        label: 'Normal fiyat',
        currency: true,
        validator: (value) => PackageFormValidation.parseKurus(value ?? '') == null
            ? 'Geçerli bir normal fiyat gir.'
            : null,
      ),
      PackageTextField(
        controller: form.salePrice,
        label: 'Satış fiyatı',
        currency: true,
        validator: (value) =>
            PackageFormValidation.salePriceError(value ?? '', form.originalPrice.text),
      ),
    ),
    const SizedBox(height: AppSizes.space2),
    PackageTextField(
      controller: form.quantity,
      label: 'Paket adedi',
      keyboardType: TextInputType.number,
      validator: (value) => PackageFormValidation.parseQuantity(value ?? '') == null
          ? 'En az 1 olan geçerli bir tam sayı gir.'
          : null,
    ),
    const SizedBox(height: AppSizes.space2),
    FormField<DateTime>(
      initialValue: form.pickupDate,
      validator: (_) => form.pickupError(),
      builder: (field) => PickupFields(
        date: form.pickupDate,
        start: form.pickupStart,
        end: form.pickupEnd,
        errorText: field.errorText,
        onDate: () => _chooseDate(field),
        onStart: () => _chooseTime(field, start: true),
        onEnd: () => _chooseTime(field, start: false),
      ),
    ),
    const SizedBox(height: AppSizes.space2),
    Card(
      margin: EdgeInsets.zero,
      child: SwitchListTile(
        title: const Text('Askıya açık'),
        subtitle: const Text('Müşteriler bu paketi askıya bırakabilir.'),
        value: form.suspendable,
        onChanged: form.setSuspendable,
      ),
    ),
    const SizedBox(height: AppSizes.space2),
    BusinessAction(label: 'Önizle', onPressed: onNext),
    const SizedBox(height: AppSizes.space1),
    BusinessAction(label: 'Alerjenlere dön', secondary: true, onPressed: onBack),
  ]);
}

class _StepColumn extends StatelessWidget {
  const _StepColumn(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(color: AppPalette.of(Theme.of(context).brightness).oliveMuted),
  );
}
