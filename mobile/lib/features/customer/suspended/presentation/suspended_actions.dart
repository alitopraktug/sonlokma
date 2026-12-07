import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/router/app_router.dart';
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

  /// Ağ hatasında aynı anahtarla tekrar denenir (sunucu ikinci kayıt açmaz);
  /// kesin bir sonuçta (başarı ya da 409) sıfırlanır.
  String? _claimKey;

  String _key(String? current) => current ?? ref.read(idempotencyKeyGeneratorProvider)();

  void _toast(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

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
      if (e.statusCode != null) _claimKey = null; // sunucu cevap verdi, tekrar denemede yeni istek
      if (mounted) _toast(e.userMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    if (p.suspendedAvailable <= 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: OutlinedButton.icon(
        key: const Key('claim_button'),
        onPressed: _busy ? null : _claim,
        icon: const Icon(Icons.volunteer_activism_outlined),
        label: const Text('Askıdan al (ücretsiz)'),
      ),
    );
  }
}
