import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../navigation/business_destination.dart';
import '../../presentation/widgets/business_section.dart';
import '../domain/package_form_validation.dart';
import '../domain/package_options.dart';
import 'package_preview_screen.dart';

class PackageFormScreen extends StatefulWidget {
  const PackageFormScreen({super.key});

  @override
  State<PackageFormScreen> createState() => _PackageFormScreenState();
}

enum _Step {
  content('Paket oluştur'),
  allergens('Olası alerjenler'),
  pricing('Fiyat ve teslim');

  const _Step(this.title);

  final String title;
}

class _PackageFormScreenState extends State<PackageFormScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _contentHints = TextEditingController();
  final _photoUrl = TextEditingController();
  final _originalPrice = TextEditingController();
  final _salePrice = TextEditingController();
  final _quantity = TextEditingController();
  final _allergens = <PackageAllergen>{};

  _Step _step = _Step.content;
  PackageCategory? _category;
  DateTime? _pickupDate;
  TimeOfDay? _pickupStart;
  TimeOfDay? _pickupEnd;
  bool _suspendable = false;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _contentHints.dispose();
    _photoUrl.dispose();
    _originalPrice.dispose();
    _salePrice.dispose();
    _quantity.dispose();
    super.dispose();
  }

  void _showStep(_Step step) {
    FocusScope.of(context).unfocus();
    setState(() => _step = step);
  }

  bool _validateStep() {
    FocusScope.of(context).unfocus();
    final invalidFields = _form.currentState!.validateGranularly();
    if (invalidFields.isEmpty) return true;
    final firstInvalid = invalidFields.first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (firstInvalid.mounted) {
        Scrollable.ensureVisible(firstInvalid.context);
      }
    });
    return false;
  }

  Future<void> _openPreview() async {
    if (!_validateStep()) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PackagePreviewScreen(
          title: _title.text.trim(),
          category: _category!,
          description: _description.text.trim(),
          contentHints: _contentHints.text
              .split('\n')
              .map((line) => line.trim())
              .where((line) => line.isNotEmpty)
              .toList(),
          allergens: PackageAllergen.values.where(_allergens.contains).toList(),
          photoUrl: _photoUrl.text.trim(),
          originalPrice: PackageFormValidation.parseKurus(_originalPrice.text)!,
          price: PackageFormValidation.parseKurus(_salePrice.text)!,
          quantity: PackageFormValidation.parseQuantity(_quantity.text)!,
          pickupDate: _pickupDate!,
          pickupStart: _pickupStart!,
          pickupEnd: _pickupEnd!,
          suspendable: _suspendable,
        ),
      ),
    );
  }

  Future<void> _chooseDate(FormFieldState<DateTime> field) async {
    final today = PackageFormValidation.turkeyToday();
    final current = _pickupDate;
    final selected = await showDatePicker(
      context: context,
      currentDate: today,
      initialDate: current != null && !current.isBefore(today)
          ? current
          : today,
      firstDate: today,
      lastDate: DateTime(today.year + 5, 12, 31),
    );
    if (!mounted || !field.mounted || selected == null) return;
    setState(() => _pickupDate = selected);
    field.didChange(_pickupDate);
  }

  Future<void> _chooseTime(
    FormFieldState<DateTime> field, {
    required bool start,
  }) async {
    final selected = await showTimePicker(
      context: context,
      initialTime:
          (start ? _pickupStart : _pickupEnd) ??
          TimeOfDay(hour: start ? 18 : 20, minute: 0),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (!mounted || !field.mounted || selected == null) return;
    setState(() {
      if (start) {
        _pickupStart = selected;
      } else {
        _pickupEnd = selected;
      }
    });
    field.didChange(_pickupDate);
  }

  String? _pickupError() {
    final date = _pickupDate;
    final start = _pickupStart;
    final end = _pickupEnd;
    if (date == null || start == null || end == null) {
      return 'Teslim tarihini, başlangıç ve bitiş saatlerini seç.';
    }
    final startUtc = PackageFormValidation.pickupUtc(
      date,
      start.hour,
      start.minute,
    );
    final endUtc = PackageFormValidation.pickupUtc(date, end.hour, end.minute);
    if (!PackageFormValidation.isPickupWindowValid(startUtc, endUtc)) {
      return 'Bitiş saati aynı gün içinde başlangıçtan sonra olmalı.';
    }
    if (!PackageFormValidation.isPickupEndFuture(endUtc, DateTime.now())) {
      return 'Teslim bitişi şu andan sonra olmalı.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(theme.brightness);
    return Form(
      key: _form,
      child: BusinessSection(
        key: ValueKey(_step),
        title: _step.title,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                label: 'Adım ${_step.index + 1} / ${_Step.values.length}',
                child: Row(
                  children: [
                    for (final step in _Step.values)
                      Container(
                        width: AppSizes.space4,
                        height: AppSizes.space1 / 2,
                        margin: const EdgeInsets.only(
                          right: AppSizes.space1 / 2,
                        ),
                        decoration: BoxDecoration(
                          color: step.index <= _step.index
                              ? palette.brick
                              : palette.kraft,
                          borderRadius: BorderRadius.circular(AppSizes.radius),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSizes.space3),
              ...switch (_step) {
                _Step.content => _contentFields(palette),
                _Step.allergens => _allergenFields(palette),
                _Step.pricing => _pricingFields(palette),
              },
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _contentFields(AppPalette palette) => [
    _textField(
      palette,
      _title,
      'Paket başlığı',
      validator: (value) =>
          value == null || value.trim().isEmpty ? 'Paket başlığını gir.' : null,
    ),
    const SizedBox(height: AppSizes.space2),
    FormField<PackageCategory>(
      initialValue: _category,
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
                    _category = selected ? category : null;
                    field.didChange(_category);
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
    ),
    const SizedBox(height: AppSizes.space2),
    _textField(palette, _contentHints, 'Genellikle içinde', maxLines: 3),
    const SizedBox(height: AppSizes.space1),
    Text(
      'Her satıra bir içerik ipucu yaz. İçerik gün sonunda kalan ürünlere göre değişebilir.',
      style: TextStyle(color: palette.oliveMuted),
    ),
    const SizedBox(height: AppSizes.space2),
    _textField(palette, _description, 'Açıklama (isteğe bağlı)', maxLines: 2),
    const SizedBox(height: AppSizes.space2),
    _textField(
      palette,
      _photoUrl,
      'Görsel bağlantısı (isteğe bağlı)',
      keyboardType: TextInputType.url,
      validator: (value) => PackageFormValidation.photoUrlError(value ?? ''),
    ),
    const SizedBox(height: AppSizes.space3),
    BusinessAction(
      label: 'Alerjenleri seç',
      onPressed: () {
        if (_validateStep()) _showStep(_Step.allergens);
      },
    ),
    const SizedBox(height: AppSizes.space1),
    BusinessAction(
      label: 'Paketlere dön',
      secondary: true,
      onPressed: () => context.go(BusinessDestination.packages.path),
    ),
  ];

  List<Widget> _allergenFields(AppPalette palette) => [
    Text(
      'Pakette bulunabilecek tüm alerjenleri seç.',
      style: TextStyle(color: palette.oliveMuted),
    ),
    const SizedBox(height: AppSizes.space2),
    LayoutBuilder(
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
                  value: _allergens.contains(allergen),
                  selected: _allergens.contains(allergen),
                  onChanged: (selected) => setState(() {
                    if (selected == true) {
                      _allergens.add(allergen);
                    } else {
                      _allergens.remove(allergen);
                    }
                  }),
                ),
              ),
          ],
        );
      },
    ),
    const SizedBox(height: AppSizes.space2),
    Text('${_allergens.length} alerjen seçili'),
    const SizedBox(height: AppSizes.space3),
    BusinessAction(
      label: 'Fiyat ve teslime geç',
      onPressed: () => _showStep(_Step.pricing),
    ),
    const SizedBox(height: AppSizes.space1),
    BusinessAction(
      label: 'İçeriğe dön',
      secondary: true,
      onPressed: () => _showStep(_Step.content),
    ),
  ];

  List<Widget> _pricingFields(AppPalette palette) => [
    _fieldPair(
      _textField(
        palette,
        _originalPrice,
        'Normal fiyat',
        currency: true,
        validator: (value) =>
            PackageFormValidation.parseKurus(value ?? '') == null
            ? 'Geçerli bir normal fiyat gir.'
            : null,
      ),
      _textField(
        palette,
        _salePrice,
        'Satış fiyatı',
        currency: true,
        validator: (value) => PackageFormValidation.salePriceError(
          value ?? '',
          _originalPrice.text,
        ),
      ),
    ),
    const SizedBox(height: AppSizes.space2),
    _textField(
      palette,
      _quantity,
      'Paket adedi',
      keyboardType: TextInputType.number,
      validator: (value) =>
          PackageFormValidation.parseQuantity(value ?? '') == null
          ? 'En az 1 olan geçerli bir tam sayı gir.'
          : null,
    ),
    const SizedBox(height: AppSizes.space2),
    FormField<DateTime>(
      initialValue: _pickupDate,
      validator: (_) => _pickupError(),
      builder: (field) {
        final localizations = MaterialLocalizations.of(context);
        final date = _pickupDate;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Teslim tarihi ve saati (Türkiye)'),
            const SizedBox(height: AppSizes.space1),
            BusinessAction(
              label: date == null
                  ? 'Tarih seç'
                  : localizations.formatMediumDate(date),
              secondary: true,
              onPressed: () => _chooseDate(field),
            ),
            const SizedBox(height: AppSizes.space1),
            _fieldPair(
              _timeButton(
                'Teslim başlangıcı',
                _pickupStart,
                () => _chooseTime(field, start: true),
              ),
              _timeButton(
                'Teslim bitişi',
                _pickupEnd,
                () => _chooseTime(field, start: false),
              ),
            ),
            if (field.errorText case final error?)
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        );
      },
    ),
    const SizedBox(height: AppSizes.space2),
    Card(
      margin: EdgeInsets.zero,
      child: SwitchListTile(
        title: const Text('Askıya açık'),
        subtitle: const Text('Müşteriler bu paketi askıya bırakabilir.'),
        value: _suspendable,
        onChanged: (value) => setState(() => _suspendable = value),
      ),
    ),
    const SizedBox(height: AppSizes.space2),
    BusinessAction(label: 'Önizle', onPressed: _openPreview),
    const SizedBox(height: AppSizes.space1),
    BusinessAction(
      label: 'Alerjenlere dön',
      secondary: true,
      onPressed: () => _showStep(_Step.allergens),
    ),
  ];

  Widget _fieldPair(Widget first, Widget second) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 320 ||
          MediaQuery.textScalerOf(context).scale(16) > 20) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            first,
            const SizedBox(height: AppSizes.space1),
            second,
          ],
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

  Widget _timeButton(String label, TimeOfDay? time, VoidCallback onPressed) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label),
          const SizedBox(height: AppSizes.space1),
          BusinessAction(
            label: time == null
                ? 'Saat seç'
                : MaterialLocalizations.of(context)
                      .formatTimeOfDay(time, alwaysUse24HourFormat: true),
            secondary: true,
            onPressed: onPressed,
          ),
        ],
      );

  Widget _textField(
    AppPalette palette,
    TextEditingController controller,
    String label, {
    int maxLines = 1,
    TextInputType? keyboardType,
    bool currency = false,
    String? Function(String?)? validator,
  }) => TextFormField(
    controller: controller,
    maxLines: maxLines,
    keyboardType: currency
        ? const TextInputType.numberWithOptions(decimal: true)
        : keyboardType,
    decoration: InputDecoration(
      labelText: label,
      prefixText: currency ? '₺ ' : null,
      filled: true,
      fillColor: palette.receipt,
      errorMaxLines: 3,
    ),
    validator: validator,
  );
}
