import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../checkout/presentation/payment_webview_screen.dart';
import '../../checkout/presentation/reservation_countdown.dart';
import '../data/orders_repository_impl.dart';
import '../domain/order.dart';
import 'orders_providers.dart';

/// Havale beklenirken sipariş detayının üstünde durur: tutar, kalan süre ve ne yapılacağı.
/// Durum yalnız sunucudan gelir: açıkken 15 sn'de bir ve uygulamaya dönünce sorulur.
/// Sipariş PENDING_PAYMENT'tan çıkınca detay yenilenir, panel kalkar (QR yalnız PAID'de).
class AwaitingTransferPanel extends ConsumerStatefulWidget {
  const AwaitingTransferPanel({super.key, required this.order, this.now = DateTime.now});
  final Order order;
  final DateTime Function() now;

  static const checkInterval = Duration(seconds: 15);

  @override
  ConsumerState<AwaitingTransferPanel> createState() => _AwaitingTransferPanelState();
}

class _AwaitingTransferPanelState extends ConsumerState<AwaitingTransferPanel> {
  late final Timer _timer;
  late final AppLifecycleListener _lifecycle;
  late bool _expired = !widget.order.reservationExpiresAt.isAfter(widget.now());
  bool _checking = false;
  bool _opening = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(AwaitingTransferPanel.checkInterval, (_) => _check());
    _lifecycle = AppLifecycleListener(onResume: _check);
  }

  @override
  void dispose() {
    _timer.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check({bool manual = false}) async {
    if (_checking) return;
    setState(() => _checking = true);
    String? message;
    try {
      final latest = await ref.read(ordersRepositoryProvider).getOrder(widget.order.id);
      if (!mounted) return;
      if (latest.status != OrderStatus.PENDING_PAYMENT) {
        ref.invalidate(orderProvider(widget.order.id));
        ref.invalidate(myOrdersProvider);
      } else if (manual) {
        message = 'Havalen henüz görünmüyor. Bankaların işlemesi birkaç dakika sürebilir.';
      }
    } on ApiError catch (e) {
      message = '${e.userMessage} Siparişin duruyor, bağlantı gelince tekrar bakacağız.';
    }
    if (!mounted) return;
    setState(() {
      _checking = false;
      _message = message;
    });
  }

  Future<void> _openTransferPage() async {
    if (_opening) return;
    setState(() {
      _opening = true;
      _message = null;
    });
    try {
      final url = await ref.read(ordersRepositoryProvider).startCheckout(widget.order.id);
      if (!mounted) return;
      await ref.read(paymentLauncherProvider)(context, url);
      if (mounted) unawaited(_check());
    } on ApiError catch (e) {
      if (!mounted) return;
      // Sunucu açık bir ödeme varken ikinci sayfa vermez (409): havale yapılmış olabilir.
      setState(() => _message = e.statusCode == 409
          ? 'Havale sayfası şu an açılamıyor. Havaleni yaptıysan tekrar gönderme, onayı burada bekle.'
          : e.userMessage);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  void _onExpired() {
    setState(() => _expired = true);
    _check();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    final o = widget.order;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_expired)
          const LateTransferNote()
        else ...[
          ReservationCountdown(
            expiresAt: o.reservationExpiresAt,
            total: o.reservationExpiresAt.difference(o.createdAt),
            now: widget.now,
            onExpired: _onExpired,
          ),
          const SizedBox(height: 20),
          Text('Göndereceğin tutar: ${Fmt.kurus(o.totalPrice)}',
              textAlign: TextAlign.center, style: t.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Havale sayfasındaki hesap bilgilerini, sayfayı kapatmadan önce kopyala. '
            'Tutarı değiştirmeden bankandan gönder. Onay gelince burası kendiliğinden güncellenir.',
            textAlign: TextAlign.center,
            style: t.textTheme.bodyMedium?.copyWith(color: palette.oliveMuted),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('open_transfer'),
            onPressed: _opening ? null : _openTransferPage,
            child: const Text('Havale bilgilerini aç'),
          ),
        ],
        const SizedBox(height: 8),
        TextButton(
          key: const Key('check_transfer'),
          onPressed: _checking ? null : () => _check(manual: true),
          child: Text(_checking ? 'Kontrol ediliyor…' : 'Ödemeyi kontrol et'),
        ),
        if (_message case final message?)
          Text(message, key: const Key('transfer_message'), textAlign: TextAlign.center),
      ]),
    );
  }
}

/// Süresi dolan havale siparişi. "Ücret alınmadı" DEMİYORUZ: havale yolda olabilir.
class LateTransferNote extends StatelessWidget {
  const LateTransferNote({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(
          'Ödeme süresi doldu ve paket serbest kaldı. Artık havale yapma. '
          'Süre dolduktan sonra ulaşan havale siparişi onaylamaz.',
          textAlign: TextAlign.center,
        ),
      );
}
