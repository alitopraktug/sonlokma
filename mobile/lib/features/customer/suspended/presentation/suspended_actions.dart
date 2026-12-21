import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../checkout/presentation/checkout_controller.dart' show idempotencyKeyGeneratorProvider;
import '../../package_detail/domain/package_detail.dart';
import '../data/suspended_repository.dart';

/// Paket detayındaki askı düğmeleri. Başarılı istekte kullanıcı sipariş detayına gider:
/// CLAIM orada QR ile teslim alınır, DONATION orada ödenir.
class SuspendedActions extends ConsumerStatefulWidget {
  const SuspendedActions(this.p, {super.key});
  final PackageDetail p;

  @override
  ConsumerState<SuspendedActions> createState() => _SuspendedActionsState();
}

class _SuspendedActionsState extends ConsumerState<SuspendedActions> {
  bool _busy = false;

  /// Sonucu belirsiz istekte (ağ hatası, 5xx) anahtar korunur ve aynı istek aynı anahtarla
  /// yinelenir: sunucu isteği işlemiş olsa bile ikinci kayıt açılmaz. Yalnız kesin sonuçta
  /// (başarı ya da 4xx) sıfırlanır.
  String? _claimKey;
  String? _donateKey;

  /// Belirsiz kalan bağışın adedi. Doluyken adet değiştirilemez; önce o istek netleşir.
  int? _pendingDonateQty;

  /// Sunucu isteği kesin olarak reddetti mi? (Yeni anahtarla yeni istek güvenli.)
  static bool _isDefinitive(ApiError e) =>
      e.statusCode != null && e.statusCode! >= 400 && e.statusCode! < 500;

  String _key(String? current) => current ?? ref.read(idempotencyKeyGeneratorProvider)();

  /// Yeni mesaj eskisini kapatır; art arda denemede kullanıcı güncel sonucu görür.
  void _toast(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _claim() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Askıdan al'),
        content: const Text('Askıdan günde bir paket alabilirsin. Bu paketi ücretsiz almak '
            'istediğine emin misin? Teslimde QR kodunu işletmeye göstereceksin.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(
            key: const Key('claim_confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Askıdan al'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final key = _claimKey = _key(_claimKey);
    try {
      final order = await ref
          .read(suspendedRepositoryProvider)
          .claim(businessId: widget.p.business.id, idempotencyKey: key);
      _claimKey = null;
      if (mounted) context.go(Routes.orderDetail(order.id));
    } on ApiError catch (e) {
      if (_isDefinitive(e)) _claimKey = null;
      if (mounted) _toast(e.userMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _donate() async {
    // Belirsiz bir bağış varken adet sorulmaz: aynı adet ve aynı anahtarla yinelenir.
    final qty = _pendingDonateQty ??
        await showModalBottomSheet<int>(
          context: context,
          showDragHandle: true,
          builder: (_) => DonateSheet(unitPrice: widget.p.price),
        );
    if (qty == null || !mounted) return;
    setState(() => _busy = true);
    final key = _donateKey = _key(_donateKey);
    try {
      final order = await ref
          .read(suspendedRepositoryProvider)
          .donate(packageId: widget.p.id, quantity: qty, idempotencyKey: key);
      _donateKey = null;
      _pendingDonateQty = null;
      // Ödeme sipariş detayındaki "ödemeye devam et" ile yapılır (10 dk rezervasyon).
      if (mounted) context.go(Routes.orderDetail(order.id));
    } on ApiError catch (e) {
      if (_isDefinitive(e)) {
        _donateKey = null;
        _pendingDonateQty = null;
      } else {
        _pendingDonateQty = qty;
      }
      if (mounted) _toast(e.userMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final canDonate = p.suspendable && p.canBuy(DateTime.now());
    final canClaim = p.suspendedAvailable > 0;
    if (!canDonate && !canClaim) return const SizedBox.shrink();
    // Zeytin askı panelinin içinde durur: kraft dolu ve krem çerçeveli düğmeler.
    final palette = AppPalette.of(Theme.of(context).brightness);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        if (canDonate)
          FilledButton.icon(
            key: const Key('donate_button'),
            style: FilledButton.styleFrom(
              backgroundColor: palette.kraft,
              foregroundColor: palette.olive,
              minimumSize: const Size(0, 44),
            ),
            onPressed: _busy ? null : _donate,
            icon: const Icon(Icons.favorite_border),
            label: Text(_pendingDonateQty == null
                ? 'Askıya bırak'
                : 'Bağışı tekrar dene ($_pendingDonateQty)'),
          ),
        if (canClaim)
          OutlinedButton.icon(
            key: const Key('claim_button'),
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.cream,
              side: BorderSide(color: palette.cream.withValues(alpha: 0.7)),
              minimumSize: const Size(0, 44),
            ),
            onPressed: _busy ? null : _claim,
            icon: const Icon(Icons.volunteer_activism_outlined),
            label: const Text('Askıdan al (ücretsiz)'),
          ),
      ]),
    );
  }
}

/// Kaç paket askıya bırakılacak (1–10). Seçilen adedi döndürür; vazgeçilirse null.
class DonateSheet extends StatefulWidget {
  const DonateSheet({super.key, required this.unitPrice});
  final int unitPrice; // kuruş

  @override
  State<DonateSheet> createState() => _DonateSheetState();
}

class _DonateSheetState extends State<DonateSheet> {
  int _qty = 1;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Askıya bırak', style: t.textTheme.titleLarge),
            const SizedBox(height: 4),
            const Text('Bıraktığın paketleri ihtiyacı olan biri ücretsiz alır. '
                'Kimin aldığını göremezsin, kaçının alındığını görürsün.'),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton.outlined(
                key: const Key('donate_minus'),
                tooltip: 'Azalt',
                onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
                icon: const Icon(Icons.remove),
              ),
              SizedBox(
                width: 64,
                child: Text('$_qty',
                    key: const Key('donate_qty'),
                    textAlign: TextAlign.center,
                    style: t.textTheme.headlineMedium),
              ),
              IconButton.outlined(
                key: const Key('donate_plus'),
                tooltip: 'Artır',
                onPressed: _qty < SuspendedRepositoryImpl.maxDonation
                    ? () => setState(() => _qty++)
                    : null,
                icon: const Icon(Icons.add),
              ),
            ]),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('donate_submit'),
              onPressed: () => Navigator.pop(context, _qty),
              child: Text('Ödemeye geç · ${Fmt.kurus(widget.unitPrice * _qty)}'),
            ),
          ],
        ),
      ),
    );
  }
}
