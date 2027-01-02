import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../domain/order.dart';

/// Teslim alınmayı bekleyen sipariş mi? Bağış ödendiğinde askıya gider, kullanıcı teslim almaz.
bool isAwaitingPickup(Order o) => o.status == OrderStatus.PAID && o.type != OrderType.DONATION;

/// Ödemesi beklenen sipariş; süresi dolunca sunucu EXPIRED döner ve geçmişe geçer.
bool isAwaitingPayment(Order o) => o.status == OrderStatus.PENDING_PAYMENT;

/// Listedeki sipariş türü notu (satın alma için yok).
String? orderTypeNote(OrderType type) => switch (type) {
      OrderType.PURCHASE => null,
      OrderType.DONATION => 'Askıya bıraktın',
      OrderType.CLAIM => 'Askıdan aldın',
    };

/// Bağış ödendiğinde paket askıya geçer; "teslim bekliyor" demek yanıltır.
String statusText(Order o) =>
    o.type == OrderType.DONATION && o.status == OrderStatus.PAID ? 'Askıda' : o.status.label;

/// Bekleyen teslim: zeytin kart, teslim aralığı ve fişe giden büyük düğme.
class ActiveOrderCard extends StatelessWidget {
  const ActiveOrderCard(this.o, {super.key});
  final Order o;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: palette.olive,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => context.push(Routes.orderDetail(o.id)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(o.businessName ?? 'İşletme',
                  style: t.textTheme.labelLarge?.copyWith(color: palette.kraft)),
              const SizedBox(height: 2),
              Text(o.packageTitle ?? 'Sürpriz paket',
                  style: t.textTheme.titleLarge?.copyWith(color: palette.cream)),
              const SizedBox(height: 8),
              Row(children: [
                Icon(Icons.schedule, size: 16, color: palette.kraft),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    o.pickupStart != null && o.pickupEnd != null
                        ? 'Teslim ${Fmt.timeRange(o.pickupStart!, o.pickupEnd!)}'
                        : o.status.label,
                    style: t.textTheme.bodyMedium?.copyWith(color: palette.cream),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              FilledButton.icon(
                key: ValueKey('show_receipt_${o.id}'),
                style: FilledButton.styleFrom(
                  backgroundColor: palette.kraft,
                  foregroundColor: palette.olive,
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () => context.push(Routes.orderQr(o.id)),
                icon: const Icon(Icons.qr_code_2),
                label: const Text('Teslim fişini göster'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Ödeme bekleyen sipariş: tutar, son saat ve kaldığı yerden devam düğmesi.
class PendingPaymentCard extends StatelessWidget {
  const PendingPaymentCard(this.o, {super.key});
  final Order o;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    void open() => context.push(Routes.orderDetail(o.id));
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: palette.receipt,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: palette.brick),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(o.packageTitle ?? 'Sürpriz paket', style: t.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              '${Fmt.kurus(o.totalPrice)} · ${DateFormat('HH:mm').format(o.reservationExpiresAt)} saatine kadar öde',
              style: t.textTheme.bodyMedium?.copyWith(color: palette.oliveMuted),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: ValueKey('continue_payment_${o.id}'),
              onPressed: open,
              child: const Text('Ödemeye devam et'),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Geçmiş sipariş satırı: durum simgesi, paket, işletme · tarih · tür, tutar.
class OrderHistoryRow extends StatelessWidget {
  const OrderHistoryRow(this.o, {super.key});
  final Order o;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    final note = orderTypeNote(o.type);
    return InkWell(
      onTap: () => context.push(Routes.orderDetail(o.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: palette.receipt, shape: BoxShape.circle,
                border: Border.all(color: palette.kraft.withValues(alpha: 0.7))),
            child: Center(child: StatusIcon(o.status)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(o.packageTitle ?? 'Sürpriz paket',
                  style: t.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(
                [
                  if (o.businessName != null) o.businessName!,
                  statusText(o),
                  DateFormat('d MMM HH:mm', 'tr_TR').format(o.createdAt),
                ].join(' · '),
                style: t.textTheme.bodySmall?.copyWith(color: palette.oliveMuted),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (note != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(note,
                      style: t.textTheme.labelSmall?.copyWith(color: palette.brick, fontWeight: FontWeight.w600)),
                ),
            ]),
          ),
          const SizedBox(width: 8),
          Text(o.totalPrice == 0 ? 'Ücretsiz' : Fmt.kurus(o.totalPrice),
              style: TextStyle(fontFamily: AppFonts.mono, fontWeight: FontWeight.w600, color: palette.olive)),
        ]),
      ),
    );
  }
}

class StatusIcon extends StatelessWidget {
  const StatusIcon(this.status, {super.key});
  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final (icon, color) = switch (status) {
      OrderStatus.PENDING_PAYMENT => (Icons.hourglass_top, c.tertiary),
      OrderStatus.PAID => (Icons.qr_code_2, c.primary),
      OrderStatus.PICKED_UP => (Icons.check_circle, c.secondary),
      OrderStatus.EXPIRED => (Icons.timer_off_outlined, c.outline),
      OrderStatus.CANCELLED => (Icons.cancel_outlined, c.error),
    };
    return Icon(icon, color: color, size: 20);
  }
}
