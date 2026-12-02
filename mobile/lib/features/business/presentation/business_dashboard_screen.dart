import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_tokens.dart';
import '../navigation/business_destination.dart';
import 'widgets/business_section.dart';

/// Mockup 05: işletme paket paneli. Henüz veri kaynağı bağlanmadı.
class BusinessDashboardScreen extends StatelessWidget {
  const BusinessDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) => BusinessSection(
    title: 'Paketler',
    children: [
      const BusinessNotice(
        title: 'Paket bilgileri henüz kullanılabilir değil',
        message: 'Paket listesi backend entegrasyonu tamamlandığında gösterilecek.',
      ),
      const SizedBox(height: AppSizes.space2),
      BusinessAction(
        label: 'Paket oluştur',
        onPressed: () => context.go(businessPackageCreatePath),
      ),
      const SizedBox(height: AppSizes.space1),
      BusinessAction(
        label: 'Askı havuzunu aç',
        secondary: true,
        onPressed: () => context.go(businessSuspendedPath),
      ),
    ],
  );
}

/// Sonraki işlerin rota sınırı; gerçek işlev veya sahte veri içermez.
class BusinessPendingScreen extends StatelessWidget {
  const BusinessPendingScreen({
    super.key,
    required this.title,
    this.returnToPackages = false,
  });

  final String title;
  final bool returnToPackages;

  @override
  Widget build(BuildContext context) => BusinessSection(
    title: title,
    children: [
      const BusinessNotice(
        title: 'Henüz kullanılamıyor',
        message: 'Bu bölüm sonraki geliştirme aşamasında hazırlanacak.',
      ),
      if (returnToPackages) ...[
        const SizedBox(height: AppSizes.space2),
        BusinessAction(
          label: 'Paketlere dön',
          onPressed: () => context.go(BusinessDestination.packages.path),
        ),
      ],
    ],
  );
}
