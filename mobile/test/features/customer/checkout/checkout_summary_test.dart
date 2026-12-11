import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/api_error.dart';
import 'package:sonlokma/features/customer/checkout/presentation/checkout_parts.dart';
import 'package:sonlokma/features/customer/discover/domain/geo_point.dart';
import 'package:sonlokma/features/customer/discover/domain/nearby_package.dart';
import 'package:sonlokma/features/customer/package_detail/data/package_detail_repository_impl.dart';
import 'package:sonlokma/features/customer/package_detail/domain/package_detail.dart';

class MockDetail extends Mock implements PackageDetailRepository {}

PackageDetail detail() => PackageDetail(
      id: 'p', title: 'Akşam Paketi', description: '', imageUrl: null, price: 8990, originalPrice: 25000,
      totalQuantity: 5, availableQuantity: 3, pickupStart: DateTime(2026, 12, 11, 20),
      pickupEnd: DateTime(2026, 12, 11, 21), status: PackageStatus.ACTIVE,
      business: const BusinessInfo(id: 'b', name: 'Fırın', category: BusinessCategory.BAKERY,
          address: 'Adres', location: GeoPoint(41, 29)),
      contentHints: const [], allergens: const [], suspendable: false, suspendedAvailable: 0,
    );

Future<void> pump(WidgetTester t, MockDetail repo, int total, {int quantity = 1}) async {
  await t.pumpWidget(ProviderScope(
    overrides: [packageDetailRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(home: Scaffold(body: CheckoutSummary(packageId: 'p', quantity: quantity, total: total))),
  ));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  testWidgets('normal fiyat, indirim ve toplam satırları gösterilir', (t) async {
    final repo = MockDetail();
    when(() => repo.getById('p')).thenAnswer((_) async => detail());
    await pump(t, repo, 8990);
    expect(find.text('Akşam Paketi'), findsOneWidget);
    expect(find.text('Normal fiyat'), findsOneWidget);
    expect(find.textContaining('250,00'), findsOneWidget);
    expect(find.textContaining('160,10'), findsOneWidget); // 250,00 − 89,90
    expect(find.textContaining('89,90'), findsOneWidget);
  });

  testWidgets('birden çok adette normal fiyat adet ile çarpılır', (t) async {
    final repo = MockDetail();
    when(() => repo.getById('p')).thenAnswer((_) async => detail());
    await pump(t, repo, 8990 * 3, quantity: 3);
    expect(find.text('Normal fiyat (3 adet)'), findsOneWidget);
    expect(find.textContaining('750,00'), findsOneWidget);
  });

  testWidgets('paket bilgisi gelmezse yalnız toplam gösterilir', (t) async {
    final repo = MockDetail();
    when(() => repo.getById('p')).thenThrow(const ApiError(code: ApiErrorCode.notFound));
    await pump(t, repo, 8990);
    expect(find.text('Sürpriz paket'), findsOneWidget);
    expect(find.text('Normal fiyat'), findsNothing);
    expect(find.text('Toplam'), findsOneWidget);
  });

  testWidgets('paketin fiyatı siparişten sonra değiştiyse indirim gösterilmez, kayıtlı adet görünür', (t) async {
    final repo = MockDetail();
    when(() => repo.getById('p')).thenAnswer((_) async => detail()); // güncel fiyat 89,90
    await pump(t, repo, 7990 * 2, quantity: 2); // sipariş 79,90'dan verilmişti
    expect(find.textContaining('Normal fiyat'), findsNothing);
    expect(find.text('SonLokma indirimi'), findsNothing);
    expect(find.text('Adet'), findsOneWidget);
    expect(find.textContaining('159,80'), findsOneWidget);
  });
}
