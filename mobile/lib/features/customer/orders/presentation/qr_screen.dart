import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:screen_brightness/screen_brightness.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/notifications/push_events.dart';
import '../../../../core/router/app_router.dart';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Kasadaki okuyucu düşük parlaklıkta QR'ı zor okur.
    _setBrightness(true);
    // İşletme QR'ı okuttuğu an kullanıcıya haber ver (ekran öylece açık kalmasın).
    _pushSub = ref.read(pushEventBusProvider).stream.listen((e) {
      if (e.type == PushType.orderPickedUp && e.orderId == widget.orderId) _onPickedUp();
    });
  }

  Future<void> _onPickedUp() async {
    if (!mounted) return;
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
          ? await ScreenBrightness().setScreenBrightness(1.0)
          : await ScreenBrightness().resetScreenBrightness();
    } catch (_) {/* desteklenmeyen platform / test → önemsiz */}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      _setBrightness(true);
      ref.read(qrControllerProvider(widget.orderId).notifier).onResumed();
    }
  }

  @override
  Widget build(BuildContext context) {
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
                  // Sipariş bilgisi gelene kadar fiş yerine bekleme; fiş yarım görünmesin.
                  order == null
                      ? const CircularProgressIndicator()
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
