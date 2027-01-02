import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../navigation/business_destination.dart';
import '../presentation/business_suspended_screen.dart';
import '../presentation/widgets/business_section.dart';
import 'read_repository.dart';

class OwnerPoolScreen extends ConsumerWidget {
  const OwnerPoolScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(businessPoolProvider);
    void refresh() => ref.invalidate(businessPoolProvider);
    return Column(
      children: [
        Expanded(
          child: BusinessSuspendedScreen(
            counts: result.whenData(
              (pool) => (
                total: pool.total,
                pending: pool.available,
                used: pool.claimed,
              ),
            ),
            onRetry: refresh,
          ),
        ),
        SafeArea(
          top: false,
          child: Column(
            children: [
              if (result.hasValue)
                const Text(
                  'Kullanılan askı, alınan haktır. Fiziksel teslim sayısı ayrı tutulur.',
                ),
              BusinessAction(
                label: 'Havuzu yenile',
                secondary: true,
                onPressed: result.isLoading ? null : refresh,
              ),
              BusinessAction(
                label: 'Gün sonu ve devir',
                secondary: true,
                onPressed: () => context.go(BusinessDestination.summary.path),
              ),
              BusinessAction(
                label: 'Paket oluştur',
                onPressed: () => context.go(businessPackageCreatePath),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
