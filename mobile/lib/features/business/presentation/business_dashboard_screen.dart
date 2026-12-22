import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package_connection.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_tokens.dart';
import '../navigation/business_destination.dart';
import 'widgets/business_package_list.dart';
import 'widgets/business_section.dart';

/// Mockup 05: işletme paket paneli.
class BusinessDashboardScreen extends StatelessWidget {
  const BusinessDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) => BusinessSection(
    title: 'Paketler',
    children: [
      if (context
              .dependOnInheritedWidgetOfExactType<
                UncontrolledProviderScope
              >() !=
          null)
        const OwnerPackages()
      else
        const BusinessPackageList(),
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
  const BusinessPendingScreen({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => BusinessSection(
    title: title,
    children: [
      const BusinessNotice(
        title: 'Henüz kullanılamıyor',
        message: 'Bu bölüm sonraki geliştirme aşamasında hazırlanacak.',
      ),
    ],
  );
}
