import 'package:flutter/material.dart';

import '../domain/allergen_labels.dart';
import '../domain/package_detail.dart';

/// Paket detayındaki "Genellikle içinde", "Olası alerjenler" ve askı bilgisi.
/// Ayrı widget: harita içermediği için tek başına test edilebilir.
class PackageInfoSection extends StatelessWidget {
  const PackageInfoSection(this.p, {super.key});
  final PackageDetail p;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Genellikle içinde', style: t.textTheme.titleMedium),
        const SizedBox(height: 4),
        if (p.contentHints.isEmpty)
          Text('İşletme içerik ipucu eklemedi.',
              key: const Key('content_hints_empty'), style: t.textTheme.bodyMedium)
        else
          for (final hint in p.contentHints)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('•  '),
                Expanded(child: Text(hint)),
              ]),
            ),
        const SizedBox(height: 4),
        Text('Sürpriz paketin içeriği günün ürünlerine göre değişir.',
            style: t.textTheme.bodySmall),
        const SizedBox(height: 16),
        Text('Olası alerjenler', style: t.textTheme.titleMedium),
        const SizedBox(height: 4),
        if (p.allergens.isEmpty)
          Text('İşletme alerjen bilgisi girmedi.', key: const Key('allergens_empty'))
        else
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final code in p.allergens)
              Chip(
                key: ValueKey('allergen_$code'),
                avatar: const Icon(Icons.warning_amber_rounded, size: 18),
                label: Text(allergenLabel(code)),
              ),
          ]),
        const SizedBox(height: 4),
        // İçerik değişken olduğu için liste kesin değil; sorumluluğu açıkça söylüyoruz.
        Text('Alerjin varsa teslim alırken işletmeye mutlaka sor.',
            style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.error)),
        if (p.suspendable || p.suspendedAvailable > 0) ...[
          const SizedBox(height: 16),
          Card(
            key: const Key('suspended_info'),
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.volunteer_activism_outlined),
              title: Text(p.suspendedAvailable > 0
                  ? 'Bu işletmede askıda ${p.suspendedAvailable} paket bekliyor'
                  : 'Bu işletmede askıda paket yok'),
              subtitle: Text(p.suspendable
                  ? 'Bu paketi başkası için askıya bırakabilirsin.'
                  : 'Bu paket askıya bırakılamaz.'),
            ),
          ),
        ],
      ],
    );
  }
}
