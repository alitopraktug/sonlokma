import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../navigation/business_destination.dart';
import '../../presentation/widgets/business_section.dart';
import '../domain/package_form_validation.dart';
import '../domain/package_options.dart';
import 'package_preview_screen.dart';
import 'widgets/package_form_fields.dart';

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
    final palette = AppPalette.of(Theme.of(context).brightness);
    return Form(
      key: _form,
      child: BusinessSection(
        key: ValueKey(_step),
        title: _step.title,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StepIndicator(current: _step.index, total: _Step.values.length),
              const SizedBox(height: AppSizes.space3),
              ...switch (_step) {
                _Step.content => _contentFields(palette),
                _Step.allergens => _allergenFields(palette),
                _Step.pricing => _pricingFields(),
              },
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _contentFields(AppPalette palette) => [
    PackageTextField(
      controller: _title,
      label: 'Paket başlığı',
      validator: (value) =>
          value == null || value.trim().isEmpty ? 'Paket başlığını gir.' : null,
    ),
    const SizedBox(height: AppSizes.space2),
    CategoryField(initial: _category, onChanged: (c) => _category = c),
    const SizedBox(height: AppSizes.space2),
    PackageTextField(
      controller: _contentHints,
      label: 'Genellikle içinde',
      maxLines: 3,
    ),
    const SizedBox(height: AppSizes.space1),
    Text(
      'Her satıra bir içerik ipucu yaz. İçerik gün sonunda kalan ürünlere göre değişebilir.',
      style: TextStyle(color: palette.oliveMuted),
    ),
    const SizedBox(height: AppSizes.space2),
    PackageTextField(
      controller: _description,
      label: 'Açıklama (isteğe bağlı)',
      maxLines: 2,
    ),
    const SizedBox(height: AppSizes.space2),
    PackageTextField(
      controller: _photoUrl,
      label: 'Görsel bağlantısı (isteğe bağlı)',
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
    AllergenGrid(
      selected: _allergens,
      onToggle: (allergen, selected) => setState(() {
        if (selected) {
          _allergens.add(allergen);
        } else {
          _allergens.remove(allergen);
        }
      }),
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

  List<Widget> _pricingFields() => [
    FieldPair(
      PackageTextField(
        controller: _originalPrice,
        label: 'Normal fiyat',
        currency: true,
        validator: (value) =>
            PackageFormValidation.parseKurus(value ?? '') == null
            ? 'Geçerli bir normal fiyat gir.'
            : null,
      ),
      PackageTextField(
        controller: _salePrice,
        label: 'Satış fiyatı',
        currency: true,
        validator: (value) => PackageFormValidation.salePriceError(
          value ?? '',
          _originalPrice.text,
        ),
      ),
    ),
    const SizedBox(height: AppSizes.space2),
    PackageTextField(
      controller: _quantity,
      label: 'Paket adedi',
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
      builder: (field) => PickupFields(
        date: _pickupDate,
        start: _pickupStart,
        end: _pickupEnd,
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
}
