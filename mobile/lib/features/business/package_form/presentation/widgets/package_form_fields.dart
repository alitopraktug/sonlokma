import 'package:flutter/material.dart';

import '../../../../../core/theme/app_tokens.dart';
import '../../../presentation/widgets/business_section.dart';
import '../../domain/package_options.dart';

/// Paket formundaki metin alanı: kâğıt zemin, isteğe bağlı ₺ öneki.
class PackageTextField extends StatelessWidget {
  const PackageTextField({
    super.key,
    required this.controller,
    required this.label,
    this.maxLines = 1,
    this.keyboardType,
    this.currency = false,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final int maxLines;
  final TextInputType? keyboardType;
  final bool currency;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    maxLines: maxLines,
    keyboardType: currency
        ? const TextInputType.numberWithOptions(decimal: true)
        : keyboardType,
    decoration: InputDecoration(
      labelText: label,
      prefixText: currency ? '₺ ' : null,
      filled: true,
      fillColor: AppPalette.of(Theme.of(context).brightness).receipt,
      errorMaxLines: 3,
    ),
    validator: validator,
  );
}

/// İki alanı yan yana dizer; dar ekranda ya da büyük yazı boyutunda alt alta.
class FieldPair extends StatelessWidget {
  const FieldPair(this.first, this.second, {super.key});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 320 ||
          MediaQuery.textScalerOf(context).scale(16) > 20) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: AppSizes.space1), second],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          const SizedBox(width: AppSizes.space1),
          Expanded(child: second),
        ],
      );
    },
  );
}

/// Başlıklı saat seçme düğmesi; saat 24 saat biçiminde gösterilir.
class TimeSelectButton extends StatelessWidget {
  const TimeSelectButton({
    super.key,
    required this.label,
    required this.time,
    required this.onPressed,
  });

  final String label;
  final TimeOfDay? time;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label),
      const SizedBox(height: AppSizes.space1),
      BusinessAction(
        label: time == null
            ? 'Saat seç'
            : MaterialLocalizations.of(
                context,
              ).formatTimeOfDay(time!, alwaysUse24HourFormat: true),
        secondary: true,
        onPressed: onPressed,
      ),
    ],
  );
}

/// Formun üstündeki adım çubukları.
class StepIndicator extends StatelessWidget {
  const StepIndicator({super.key, required this.current, required this.total});

  final int current;
  final int total;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(Theme.of(context).brightness);
    return Semantics(
      label: 'Adım ${current + 1} / $total',
      child: Row(
        children: [
          for (var i = 0; i < total; i++)
            Container(
              width: AppSizes.space4,
              height: AppSizes.space1 / 2,
              margin: const EdgeInsets.only(right: AppSizes.space1 / 2),
              decoration: BoxDecoration(
                color: i <= current ? palette.brick : palette.kraft,
                borderRadius: BorderRadius.circular(AppSizes.radius),
              ),
            ),
        ],
      ),
    );
  }
}

/// Zorunlu kategori seçimi (form alanı).
class CategoryField extends StatelessWidget {
  const CategoryField({super.key, required this.initial, required this.onChanged});

  final PackageCategory? initial;
  final ValueChanged<PackageCategory?> onChanged;

  @override
  Widget build(BuildContext context) => FormField<PackageCategory>(
    initialValue: initial,
    validator: (value) => value == null ? 'Kategori seç.' : null,
    builder: (field) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Kategori'),
        const SizedBox(height: AppSizes.space1),
        Wrap(
          spacing: AppSizes.space1,
          children: [
            for (final category in PackageCategory.values)
              ChoiceChip(
                key: ValueKey(category.code),
                label: Text(category.label),
                selected: field.value == category,
                onSelected: (selected) {
                  final value = selected ? category : null;
                  onChanged(value);
                  field.didChange(value);
                },
              ),
          ],
        ),
        if (field.errorText case final error?)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
  );
}

/// Alerjen onay kutuları; genişlik yeterse iki sütun.
class AllergenGrid extends StatelessWidget {
  const AllergenGrid({super.key, required this.selected, required this.onToggle});

  final Set<PackageAllergen> selected;
  final void Function(PackageAllergen allergen, bool selected) onToggle;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(Theme.of(context).brightness);
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns =
            constraints.maxWidth >= 320 &&
            MediaQuery.textScalerOf(context).scale(16) <= 20;
        final tileWidth = twoColumns
            ? (constraints.maxWidth - AppSizes.space1) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: AppSizes.space1,
          runSpacing: AppSizes.space1,
          children: [
            for (final allergen in PackageAllergen.values)
              SizedBox(
                width: tileWidth,
                child: CheckboxListTile(
                  key: ValueKey(allergen.code),
                  controlAffinity: ListTileControlAffinity.leading,
                  visualDensity: VisualDensity.compact,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSizes.space1,
                  ),
                  tileColor: palette.receipt,
                  selectedTileColor: palette.kraft,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radius),
                    side: BorderSide(color: palette.kraft),
                  ),
                  title: Text(
                    allergen.label,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  value: selected.contains(allergen),
                  selected: selected.contains(allergen),
                  onChanged: (value) => onToggle(allergen, value == true),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Teslim tarihi düğmesi, başlangıç/bitiş saatleri ve alanın hata metni.
class PickupFields extends StatelessWidget {
  const PickupFields({
    super.key,
    required this.date,
    required this.start,
    required this.end,
    required this.errorText,
    required this.onDate,
    required this.onStart,
    required this.onEnd,
  });

  final DateTime? date;
  final TimeOfDay? start;
  final TimeOfDay? end;
  final String? errorText;
  final VoidCallback onDate;
  final VoidCallback onStart;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('Teslim tarihi ve saati (Türkiye)'),
      const SizedBox(height: AppSizes.space1),
      BusinessAction(
        label: date == null
            ? 'Tarih seç'
            : MaterialLocalizations.of(context).formatMediumDate(date!),
        secondary: true,
        onPressed: onDate,
      ),
      const SizedBox(height: AppSizes.space1),
      FieldPair(
        TimeSelectButton(label: 'Teslim başlangıcı', time: start, onPressed: onStart),
        TimeSelectButton(label: 'Teslim bitişi', time: end, onPressed: onEnd),
      ),
      if (errorText case final error?)
        Text(
          error,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ],
  );
}
