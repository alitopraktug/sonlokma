import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../package_form/domain/package_form_validation.dart';
import '../package_form/domain/package_options.dart';
import 'managed_package.dart';
import 'package_edit_controller.dart';
import 'widgets/business_section.dart';

class PackageDetailScreen extends ConsumerStatefulWidget {
  const PackageDetailScreen({super.key, required this.package});
  final ManagedPackage package;

  @override
  ConsumerState<PackageDetailScreen> createState() => _DetailState();
}

class _DetailState extends ConsumerState<PackageDetailScreen> {
  ManagedPackage get item => widget.package;
  final form = GlobalKey<FormState>();
  late final draft = PackageEditController(item);
  bool editing = false;
  bool busy = false;
  bool reload = false;
  String? message;

  Future<void> mutate(bool remove) async {
    if (busy || reload) return;
    if (!remove) {
      if (!form.currentState!.validate()) return;
      if (!draft.until.isAfter(draft.from) ||
          !draft.until.isAfter(DateTime.now())) {
        setState(
          () =>
              message = 'Teslim bitişi başlangıçtan sonra ve gelecekte olmalı.',
        );
        return;
      }
    }
    setState(() {
      busy = true;
      message = null;
    });
    if (remove) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Paket yayından kaldırılsın mı?'),
          content: Text(item.title),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Kaldır'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (confirmed != true) {
        setState(() => busy = false);
        return;
      }
    }
    try {
      final api = ref.read(apiClientProvider);
      if (remove) {
        await item.remove(api);
      } else {
        await draft.save(api);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        busy = false;
        reload = PackageEditController.needsRefresh(error);
        message = reload
            ? 'İşlem doğrulanamadı. Tekrar denemeden önce listeyi yenile.'
            : error is ApiError && error.statusCode == 400
            ? 'Stok veya teslim bilgilerini kontrol et. Ayrılmış adet değişmiş olabilir.'
            : 'İşlem doğrulanamadı. Listeyi kontrol et veya yeniden dene.';
      });
    }
  }

  DateTime turkey(DateTime value) =>
      value.toUtc().add(const Duration(hours: 3));
  String stamp(DateTime value) =>
      turkey(value).toIso8601String().substring(0, 16).replaceFirst('T', ' ');

  Future<void> changeTime(bool start) async {
    final current = turkey(start ? draft.from : draft.until);
    final today = PackageFormValidation.turkeyToday();
    final day = DateTime(current.year, current.month, current.day);
    final date = await showDatePicker(
      context: context,
      initialDate: day.isBefore(today) ? today : day,
      firstDate: today,
      lastDate: DateTime(current.year + 5, 12, 31),
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (mounted && time != null) {
      final next = PackageFormValidation.pickupUtc(
        date,
        time.hour,
        time.minute,
      );
      setState(() {
        if (start) {
          draft.from = next;
        } else {
          draft.until = next;
        }
      });
    }
  }

  Widget field(
    String label,
    String value,
    ValueChanged<String> onChange, {
    String? Function(String)? validate,
    int lines = 1,
  }) => TextFormField(
    initialValue: value,
    onChanged: onChange,
    maxLines: lines,
    decoration: InputDecoration(labelText: label),
    validator: (input) => validate?.call(input ?? ''),
  );

  @override
  Widget build(BuildContext context) {
    final editable = !item.expired && item.end.isAfter(DateTime.now());
    return PopScope<bool>(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(editing ? 'Paketi düzenle' : 'Paket detayı'),
        ),
        body: AbsorbPointer(
          absorbing: busy,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSizes.space2),
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${item.available} kalan · ${item.committed} ayrılmış veya satılmış',
                  ),
                  if (!editing) ...[
                    Text(
                      item.title,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Text('${draft.kind.label} · ${item.quantity} paket'),
                    Text(
                      'Normal ${Fmt.kurus(item.original)} · Satış ${Fmt.kurus(item.price)}',
                    ),
                    Text(
                      '${stamp(draft.from)} – ${stamp(draft.until)} (Türkiye)',
                    ),
                    Text(draft.accepts ? 'Askıya açık' : 'Askıya kapalı'),
                    if (draft.content.isNotEmpty) Text(draft.content),
                    Text(
                      draft.selected.isEmpty
                          ? 'Alerjen bilgisi yok'
                          : draft.selected.map((a) => a.label).join(', '),
                    ),
                  ] else ...[
                    field(
                      'Başlık',
                      draft.title,
                      (v) => draft.title = v,
                      validate: (v) =>
                          v.trim().isEmpty ? 'Başlık gerekli' : null,
                    ),
                    DropdownButtonFormField<PackageCategory>(
                      initialValue: draft.kind,
                      items: [
                        for (final c in PackageCategory.values)
                          DropdownMenuItem(value: c, child: Text(c.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) draft.kind = v;
                      },
                    ),
                    field(
                      'İçerik ipuçları (her satıra bir tane)',
                      draft.content,
                      (v) => draft.content = v,
                      lines: 3,
                    ),
                    field(
                      'Görsel URL',
                      draft.image,
                      (v) => draft.image = v,
                      validate: PackageFormValidation.photoUrlError,
                    ),
                    Wrap(
                      children: [
                        for (final a in PackageAllergen.values)
                          FilterChip(
                            label: Text(a.label),
                            selected: draft.selected.contains(a),
                            onSelected: (on) => setState(() {
                              if (on) {
                                draft.selected.add(a);
                              } else {
                                draft.selected.remove(a);
                              }
                            }),
                          ),
                      ],
                    ),
                    field(
                      'Normal fiyat (TL)',
                      draft.normal,
                      (v) => draft.normal = v,
                      validate: (v) =>
                          (PackageFormValidation.parseKurus(v) ?? 0) < 1
                          ? 'En az 0,01 TL olmalı.'
                          : null,
                    ),
                    field(
                      'Satış fiyatı (TL)',
                      draft.sale,
                      (v) => draft.sale = v,
                      validate: (v) => item.priceError(v, draft.normal),
                    ),
                    field(
                      'Toplam adet',
                      draft.units,
                      (v) => draft.units = v,
                      validate: item.quantityError,
                    ),
                    SwitchListTile(
                      title: const Text('Askıya açık'),
                      value: draft.accepts,
                      onChanged: (v) => setState(() => draft.accepts = v),
                    ),
                    TextButton(
                      onPressed: () => changeTime(true),
                      child: Text('Başlangıç (TR) ${stamp(draft.from)}'),
                    ),
                    TextButton(
                      onPressed: () => changeTime(false),
                      child: Text('Bitiş (TR) ${stamp(draft.until)}'),
                    ),
                  ],
                  const SizedBox(height: AppSizes.space2),
                  if (message != null) Text(message!),
                  if (busy) const LinearProgressIndicator(),
                  if (reload)
                    BusinessAction(
                      label: 'Listeyi yenile',
                      onPressed: () => Navigator.pop(context, true),
                    )
                  else if (editable) ...[
                    if (editing)
                      BusinessAction(
                        label: 'Kaydet',
                        onPressed: () => mutate(false),
                      )
                    else ...[
                      BusinessAction(
                        label: 'Düzenle',
                        onPressed: () => setState(() => editing = true),
                      ),
                      BusinessAction(
                        label: 'Yayından kaldır',
                        secondary: true,
                        onPressed: () => mutate(true),
                      ),
                    ],
                  ] else
                    const Text('Yayın süresi doldu.'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
