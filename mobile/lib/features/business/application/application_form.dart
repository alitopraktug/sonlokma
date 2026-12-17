import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_tokens.dart';
import '../package_form/domain/package_options.dart';
import '../presentation/widgets/business_section.dart';
import 'application_models.dart';
import 'application_repository.dart';
import 'area_field.dart';

class ApplicationForm extends ConsumerStatefulWidget {
  const ApplicationForm({super.key, required this.onSubmitted});
  final ValueChanged<Submission> onSubmitted;

  @override
  ConsumerState<ApplicationForm> createState() => _ApplicationFormState();
}

class _ApplicationFormState extends ConsumerState<ApplicationForm> {
  final key = GlobalKey<FormState>();
  final name = TextEditingController();
  final address = TextEditingController();
  final latitude = TextEditingController();
  final longitude = TextEditingController();
  PackageCategory? category;
  ApplicationArea? area;
  String? error;
  bool busy = false;
  bool uncertain = false;

  @override
  void dispose() {
    for (final controller in [name, address, latitude, longitude]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final repository = ref.read(applicationRepositoryProvider);
    if (!uncertain && (!key.currentState!.validate() || area == null)) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (uncertain) {
        final result = await repository.status();
        if (!mounted) return;
        if (result == ApplicationStatus.approved ||
            result == ApplicationStatus.pending) {
          widget.onSubmitted(Submission.existing);
        } else {
          uncertain = false;
          error = 'Etkin başvuru bulunamadı. Bilgilerinizi kontrol edip yeniden gönderin.';
        }
        return;
      }
      final result = await repository.apply(
        BusinessApplication(
          name: name.text,
          address: address.text,
          category: category!,
          area: area!,
          latitude: coordinate(latitude.text, 90)!,
          longitude: coordinate(longitude.text, 180)!,
        ),
      );
      if (mounted) widget.onSubmitted(result);
    } on ApiError catch (e) {
      if (mounted) {
        uncertain = uncertain || ![400, 401, 403, 422].contains(e.statusCode);
        error = e.userMessage;
      }
    } catch (_) {
      if (mounted) {
        uncertain = true;
        error = 'İşlem sonucu doğrulanamadı.';
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(String label, TextEditingController controller, {int? limit}) =>
      TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        keyboardType: limit == null
            ? TextInputType.text
            : const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
        validator: (value) {
          final text = value?.trim() ?? '';
          if (text.isEmpty || text.contains('\x00')) return 'Bu alan zorunlu.';
          if (limit != null && coordinate(text, limit) == null) {
            return '-$limit ile $limit arasında bir sayı girin.';
          }
          return null;
        },
      );

  @override
  Widget build(BuildContext context) {
    final areas = ref.watch(applicationAreasProvider).asData?.value;
    final canSubmit = uncertain || (areas != null && areas.isNotEmpty);
    return BusinessSection(
      title: 'İşletme başvurusu',
      children: [
        AbsorbPointer(
          absorbing: busy || uncertain,
          child: Form(
            key: key,
            child: Column(
              children: [
                field('İşletme adı', name),
                DropdownButtonFormField<PackageCategory>(
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: [
                    for (final c in PackageCategory.values)
                      DropdownMenuItem(value: c, child: Text(c.label)),
                  ],
                  validator: (value) =>
                      value == null ? 'Kategori seçin.' : null,
                  onChanged: (value) => category = value,
                ),
                AreaField(onSelected: (value) => area = value),
                field('Açık adres', address),
                const SizedBox(height: AppSizes.space2),
                const Text(
                  'İşletmenizin haritadaki gerçek koordinatlarını girin.',
                ),
                field('Enlem', latitude, limit: 90),
                field('Boylam', longitude, limit: 180),
              ],
            ),
          ),
        ),
        if (error != null) Text(error!),
        const SizedBox(height: AppSizes.space2),
        BusinessAction(
          label: busy
              ? 'Kontrol ediliyor…'
              : uncertain
              ? 'Başvuru durumunu kontrol et'
              : 'Başvuruyu gönder',
          onPressed: busy || !canSubmit ? null : submit,
        ),
      ],
    );
  }
}
