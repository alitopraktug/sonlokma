import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/utils/formatters.dart';
import '../../discover/presentation/providers/nearby_provider.dart';
import '../../package_detail/data/package_detail_repository_impl.dart';
import '../../orders/presentation/orders_providers.dart';
import 'checkout_parts.dart';
import 'checkout_controller.dart';
import 'payment_webview_screen.dart';
import 'reservation_countdown.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key, required this.packageId});
  final String packageId;

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  CheckoutController get _ctrl => ref.read(checkoutControllerProvider(widget.packageId).notifier);

  @override
  void initState() {
    super.initState();
    // Ekran açılır açılmaz rezerve et: stok yarışında saniyeler önemli.
    WidgetsBinding.instance.addPostFrameCallback((_) => _ctrl.reserve());
  }

  Future<void> _pay() async {
    final url = await _ctrl.createPaymentUrl();
    if (url == null || !mounted) return;
    final result = await ref.read(paymentLauncherProvider)(context, url);
    if (!mounted) return;
    final state = ref.read(checkoutControllerProvider(widget.packageId));
    if (state is CheckoutReserved && state.order.isBankTransfer) {
      // Havale dakikalar sürer; sayfa nasıl kapanırsa kapansın sipariş detayında beklenir.
      ref.invalidate(myOrdersProvider);
      context.go(Routes.orderDetail(state.order.id));
      return;
    }
    await _ctrl.confirmPayment(result);
  }

  @override
  Widget build(BuildContext context) {
    final provider = checkoutControllerProvider(widget.packageId);
    final state = ref.watch(provider);

    ref.listen(provider, (_, next) {
      if (next is CheckoutPaid) {
        context.go(Routes.orderQr(next.order.id)); // geri tuşu ödeme ekranına dönmesin
      }
      if (next is CheckoutSoldOut || next is CheckoutExpired) {
        // Stok değişti → harita/liste ve detay bayat.
        ref.invalidate(nearbyProvider);
        ref.invalidate(packageDetailProvider(widget.packageId));
      }
    });

    final busy = state is CheckoutReserving || state is CheckoutConfirming;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Ödeme'), automaticallyImplyLeading: !busy),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: KeyedSubtree(key: ValueKey(state.runtimeType), child: _content(state)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(CheckoutState s) => switch (s) {
        CheckoutIdle(:final error) when error != null => CheckoutResult(
            icon: Icons.wifi_off,
            title: error.userMessage,
            primary: ('Tekrar dene', _ctrl.reserve),
          ),
        CheckoutIdle() || CheckoutReserving() =>
          const CheckoutBusy('Paket senin için ayrılıyor…'),
        CheckoutReserved(:final order, :final openingPayment, :final error) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(children: [
                  ReservationCountdown(
                    expiresAt: order.reservationExpiresAt,
                    onExpired: _ctrl.markExpired,
                    total: order.reservationExpiresAt.difference(order.createdAt),
                  ),
                  const SizedBox(height: 24),
                  CheckoutSummary(
                      packageId: widget.packageId, quantity: order.quantity, total: order.totalPrice),
                  const SizedBox(height: 12),
                  PaymentTrustNote(bankTransfer: order.isBankTransfer),
                ]),
              ),
              const SizedBox(height: 12),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(error.userMessage,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              FilledButton.icon(
                key: const Key('pay_button'),
                onPressed: openingPayment ? null : _pay,
                icon: openingPayment
                    ? const SizedBox.square(
                        dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.lock_outline),
                label: Text(
                    '${order.isBankTransfer ? 'Havale bilgilerini aç' : 'Ödemeye geç'} · ${Fmt.kurus(order.totalPrice)}'),
              ),
            ],
          ),
        CheckoutConfirming() => const CheckoutBusy('Ödemen doğrulanıyor…\nBu birkaç saniye sürebilir.'),
        CheckoutPaid() => const CheckoutBusy('Ödeme alındı!'),
        CheckoutUnconfirmed(:final order) => CheckoutResult(
            icon: Icons.hourglass_top,
            title: 'Ödemen henüz doğrulanmadı',
            body: 'Bankadan onay gecikiyor olabilir. Ödeme tamamlandığında bildirim alacaksın; '
                'siparişini "Siparişlerim"den de takip edebilirsin.',
            primary: ('Tekrar kontrol et', () => _ctrl.confirmPayment(PaymentWebResult.completed)),
            secondary: ('Siparişlerime git', () => context.go(Routes.orderDetail(order.id))),
          ),
        CheckoutSoldOut() => CheckoutResult(
            icon: Icons.sentiment_dissatisfied_outlined,
            title: const ApiError(code: ApiErrorCode.outOfStock).userMessage,
            body: 'Yakınındaki diğer paketlere göz atabilirsin.',
            primary: ('Diğer paketler', () => context.go(Routes.home)),
          ),
        CheckoutExpired() => CheckoutResult(
            icon: Icons.timer_off_outlined,
            title: const ApiError(code: ApiErrorCode.reservationExpired).userMessage,
            primary: ('Tekrar dene', _ctrl.reserve),
            secondary: ('Vazgeç', () => context.pop()),
          ),
      };
}
