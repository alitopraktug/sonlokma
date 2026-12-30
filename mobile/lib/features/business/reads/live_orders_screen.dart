import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_tokens.dart';
import '../navigation/business_destination.dart';
import '../presentation/widgets/business_section.dart';
import 'read_body.dart';
import 'read_models.dart';
import 'read_repository.dart';

class LiveOrdersScreen extends ConsumerWidget {
  const LiveOrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(businessOrdersProvider);
    void refresh() {
      ref.invalidate(orderCursorProvider);
      ref.invalidate(businessOrdersProvider);
    }

    return BusinessSection(
      title: 'Canlı siparişler',
      children: [
        BusinessAction(
          label: 'Listeyi yenile',
          secondary: true,
          onPressed: result.isLoading ? null : refresh,
        ),
        const SizedBox(height: AppSizes.space2),
        ReadBody<PickupPage>(
          result: result,
          retry: refresh,
          render: (page) => Column(
            children: [
              if (page.items.isEmpty)
                const BusinessNotice(
                  title: 'Sipariş yok',
                  message: 'Teslim edilecek siparişler burada görünür.',
                ),
              for (final order in page.items) _OrderCard(order),
              if (page.next != null)
                BusinessAction(
                  label: 'Sonraki sayfa',
                  secondary: true,
                  onPressed: () {
                    ref.read(orderCursorProvider.notifier).state = page.next;
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard(this.order);
  final PickupOrder order;

  @override
  Widget build(BuildContext context) {
    final end = order.pickupEnd.toLocal();
    final labels = MaterialLocalizations.of(context);
    final time = labels.formatTimeOfDay(
      TimeOfDay.fromDateTime(end),
      alwaysUse24HourFormat: true,
    );
    final colors = AppPalette.of(Theme.of(context).brightness);
    return Card(
      color: colors.receipt,
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.space2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Teslim bekliyor',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: colors.olive),
            ),
            Text(
              '${order.claimed ? "Askıdan" : "Satış"} · ${order.quantity} paket',
            ),
            Text('Son teslim · ${labels.formatShortDate(end)} $time'),
            Text('Sipariş · ${order.id}'),
            Text('Paket · ${order.packageId}'),
            BusinessAction(
              label: 'QR okut',
              onPressed: () => context.go(BusinessDestination.qr.path),
            ),
          ],
        ),
      ),
    );
  }
}
