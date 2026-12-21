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

  testWidgets('indirim dökümü gösterilmez; yalnız paket ve sipariş toplamı', (t) async {
    final repo = MockDetail();
    when(() => repo.getById('p')).thenAnswer((_) async => detail());
    await pump(t, repo, 8990);
    expect(find.text('Akşam Paketi'), findsOneWidget);
    expect(find.textContaining('Normal fiyat'), findsNothing);
    expect(find.text('SonLokma indirimi'), findsNothing);
    expect(find.textContaining('250,00'), findsNothing);
    expect(find.text('Adet'), findsNothing);
    expect(find.textContaining('89,90'), findsOneWidget);
  });

  testWidgets('birden çok adette siparişin kayıtlı adedi ve tutarı yazılır', (t) async {
    final repo = MockDetail();
    when(() => repo.getById('p')).thenAnswer((_) async => detail()); // güncel fiyat farklı olabilir
    await pump(t, repo, 7990 * 2, quantity: 2);
    expect(find.text('Adet'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.textContaining('159,80'), findsOneWidget);
    expect(find.textContaining('Normal fiyat'), findsNothing);
  });

  testWidgets('paket bilgisi gelmezse yalnız toplam gösterilir', (t) async {
    final repo = MockDetail();
    when(() => repo.getById('p')).thenThrow(const ApiError(code: ApiErrorCode.notFound));
    await pump(t, repo, 8990);
    expect(find.text('Sürpriz paket'), findsOneWidget);
    expect(find.text('Toplam'), findsOneWidget);
  });
}
