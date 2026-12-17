import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../presentation/widgets/business_section.dart';
import 'application_models.dart';
import 'application_repository.dart';

class AreaField extends ConsumerWidget {
  const AreaField({super.key, required this.onSelected});
  final ValueChanged<ApplicationArea?> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget retry(String message) => Column(
      children: [
        Text(message),
        BusinessAction(
          label: 'Mahalleleri yenile',
          secondary: true,
          onPressed: () => ref.invalidate(applicationAreasProvider),
        ),
      ],
    );
    return ref
        .watch(applicationAreasProvider)
        .when(
          loading: () => const LinearProgressIndicator(
            semanticsLabel: 'Mahalleler yükleniyor',
          ),
          error: (_, __) => retry('Mahalleler yüklenemedi.'),
          data: (areas) => areas.isEmpty
              ? retry('Kayıtlı mahalle bulunamadı.')
              : DropdownButtonFormField<ApplicationArea>(
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Mahalle'),
                  items: [
                    for (final area in areas)
                      DropdownMenuItem(
                        value: area,
                        child: Text(
                          area.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: onSelected,
                  validator: (area) => area == null ? 'Mahalle seçin.' : null,
                ),
        );
  }
}
