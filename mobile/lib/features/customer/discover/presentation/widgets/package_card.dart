import 'package:flutter/material.dart';

import '../../../../../core/theme/app_tokens.dart';
import '../../../../../core/utils/formatters.dart';
import '../../domain/nearby_package.dart';
import 'package_badges.dart';
import 'package_image.dart';

/// Listedeki büyük kart: üstte görsel ve rozetler, altta işletme, paket ve fiyat.
class PackageCard extends StatelessWidget {
  const PackageCard({super.key, required this.package, required this.onTap, this.now});
  final NearbyPackage package;
  final VoidCallback onTap;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final p = package;
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSizes.space2),
      child: Material(
        color: palette.receipt,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: palette.kraft.withValues(alpha: 0.6)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(fit: StackFit.expand, children: [
                PackageImage(
                  url: p.imageUrl,
                  category: p.category,
                  cacheWidth: 720,
                  representative: p.photoIsRepresentative,
                  showLabel: true,
                  labelOffset: const Offset(12, 48),
                ),
                Positioned(left: 12, top: 12, child: DiscountBadge(p.discountPercent)),
                if (p.suspendedAvailable > 0)
                  Positioned(right: 12, top: 12, child: SuspendedTag(p.suspendedAvailable)),
                Positioned(left: 12, bottom: 12, child: PickupChip(p, now: now)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  [
                    p.businessName,
                    p.category.label,
                    if (p.distanceMeters != null) Fmt.distance(p.distanceMeters!),
                  ].join(' · '),
                  style: t.textTheme.bodySmall?.copyWith(color: palette.oliveMuted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(p.title,
                    style: t.textTheme.titleLarge?.copyWith(fontSize: 19),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 10),
                _PriceRow(p),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// "Kapanmak üzere" şeridindeki dar kart.
class PackageCardCompact extends StatelessWidget {
  const PackageCardCompact({super.key, required this.package, required this.onTap, this.now});
  final NearbyPackage package;
  final VoidCallback onTap;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final p = package;
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    return SizedBox(
      width: 212,
      child: Material(
        color: palette.receipt,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: palette.kraft.withValues(alpha: 0.6)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 112,
              child: Stack(fit: StackFit.expand, children: [
                PackageImage(
                  url: p.imageUrl,
                  category: p.category,
                  cacheWidth: 424,
                  representative: p.photoIsRepresentative,
                  showLabel: true,
                  compactLabel: true,
                ),
                Positioned(left: 8, bottom: 8, child: PickupChip(p, now: now)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.businessName,
                    style: t.textTheme.bodySmall?.copyWith(color: palette.oliveMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                Text(p.title,
                    style: t.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 6),
                _PriceRow(p, compact: true),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow(this.p, {this.compact = false});
  final NearbyPackage p;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    // Büyük yazı boyutunda taşmasın: sol grup sığmazsa küçülür, stok her zaman sağda görünür.
    return Row(children: [
      Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(Fmt.kurus(p.price),
                  style: TextStyle(
                      fontFamily: AppFonts.display,
                      fontWeight: FontWeight.w800,
                      fontSize: compact ? 18 : 22,
                      color: palette.brick)),
              if (!compact) ...[
                const SizedBox(width: 8),
                Text(Fmt.kurus(p.originalPrice),
                    style: t.textTheme.bodySmall?.copyWith(
                        color: palette.oliveMuted, decoration: TextDecoration.lineThrough)),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(width: 8),
      StockText(p.availableQuantity),
    ]);
  }
}
