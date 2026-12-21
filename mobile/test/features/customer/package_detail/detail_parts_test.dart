import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/features/customer/discover/domain/geo_point.dart';
import 'package:sonlokma/features/customer/discover/domain/nearby_package.dart';
import 'package:sonlokma/features/customer/package_detail/domain/package_detail.dart';
import 'package:sonlokma/features/customer/package_detail/presentation/detail_parts.dart';
import 'package:sonlokma/features/customer/package_detail/presentation/package_info_section.dart';

PackageDetail detail({bool suspendable = false, int suspended = 0}) => PackageDetail(
      id: 'p', title: 'Paket', description: '', imageUrl: null, price: 5000, originalPrice: 10000,
      totalQuantity: 5, availableQuantity: 1, pickupStart: DateTime(2026, 12, 11, 20),
      pickupEnd: DateTime(2026, 12, 11, 21), status: PackageStatus.ACTIVE,
      business: const BusinessInfo(id: 'b', name: 'Fırın', category: BusinessCategory.BAKERY,
          address: 'Adres', location: GeoPoint(41, 29)),
      contentHints: const [], allergens: const [], suspendable: suspendable, suspendedAvailable: suspended,
    );

Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

void main() {
  testWidgets('bilgi kutucukları başlık ve değeri gösterir, uyarıda hata rengi kullanılır', (t) async {
    await t.pumpWidget(wrap(const FactRow([
      FactTile(icon: Icons.schedule, label: 'Teslim', value: '20:00–21:00'),
      FactTile(icon: Icons.inventory_2_outlined, label: 'Kalan', value: '1 / 5', alert: true),
    ])));
    expect(find.text('Teslim'), findsOneWidget);
    expect(find.text('20:00–21:00'), findsOneWidget);
    final value = t.widget<Text>(find.text('1 / 5'));
    expect(value.style!.color, Theme.of(t.element(find.text('1 / 5'))).colorScheme.error);
  });

  testWidgets('askı düğmeleri askı panelinin içinde gösterilir', (t) async {
    await t.pumpWidget(wrap(PackageInfoSection(detail(suspendable: true, suspended: 2),
        suspendedActions: const Text('askı düğmeleri'))));
    expect(
      find.descendant(of: find.byKey(const Key('suspended_info')), matching: find.text('askı düğmeleri')),
      findsOneWidget,
    );
  });

  testWidgets('askı paneli yoksa düğmeler yine gösterilir', (t) async {
    await t.pumpWidget(wrap(PackageInfoSection(detail(), suspendedActions: const Text('askı düğmeleri'))));
    expect(find.byKey(const Key('suspended_info')), findsNothing);
    expect(find.text('askı düğmeleri'), findsOneWidget);
  });
}
