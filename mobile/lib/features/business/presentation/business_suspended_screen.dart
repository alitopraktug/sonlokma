import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_tokens.dart';
import '../navigation/business_destination.dart';
import 'widgets/business_section.dart';

typedef BusinessSuspendedCounts = ({int total, int pending, int used});

class BusinessSuspendedScreen extends StatelessWidget {
  const BusinessSuspendedScreen({super.key, this.counts, this.onRetry});

  final AsyncValue<BusinessSuspendedCounts>? counts;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => BusinessSection(
    title: 'Askı havuzu',
    children: [
      counts?.when(
            skipLoadingOnRefresh: false,
            loading: () => const Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Askı bilgileri yükleniyor',
              ),
            ),
            error: (_, __) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const BusinessNotice(
                  title: 'Askı bilgileri yüklenemedi',
                  message: 'Askı havuzunu yeniden yükleyebilirsin.',
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: AppSizes.space1),
                  BusinessAction(label: 'Tekrar dene', onPressed: onRetry),
                ],
              ],
            ),
            data: (value) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SuspendedMetrics(counts: value),
                if (value.total == 0) ...[
                  const SizedBox(height: AppSizes.space2),
                  const BusinessNotice(
                    title: 'Henüz hareket yok',
                    message: 'Onaylanan bağışlar askı havuzunda görünecek.',
                  ),
                ],
              ],
            ),
          ) ??
          const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SuspendedMetrics(),
              SizedBox(height: AppSizes.space2),
              BusinessNotice(
                title: 'Askı bilgileri henüz kullanılabilir değil',
                message: 'İşletmeye ait askı verileri hazır olduğunda burada görünecek.',
              ),
            ],
          ),
      const SizedBox(height: AppSizes.space2),
      BusinessAction(
        label: 'Paketlere dön',
        secondary: true,
        onPressed: () => context.go(BusinessDestination.packages.path),
      ),
    ],
  );
}

class _SuspendedMetrics extends StatelessWidget {
  const _SuspendedMetrics({this.counts});

  final BusinessSuspendedCounts? counts;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(Theme.of(context).brightness);
    final metrics = {
      'Toplam askı': counts?.total,
      'Havuzda bekleyen': counts?.pending,
      'Askıdan kullanılan': counts?.used,
    };

    return Wrap(
      spacing: AppSizes.space1,
      runSpacing: AppSizes.space1,
      children: [
        for (final entry in metrics.entries)
          Card(
            color: palette.receipt,
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(AppSizes.space2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.value?.toString() ?? '—',
                    semanticsLabel: entry.value == null ? 'Veri yok' : null,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: palette.olive,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(entry.key, style: TextStyle(color: palette.oliveMuted)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
