import 'package:flutter/material.dart';

import '../../domain/nearby_package.dart';

/// Paket görseli. İşletme fotoğraf yüklemediyse ya da fotoğraf açılamazsa
/// işletme türüne uygun illüstrasyon gösterilir; kullanıcı hiçbir zaman boş kutu görmez.
class PackageImage extends StatelessWidget {
  const PackageImage({super.key, required this.url, required this.category, this.cacheWidth});

  final String? url;
  final BusinessCategory category;

  /// Listede küçük gösterilen görseli tam boy decode etmemek için.
  final int? cacheWidth;

  static String illustrationFor(BusinessCategory c) => switch (c) {
        BusinessCategory.BAKERY => 'assets/illustrations/bakery.webp',
        BusinessCategory.CAFE => 'assets/illustrations/cafe.webp',
        BusinessCategory.RESTAURANT => 'assets/illustrations/restaurant.webp',
        BusinessCategory.MARKET => 'assets/illustrations/market.webp',
      };

  @override
  Widget build(BuildContext context) {
    final illustration = Image.asset(
      illustrationFor(category),
      key: const Key('package_illustration'),
      fit: BoxFit.cover,
      cacheWidth: cacheWidth,
    );
    final u = url;
    if (u == null || u.isEmpty) return illustration;
    return Image.network(
      u,
      key: const Key('package_photo'),
      fit: BoxFit.cover,
      cacheWidth: cacheWidth,
      errorBuilder: (_, __, ___) => illustration,
    );
  }
}
