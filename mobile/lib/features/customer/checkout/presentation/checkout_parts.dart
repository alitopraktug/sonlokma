import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../discover/presentation/widgets/package_image.dart';
import '../../package_detail/data/package_detail_repository_impl.dart';
import '../../package_detail/presentation/detail_parts.dart';

/// Ödeme ekranındaki fiş: paket, teslim, fiyat dökümü ve toplam.
class CheckoutSummary extends ConsumerWidget {
  const CheckoutSummary({super.key, required this.packageId, required this.quantity, required this.total});
  final String packageId;

  /// Siparişin kayıtlı adedi ve tutarı; paketin güncel fiyatından türetilmez.
  final int quantity;
  final int total;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(packageDetailProvider(packageId)).valueOrNull;
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    // İndirim yalnız sipariş, paketin şu anki fiyatıyla verilmişse gösterilir; fiyat sonradan
    // değiştiyse normal fiyat bilinmez ve yanlış indirim göstermek yerine yalnız toplam yazılır.
    final priceUnchanged = p != null && p.price * quantity == total;
    final normal = priceUnchanged ? p.originalPrice * quantity : null;
    return ReceiptSection(
      title: 'Sipariş özeti',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (p != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox.square(
                dimension: 56,
                child: PackageImage(url: p.imageUrl, category: p.business.category, cacheWidth: 168),
              ),
            ),
          if (p != null) const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p?.title ?? 'Sürpriz paket', style: t.textTheme.titleMedium),
              if (p != null)
                Text('${p.business.name} · Teslim ${Fmt.timeRange(p.pickupStart, p.pickupEnd)}',
                    style: t.textTheme.bodySmall?.copyWith(color: palette.oliveMuted)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        if (normal != null && normal > total) ...[
          _Line('Normal fiyat${quantity > 1 ? ' ($quantity adet)' : ''}', Fmt.kurus(normal)),
          _Line('SonLokma indirimi', '−${Fmt.kurus(normal - total)}', color: palette.brick),
          const Divider(height: 20),
        ],
        if (normal == null && quantity > 1) _Line('Adet', '$quantity'),
        _Line('Toplam', Fmt.kurus(total), bold: true),
      ]),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.bold = false, this.color});
  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontFamily: AppFonts.mono,
      fontWeight: bold ? FontWeight.w600 : FontWeight.w500,
      fontSize: bold ? 16 : 14,
      color: color ?? AppPalette.of(Theme.of(context).brightness).olive,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(label, style: style)),
        Text(value, style: style),
      ]),
    );
  }
}

/// Ödemenin nerede yapıldığını açıkça söyleyen not.
class PaymentTrustNote extends StatelessWidget {
  const PaymentTrustNote({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(Icons.verified_user_outlined, size: 18, color: palette.oliveMuted),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
            'Ödeme iyzico\'nun güvenli sayfasında yapılır; kart bilgilerin SonLokma\'da saklanmaz.',
            style: t.textTheme.bodySmall?.copyWith(color: palette.oliveMuted)),
      ),
    ]);
  }
}

/// İşlem sürerken: kraft halkalı bekleme.
class CheckoutBusy extends StatelessWidget {
  const CheckoutBusy(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox.square(
          dimension: 56,
          child: CircularProgressIndicator(strokeWidth: 5, color: palette.brick, backgroundColor: palette.kraft),
        ),
        const SizedBox(height: 20),
        Text(text, textAlign: TextAlign.center, style: t.textTheme.titleMedium),
      ]),
    );
  }
}

/// Sonuç: simge, başlık, açıklama ve en fazla iki eylem.
class CheckoutResult extends StatelessWidget {
  const CheckoutResult({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    required this.primary,
    this.secondary,
  });
  final IconData icon;
  final String title;
  final String? body;
  final (String, VoidCallback) primary;
  final (String, VoidCallback)? secondary;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(color: palette.kraft.withValues(alpha: 0.5), shape: BoxShape.circle),
            child: Icon(icon, size: 40, color: palette.olive),
          ),
        ),
        const SizedBox(height: 20),
        Text(title, textAlign: TextAlign.center, style: t.textTheme.titleLarge),
        if (body != null) ...[
          const SizedBox(height: 8),
          Text(body!,
              textAlign: TextAlign.center, style: t.textTheme.bodyMedium?.copyWith(color: palette.oliveMuted)),
        ],
        const SizedBox(height: 28),
        FilledButton(onPressed: primary.$2, child: Text(primary.$1)),
        if (secondary != null) ...[
          const SizedBox(height: 8),
          TextButton(onPressed: secondary!.$2, child: Text(secondary!.$1)),
        ],
      ]),
    );
  }
}
