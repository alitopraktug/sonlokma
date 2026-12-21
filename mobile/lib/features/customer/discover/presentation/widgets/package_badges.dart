import 'package:flutter/material.dart';

import '../../../../../core/theme/app_tokens.dart';
import '../../../../../core/utils/formatters.dart';
import '../../domain/nearby_package.dart';

/// Kartlardaki küçük etiketler. Hepsi paketin gerçek alanlarından türetilir.

/// "%63" indirim damgası.
class DiscountBadge extends StatelessWidget {
  const DiscountBadge(this.percent, {super.key});
  final int percent;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(Theme.of(context).brightness);
    return _Pill(
      color: p.brick,
      child: Text('%$percent',
          style: TextStyle(
              fontFamily: AppFonts.display, fontWeight: FontWeight.w800, color: p.receipt, fontSize: 13)),
    );
  }
}

/// Kraft askı etiketi: işletmenin askı havuzunda bekleyen paket varsa.
class SuspendedTag extends StatelessWidget {
  const SuspendedTag(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(Theme.of(context).brightness);
    return Semantics(
      label: 'Askıda $count paket',
      child: _Pill(
        color: p.kraft,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.volunteer_activism_outlined, size: 14, color: p.olive),
          const SizedBox(width: 4),
          Text('Askıda $count',
              style: TextStyle(fontWeight: FontWeight.w600, color: p.olive, fontSize: 12)),
        ]),
      ),
    );
  }
}

/// Teslim aralığı; kapanışa bir saatten az kaldıysa dakika olarak.
class PickupChip extends StatelessWidget {
  const PickupChip(this.package, {super.key, this.now});
  final NearbyPackage package;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(Theme.of(context).brightness);
    final left = minutesLeft(package, now ?? DateTime.now());
    final urgent = left != null && left <= 60;
    return _Pill(
      color: urgent ? p.olive : p.receipt.withValues(alpha: 0.94),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.schedule, size: 14, color: urgent ? p.cream : p.olive),
        const SizedBox(width: 4),
        Text(
          urgent ? 'Kapanışa $left dk' : Fmt.timeRange(package.pickupStart, package.pickupEnd),
          style: TextStyle(
              fontWeight: FontWeight.w600, fontSize: 12, color: urgent ? p.cream : p.olive),
        ),
      ]),
    );
  }

  /// Teslim başladıysa ve bitmediyse kalan dakika; değilse null.
  static int? minutesLeft(NearbyPackage p, DateTime now) {
    if (now.isBefore(p.pickupStart) || !now.isBefore(p.pickupEnd)) return null;
    return p.pickupEnd.difference(now).inMinutes.clamp(1, 24 * 60);
  }
}

/// "Son 1!" ya da "4 kaldı".
class StockText extends StatelessWidget {
  const StockText(this.quantity, {super.key});
  final int quantity;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final low = quantity <= 2;
    return Text(
      low ? 'Son $quantity!' : '$quantity kaldı',
      style: t.textTheme.labelMedium?.copyWith(
        color: low ? t.colorScheme.error : t.colorScheme.onSurfaceVariant,
        fontWeight: low ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.color, required this.child});
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), child: child),
      );
}
