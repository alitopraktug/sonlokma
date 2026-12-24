import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:screen_brightness/screen_brightness.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/notifications/push_events.dart';
import '../../../../core/router/app_router.dart';
import '../domain/order.dart';
import 'delivery_receipt.dart';
import 'orders_providers.dart';
import 'qr_controller.dart';

class QrScreen extends ConsumerStatefulWidget {
  const QrScreen({super.key, required this.orderId});
  final String orderId;

  @override
  ConsumerState<QrScreen> createState() => _QrScreenState();
}

class _QrScreenState extends ConsumerState<QrScreen> with WidgetsBindingObserver {
  StreamSubscription<PushEvent>? _pushSub;
  bool _pickupSignal = false;
  bool _pickupShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Kasadaki okuyucu düşük parlaklıkta QR'ı zor okur.
    _setBrightness(true);
    // Bildirim yalnız "siparişini sor" demektir; orderProvider aynı olayla kendini yeniler.
    _pushSub = ref.read(pushEventBusProvider).stream.listen((e) {
      if (e.type == PushType.orderPickedUp && e.mayChange(widget.orderId)) _pickupSignal = true;
    });
  }

  /// İşletme QR'ı okutunca kullanıcıya haber verir (ekran öylece açık kalmasın).
  /// Teslimi sunucudaki sipariş söyler, bildirim değil; aynı bildirim iki kez gelse de bir kez çıkar.
  void _onOrder(AsyncValue<Order>? prev, AsyncValue<Order> next) {
    if (_pickupShown || next.isLoading) return;
    if (next.valueOrNull?.status != OrderStatus.PICKED_UP) return;
    final before = prev?.valueOrNull?.status;
    if (!_pickupSignal && (before == null || before == OrderStatus.PICKED_UP)) return;
    _pickupShown = true;
    _showPickedUp();
  }

  Future<void> _showPickedUp() async {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.check_circle, size: 48),
        title: const Text('Afiyet olsun!'),
        content: const Text('Paketin teslim edildi. Bir paketi daha israftan kurtardın 🌱'),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Tamam')),
        ],
      ),
    );
    if (mounted) context.go(Routes.orderDetail(widget.orderId));
  }

  @override
  void dispose() {
    _pushSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _setBrightness(false);
    super.dispose();
  }

  Future<void> _setBrightness(bool max) async {
    try {
      max
          ? await ScreenBrightness.instance.setApplicationScreenBrightness(1.0)
          : await ScreenBrightness.instance.resetApplicationScreenBrightness();
    } catch (_) {/* desteklenmeyen platform / test → önemsiz */}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      _setBrightness(true);
      ref.read(qrControllerProvider(widget.orderId).notifier).onResumed();
      // Arka plandayken gelen teslim bildirimi gösterilmez; dönünce sipariş sorulur.
      ref.invalidate(orderProvider(widget.orderId));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(orderProvider(widget.orderId), _onOrder);
    final async = ref.watch(qrControllerProvider(widget.orderId));
    final order = ref.watch(orderProvider(widget.orderId)).valueOrNull;
    final t = Theme.of(context);
    final ticket = async.valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Teslim Fişi'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          // Checkout'tan context.go ile gelindiyse geri yığını yok → siparişlere git.
          onPressed: () => context.canPop() ? context.pop() : context.go(Routes.orders),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ticket == null
              ? (async.hasError
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(async.error is ApiError
                          ? (async.error! as ApiError).userMessage
                          : 'QR kod alınamadı.'),
                      TextButton(
                        onPressed: () => ref.invalidate(qrControllerProvider(widget.orderId)),
                        child: const Text('Tekrar dene'),
                      ),
                    ])
                  : const CircularProgressIndicator())
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  // Sipariş detayı yüklenmezse (bekleme ya da hata) QR ve kısa kod yine görünsün.
                  order == null
                      ? _PlainQr(ticket: ticket)
                      : DeliveryReceipt(order: order, ticket: ticket),
                  const SizedBox(height: 12),
                  Text('Fişi işletmedeki görevliye okut.', style: t.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text('Kod güvenlik için otomatik yenilenir ve tek kullanımlıktır.',
                      textAlign: TextAlign.center, style: t.textTheme.bodySmall),
                  if (async.hasError)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text('Kod yenilenemedi, tekrar deneniyor…',
                          style: TextStyle(color: t.colorScheme.error)),
                    ),
                ]),
        ),
      ),
    );
  }
}

/// Sipariş detayı gelmediğinde kullanılan sade görünüm: teslim için QR ve kısa kod yeterli.
class _PlainQr extends StatelessWidget {
  const _PlainQr({required this.ticket});
  final QrTicket ticket;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.all(12),
          child: QrImageView(key: const Key('qr_image'), data: ticket.token, size: 220),
        ),
        const SizedBox(height: 12),
        SelectableText(ticket.shortCode,
            key: const Key('qr_short_code'),
            style: Theme.of(context).textTheme.headlineSmall),
      ]);
}
