import 'package:flutter/material.dart';

import '../../../../core/theme/app_tokens.dart';
import '../domain/allergen_labels.dart';
import '../domain/package_detail.dart';
import 'detail_parts.dart';

/// Paket detayındaki "Genellikle içinde", "Olası alerjenler" ve askı paneli.
/// Ayrı widget: harita içermediği için tek başına test edilebilir.
class PackageInfoSection extends StatelessWidget {
  const PackageInfoSection(this.p, {super.key, this.suspendedActions});
  final PackageDetail p;

  /// Askı panelinin altına yerleşen düğmeler (askıya bırak / askıdan al).
  final Widget? suspendedActions;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReceiptSection(
          title: 'Genellikle içinde',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (p.contentHints.isEmpty)
              Text('İşletme içerik ipucu eklemedi.',
                  key: const Key('content_hints_empty'), style: t.textTheme.bodyMedium)
            else
              for (final hint in p.contentHints)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 7, right: 10),
                      child: Icon(Icons.circle, size: 6, color: palette.brick),
                    ),
                    Expanded(child: Text(hint, style: t.textTheme.bodyLarge)),
                  ]),
                ),
            const SizedBox(height: 8),
            Text('Sürpriz paketin içeriği günün ürünlerine göre değişir.',
                style: t.textTheme.bodySmall?.copyWith(color: palette.oliveMuted)),
          ]),
        ),
        const SizedBox(height: 12),
        ReceiptSection(
          title: 'Olası alerjenler',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (p.allergens.isEmpty)
              Text('İşletme alerjen bilgisi girmedi.', key: const Key('allergens_empty'))
            else
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final code in p.allergens)
                  Container(
                    key: ValueKey('allergen_$code'),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: palette.brick.withValues(alpha: 0.5)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.warning_amber_rounded, size: 16, color: palette.brick),
                      const SizedBox(width: 6),
                      Text(allergenLabel(code), style: t.textTheme.labelLarge),
                    ]),
                  ),
              ]),
            const SizedBox(height: 10),
            // İçerik değişken olduğu için liste kesin değil; sorumluluğu açıkça söylüyoruz.
            Text('Alerjin varsa teslim alırken işletmeye mutlaka sor.',
                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.error)),
          ]),
        ),
        if (p.suspendable || p.suspendedAvailable > 0) ...[
          const SizedBox(height: 12),
          Container(
            key: const Key('suspended_info'),
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            decoration: BoxDecoration(color: palette.olive, borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.volunteer_activism_outlined, color: palette.kraft),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                      p.suspendedAvailable > 0
                          ? 'Bu işletmede askıda ${p.suspendedAvailable} paket bekliyor'
                          : 'Bu işletmede askıda paket yok',
                      style: t.textTheme.titleMedium?.copyWith(color: palette.cream)),
                ),
              ]),
              const SizedBox(height: 6),
              Text(
                  p.suspendable
                      ? 'Bu paketi başkası için askıya bırakabilirsin.'
                      : 'Bu paket askıya bırakılamaz.',
                  style: t.textTheme.bodyMedium?.copyWith(color: palette.kraft)),
              if (suspendedActions != null) suspendedActions!,
            ]),
          ),
        ] else if (suspendedActions != null)
          suspendedActions!,
      ],
    );
  }
}
