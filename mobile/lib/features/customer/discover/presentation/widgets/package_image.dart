import 'package:flutter/material.dart';

import '../../domain/nearby_package.dart';

/// Paket görseli. İşletme fotoğraf yüklemediyse ya da fotoğraf açılamazsa
/// işletme türüne uygun illüstrasyon gösterilir; kullanıcı hiçbir zaman boş kutu görmez.
///
/// "Temsili görsel" etiketi gerçekte ne gösterildiğine bağlıdır: illüstrasyona düşüldüyse
/// (adres yok, boş ya da fotoğraf açılamadı) veya işletme fotoğrafı temsili diye işaretlediyse görünür.
class PackageImage extends StatelessWidget {
  const PackageImage({
    super.key,
    required this.url,
    required this.category,
    this.cacheWidth,
    this.representative = false,
    this.showLabel = false,
    this.compactLabel = false,
    this.labelOffset,
  });

  final String? url;
  final BusinessCategory category;

  /// Listede küçük gösterilen görseli tam boy decode etmemek için.
  final int? cacheWidth;

  /// İşletme fotoğrafı temsili diye işaretledi (gerçek paket değil).
  final bool representative;

  /// Gerektiğinde "Temsili görsel" etiketini göster.
  final bool showLabel;

  /// Etiketin sol-alt köşeden uzaklığı (üstüne binen içerik varsa).
  final Offset? labelOffset;

  /// Küçük küçük resimlerde kısa etiket ("Temsili").
  final bool compactLabel;

  static String illustrationFor(BusinessCategory c) => switch (c) {
        BusinessCategory.BAKERY => 'assets/illustrations/bakery.webp',
        BusinessCategory.CAFE => 'assets/illustrations/cafe.webp',
        BusinessCategory.RESTAURANT => 'assets/illustrations/restaurant.webp',
        BusinessCategory.MARKET => 'assets/illustrations/market.webp',
      };

  Widget _labelled(Widget image, {required bool label}) {
    if (!showLabel || !label) return image;
    return Stack(fit: StackFit.expand, children: [
      image,
      Positioned(
          left: labelOffset?.dx ?? (compactLabel ? 4 : 8),
          bottom: labelOffset?.dy ?? (compactLabel ? 4 : 8),
          child: _Label(compact: compactLabel)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final illustration = Image.asset(
      illustrationFor(category),
      key: const Key('package_illustration'),
      fit: BoxFit.cover,
      cacheWidth: cacheWidth,
    );
    final u = url;
    if (u == null || u.isEmpty) return _labelled(illustration, label: true);
    return Image.network(
      u,
      key: const Key('package_photo'),
      fit: BoxFit.cover,
      cacheWidth: cacheWidth,
      // Fotoğraf açılmazsa illüstrasyon gösterilir; bu da temsili bir görseldir.
      errorBuilder: (_, __, ___) => _labelled(illustration, label: true),
      frameBuilder: (_, child, __, ___) => _labelled(child, label: representative),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return DecoratedBox(
      key: const Key('photo_representative'),
      decoration: BoxDecoration(
        color: t.colorScheme.surfaceContainerLowest.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10, vertical: compact ? 2 : 5),
        child: Text(compact ? 'Temsili' : 'Temsili görsel',
            style: (compact ? t.textTheme.labelSmall : t.textTheme.labelMedium)
                ?.copyWith(color: t.colorScheme.onSurface)),
      ),
    );
  }
}
