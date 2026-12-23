import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/ui/skeleton.dart';
import '../../../../core/theme/app_tokens.dart';
import '../domain/order.dart';
import 'order_cards.dart';
import 'orders_providers.dart';

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myOrdersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Siparişlerim')),
      body: async.when(
        loading: () => const SkeletonList(thumbnail: false),
        error: (e, _) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(e is ApiError ? e.userMessage : 'Siparişler yüklenemedi.'),
            TextButton(
                onPressed: () => ref.invalidate(myOrdersProvider), child: const Text('Tekrar dene')),
          ]),
        ),
        data: (s) => RefreshIndicator(
          onRefresh: () => ref.refresh(myOrdersProvider.future),
          child: s.items.isEmpty
              ? const _Empty()
              : NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.metrics.extentAfter < 400) ref.read(myOrdersProvider.notifier).loadMore();
                    return false;
                  },
                  child: _OrderList(items: s.items, hasMore: s.nextCursor != null),
                ),
        ),
      ),
    );
  }
}

class _OrderList extends StatelessWidget {
  const _OrderList({required this.items, required this.hasMore});
  final List<Order> items;
  final bool hasMore;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    final active = items.where(isAwaitingPickup).toList();
    final unpaid = items.where(isAwaitingPayment).toList();
    final past = items.where((o) => !isAwaitingPickup(o) && !isAwaitingPayment(o)).toList();
    Widget title(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 10),
          child: Text(text, style: t.textTheme.titleMedium),
        );
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
      if (unpaid.isNotEmpty) ...[
        title('Ödeme bekleyen'),
        for (final o in unpaid) PendingPaymentCard(o, key: ValueKey(o.id)),
        const SizedBox(height: 8),
      ],
      if (active.isNotEmpty) ...[
        title('Teslim alınmayı bekleyen'),
        for (final o in active) ActiveOrderCard(o, key: ValueKey(o.id)),
        const SizedBox(height: 8),
      ],
      if (past.isNotEmpty) ...[
        title('Geçmiş'),
        DecoratedBox(
          decoration: BoxDecoration(
            color: palette.receipt,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.kraft.withValues(alpha: 0.6)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(children: [
              for (var i = 0; i < past.length; i++) ...[
                if (i > 0) Divider(height: 1, color: palette.kraft.withValues(alpha: 0.6)),
                OrderHistoryRow(past[i], key: ValueKey(past[i].id)),
              ],
            ]),
          ),
        ),
      ],
      if (hasMore)
        const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
    ]);
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return ListView(padding: const EdgeInsets.all(32), children: [
      const SizedBox(height: 60),
      Center(
        child: ClipOval(
          child: Image.asset('assets/illustrations/bakery.webp', width: 120, height: 120, fit: BoxFit.cover),
        ),
      ),
      const SizedBox(height: 20),
      Text('Henüz siparişin yok.\nİlk paketini kurtarmaya ne dersin?',
          textAlign: TextAlign.center, style: t.textTheme.titleMedium),
      const SizedBox(height: 16),
      Center(
        child: FilledButton(
          onPressed: () => context.go(Routes.home),
          child: const Text('Paketlere göz at'),
        ),
      ),
    ]);
  }
}

