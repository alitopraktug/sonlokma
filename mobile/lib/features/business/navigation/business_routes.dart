import 'package:go_router/go_router.dart';

import '../package_form/presentation/package_form_screen.dart';
import '../presentation/business_dashboard_screen.dart';
import '../presentation/business_shell.dart';
import 'business_destination.dart';

/// Core router'ın mevcut auth redirect'i bu rotaların tamamını korur.
StatefulShellRoute businessShellRoute() => StatefulShellRoute.indexedStack(
  builder: (_, __, shell) => BusinessShell(shell: shell),
  branches: [
    for (final destination in BusinessDestination.values)
      StatefulShellBranch(
        routes: [
          GoRoute(
            path: destination.path,
            builder: (_, __) => switch (destination) {
              BusinessDestination.packages => const BusinessDashboardScreen(),
              BusinessDestination.orders =>
                const BusinessPendingScreen(title: 'Canlı siparişler'),
              BusinessDestination.qr =>
                const BusinessPendingScreen(title: 'QR okut'),
              BusinessDestination.summary =>
                const BusinessPendingScreen(title: 'Gün sonu özeti'),
            },
            routes: destination == BusinessDestination.packages
                ? [
                    GoRoute(
                      path: businessPackageCreateSegment,
                      builder: (_, __) => const PackageFormScreen(),
                    ),
                    GoRoute(
                      path: 'suspended',
                      builder: (_, __) =>
                          const BusinessPendingScreen(
                            title: 'Askı havuzu',
                            returnToPackages: true,
                          ),
                    ),
                  ]
                : const [],
          ),
        ],
      ),
  ],
);
