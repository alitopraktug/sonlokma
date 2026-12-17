import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../reads/read_screens.dart';

import 'package:go_router/go_router.dart';

import '../package_form/presentation/package_form_screen.dart';
import '../presentation/business_dashboard_screen.dart';
import '../presentation/business_shell.dart';
import '../presentation/business_suspended_screen.dart';
import '../qr/presentation/business_qr_screen.dart';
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
            builder: (context, __) => switch (destination) {
              BusinessDestination.packages => const BusinessDashboardScreen(),
              BusinessDestination.orders =>
                context
                            .dependOnInheritedWidgetOfExactType<
                              UncontrolledProviderScope
                            >() !=
                        null
                    ? const LiveOrdersScreen()
                    : const BusinessPendingScreen(title: 'Canlı siparişler'),
              BusinessDestination.qr => const BusinessQrScreen(),
              BusinessDestination.summary =>
                context
                            .dependOnInheritedWidgetOfExactType<
                              UncontrolledProviderScope
                            >() !=
                        null
                    ? const DailySummaryScreen()
                    : const BusinessPendingScreen(title: 'Gün sonu özeti'),
            },
            routes: destination == BusinessDestination.packages
                ? [
                    GoRoute(
                      path: businessPackageCreateSegment,
                      builder: (_, __) => const PackageFormScreen(),
                    ),
                    GoRoute(
                      path: 'suspended',
                      builder: (context, __) =>
                          context
                                  .dependOnInheritedWidgetOfExactType<
                                    UncontrolledProviderScope
                                  >() !=
                              null
                          ? const OwnerPoolScreen()
                          : const BusinessSuspendedScreen(),
                    ),
                  ]
                : const [],
          ),
        ],
      ),
  ],
);
