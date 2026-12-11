import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/theme/app_tokens.dart';
import '../../domain/nearby_package.dart';
import '../providers/discover_filter_provider.dart';
import 'neighborhood_sheet.dart';
import 'package_badges.dart';
import 'package_image.dart';

/// Keşfet vitrininin üst bölümleri. Gösterilen her sayı yüklenen paketlerden hesaplanır.

/// Saate göre selamlama ve mahalle satırı.
class DiscoverGreeting extends ConsumerWidget {
  const DiscoverGreeting({super.key, required this.now});
  final DateTime now;

  static String greetingFor(int hour) => switch (hour) {
        >= 5 && < 12 => 'Günaydın',
        >= 12 && < 17 => 'İyi günler',
        >= 17 && < 22 => 'İyi akşamlar',
        _ => 'İyi geceler',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    final neighborhood = ref.watch(discoverFilterProvider.select((f) => f.neighborhood));
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          key: const Key('home_neighborhood'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => NeighborhoodSheet.show(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(neighborhood == null ? Icons.near_me_outlined : Icons.place_outlined,
                  size: 18, color: palette.brick),
              const SizedBox(width: 6),
              Text(neighborhood?.label ?? 'Konumuna yakın',
                  style: t.textTheme.labelLarge?.copyWith(color: palette.olive)),
              Icon(Icons.keyboard_arrow_down, size: 18, color: palette.olive),
            ]),
          ),
        ),
        const SizedBox(height: 4),
        Text('${greetingFor(now.hour)},\nbugün neyi kurtarıyoruz?',
            style: t.textTheme.headlineSmall?.copyWith(height: 1.15)),
      ]),
    );
  }
}

/// Askıda paket varsa görünen şerit; dokununca yalnız askılı işletmeler süzülür.
class SuspendedStrip extends ConsumerWidget {
  const SuspendedStrip({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    final on = ref.watch(discoverFilterProvider.select((f) => f.suspendedOnly));
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Material(
        color: palette.olive,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: const Key('suspended_strip'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => ref.read(discoverFilterProvider.notifier).setSuspendedOnly(!on),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(children: [
              Icon(Icons.volunteer_activism_outlined, color: palette.kraft),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Listedeki işletmelerde askıda $count paket',
                      style: t.textTheme.titleMedium?.copyWith(color: palette.cream)),
                  Text(
                      on
                          ? 'Askılı işletmeler gösteriliyor. Tümüne dönmek için dokun.'
                          : 'İhtiyacın varsa ücretsiz al, yoksa bir paket de sen bırak.',
                      style: t.textTheme.bodySmall?.copyWith(color: palette.kraft)),
                ]),
              ),
              Icon(on ? Icons.close : Icons.chevron_right, color: palette.cream),
            ]),
          ),
        ),
      ),
    );
  }
}

/// İllüstrasyonlu kategori seçimi; mevcut kategori filtresine bağlı.
class CategoryStrip extends ConsumerWidget {
  const CategoryStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(discoverFilterProvider.select((f) => f.category));
    final notifier = ref.read(discoverFilterProvider.notifier);
    return SizedBox(
      height: 96,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final c in BusinessCategory.values)
            _CategoryTile(
              category: c,
              selected: selected == c,
              onTap: () => notifier.setCategory(selected == c ? null : c),
            ),
        ],
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category, required this.selected, required this.onTap});
  final BusinessCategory category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          key: Key('category_${category.name}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Column(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 64,
              height: 64,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: selected ? palette.brick : Colors.transparent, width: 2.5),
              ),
              child: ClipOval(
                child: Image.asset(PackageImage.illustrationFor(category),
                    fit: BoxFit.cover, cacheWidth: 160),
              ),
            ),
            const SizedBox(height: 6),
            Text(category.label,
                style: t.textTheme.labelMedium?.copyWith(
                    color: selected ? palette.brick : palette.olive,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
          ]),
        ),
      ),
    );
  }
}

/// Bölüm başlığı: büyük başlık ve isteğe bağlı açıklama.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: t.textTheme.titleLarge),
        if (subtitle != null)
          Text(subtitle!,
              style: t.textTheme.bodySmall
                  ?.copyWith(color: AppPalette.of(t.brightness).oliveMuted)),
      ]),
    );
  }
}

/// Teslimi başlamış ve bir saatten az kalmış paketler, en acil olan önde.
List<NearbyPackage> closingSoon(List<NearbyPackage> items, DateTime now) {
  final list = items.where((p) {
    final left = PickupChip.minutesLeft(p, now);
    return left != null && left <= 60;
  }).toList()
    ..sort((a, b) => a.pickupEnd.compareTo(b.pickupEnd));
  return list;
}
