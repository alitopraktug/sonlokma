import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../package_form/domain/package_form_validation.dart';
import '../package_form/domain/package_options.dart';
import 'managed_package.dart';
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
  late String title = item.title;
  late String normal = ManagedPackage.lira(item.original);
  late String sale = ManagedPackage.lira(item.price);
  late String units = item.quantity.toString();
  late String content = item.hints.join('\n');
  late String image = item.photo ?? '';
  late bool accepts = item.suspendable;
  late PackageCategory kind = item.category;
  late final selected = {...item.allergens};
  late DateTime from = item.start;
  late DateTime until = item.end;
  bool editing = false;
  bool busy = false;
  bool reload = false;
  String? message;

  Future<void> mutate(bool remove) async {
    if (busy || reload) return;
    if (!remove) {
      if (!form.currentState!.validate()) return;
      if (!until.isAfter(from) || !until.isAfter(DateTime.now())) {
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
        await item.update(
          api,
          name: title,
          normal: normal,
          sale: sale,
          units: units,
          acceptsDonations: accepts,
          kind: kind,
          selected: selected,
          content: content
              .split('\n')
              .map((line) => line.trim())
              .where((line) => line.isNotEmpty)
              .toList(),
          image: image,
          from: from,
          until: until,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        busy = false;
        reload = error is! ApiError || error.statusCode != 400;
        message = reload
            ? 'İşlem doğrulanamadı. Tekrar denemeden önce listeyi yenile.'
            : 'Stok veya teslim bilgilerini kontrol et. Ayrılmış adet değişmiş olabilir.';
      });
    }
  }

  DateTime turkey(DateTime value) =>
      value.toUtc().add(const Duration(hours: 3));
  String stamp(DateTime value) =>
      turkey(value).toIso8601String().substring(0, 16).replaceFirst('T', ' ');

  Future<void> changeTime(bool start) async {
    final current = turkey(start ? from : until);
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
          from = next;
        } else {
          until = next;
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
                    Text('${kind.label} · ${item.quantity} paket'),
                    Text(
                      'Normal ${Fmt.kurus(item.original)} · Satış ${Fmt.kurus(item.price)}',
                    ),
                    Text('${stamp(from)} – ${stamp(until)} (Türkiye)'),
                    Text(accepts ? 'Askıya açık' : 'Askıya kapalı'),
                    if (content.isNotEmpty) Text(content),
                    Text(
                      selected.isEmpty
                          ? 'Alerjen bilgisi yok'
                          : selected.map((a) => a.label).join(', '),
                    ),
                  ] else ...[
                    field(
                      'Başlık',
                      title,
                      (v) => title = v,
                      validate: (v) =>
                          v.trim().isEmpty ? 'Başlık gerekli' : null,
                    ),
                    DropdownButtonFormField<PackageCategory>(
                      initialValue: kind,
                      items: [
                        for (final c in PackageCategory.values)
                          DropdownMenuItem(value: c, child: Text(c.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) kind = v;
                      },
                    ),
                    field(
                      'İçerik ipuçları (her satıra bir tane)',
                      content,
                      (v) => content = v,
                      lines: 3,
                    ),
                    field(
                      'Görsel URL',
                      image,
                      (v) => image = v,
                      validate: PackageFormValidation.photoUrlError,
                    ),
                    Wrap(
                      children: [
                        for (final a in PackageAllergen.values)
                          FilterChip(
                            label: Text(a.label),
                            selected: selected.contains(a),
                            onSelected: (on) => setState(() {
                              if (on) {
                                selected.add(a);
                              } else {
                                selected.remove(a);
                              }
                            }),
                          ),
                      ],
                    ),
                    field(
                      'Normal fiyat (TL)',
                      normal,
                      (v) => normal = v,
                      validate: (v) =>
                          (PackageFormValidation.parseKurus(v) ?? 0) < 1
                          ? 'En az 0,01 TL olmalı.'
                          : null,
                    ),
                    field(
                      'Satış fiyatı (TL)',
                      sale,
                      (v) => sale = v,
                      validate: (v) => item.priceError(v, normal),
                    ),
                    field(
                      'Toplam adet',
                      units,
                      (v) => units = v,
                      validate: item.quantityError,
                    ),
                    SwitchListTile(
                      title: const Text('Askıya açık'),
                      value: accepts,
                      onChanged: (v) => setState(() => accepts = v),
                    ),
                    TextButton(
                      onPressed: () => changeTime(true),
                      child: Text('Başlangıç (TR) ${stamp(from)}'),
                    ),
                    TextButton(
                      onPressed: () => changeTime(false),
                      child: Text('Bitiş (TR) ${stamp(until)}'),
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
