import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_tokens.dart';
import '../application/business_application_gate.dart';
import '../navigation/business_destination.dart';

class BusinessShell extends StatelessWidget {
  const BusinessShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static IconData _icon(BusinessDestination destination) => switch (destination) {
    BusinessDestination.packages => Icons.inventory_2_outlined,
    BusinessDestination.orders => Icons.receipt_long_outlined,
    BusinessDestination.qr => Icons.qr_code_scanner,
    BusinessDestination.summary => Icons.bar_chart_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(Theme.of(context).brightness);
    final dashboard = Scaffold(
      backgroundColor: palette.cream,
      appBar: AppBar(
        backgroundColor: palette.cream,
        foregroundColor: palette.olive,
        title: const Text('SonLokma'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSizes.space2),
            child: Center(
              child: Text('İŞLETME', style: TextStyle(color: palette.oliveMuted)),
            ),
          ),
        ],
      ),
      body: shell,
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: palette.receipt,
          indicatorColor: palette.kraft,
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? palette.brick
                  : palette.olive,
            ),
          ),
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => TextStyle(
              color: states.contains(WidgetState.selected)
                  ? palette.brick
                  : palette.olive,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: (index) {
            final reselected = index == shell.currentIndex;
            final path = GoRouter.of(context).routeInformationProvider.value.uri.path;
            if (reselected && path == businessPackageCreatePath) return;
            shell.goBranch(index, initialLocation: reselected);
          },
          destinations: [
            for (final destination in BusinessDestination.values)
              NavigationDestination(
                icon: Icon(_icon(destination)),
                label: destination.label,
              ),
          ],
        ),
      ),
    );
    if (context.dependOnInheritedWidgetOfExactType<UncontrolledProviderScope>() == null) {
      return dashboard;
    }
    return BusinessApplicationGate(child: dashboard);
  }
}
