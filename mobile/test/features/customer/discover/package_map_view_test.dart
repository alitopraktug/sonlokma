import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/cursor_page.dart';
import 'package:sonlokma/features/customer/discover/data/discover_repository_impl.dart';
import 'package:sonlokma/features/customer/discover/domain/discover_repository.dart';
import 'package:sonlokma/features/customer/discover/domain/geo_point.dart';
import 'package:sonlokma/features/customer/discover/domain/nearby_package.dart';
import 'package:sonlokma/features/customer/discover/presentation/providers/location_provider.dart';
import 'package:sonlokma/features/customer/discover/presentation/providers/nearby_provider.dart';
import 'package:sonlokma/features/customer/discover/presentation/widgets/package_map_view.dart';

class MockDiscover extends Mock implements DiscoverRepository {}

class FixedLocation implements LocationService {
  @override
  Future<LocationReading> read() async => const LocationReading.ok(GeoPoint(41, 29));
  @override
  Future<void> openSettings(LocationIssue issue) async {}
}

NearbyPackage pkg(String id, {int price = 5000}) => NearbyPackage(
      id: id, title: 'Paket $id', imageUrl: null, price: price, originalPrice: 10000,
      availableQuantity: 3, pickupStart: DateTime(2026, 12, 15, 20),
      pickupEnd: DateTime(2026, 12, 15, 21), distanceMeters: 500, businessId: 'b1',
      businessName: 'Mahalle Fırını', category: BusinessCategory.BAKERY,
      location: const GeoPoint(41, 29), suspendedAvailable: 0,
    );

void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
    registerFallbackValue(const NearbyQuery(center: GeoPoint(0, 0), radiusMeters: 1000));
  });

  testWidgets('OSM haritası: anahtarsız açılır, iğneye dokununca paket kartı çıkar', (t) async {
    final repo = MockDiscover();
    when(() => repo.nearby(any()))
        .thenAnswer((_) async => CursorPage(items: [pkg('p1')], nextCursor: null));
    await t.pumpWidget(ProviderScope(
      overrides: [
        discoverRepositoryProvider.overrideWithValue(repo),
        locationServiceProvider.overrideWithValue(FixedLocation()),
      ],
      child: const MaterialApp(home: Scaffold(body: PackageMapView())),
    ));
    for (var i = 0; i < 20 && find.byKey(const ValueKey('pin-p1')).evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.textContaining('© OpenStreetMap contributors'), findsOneWidget);
    expect(find.byKey(const Key('map_package_card')), findsNothing);

    await t.tap(find.byKey(const ValueKey('pin-p1')));
    await t.pump();
    expect(find.byKey(const Key('map_package_card')), findsOneWidget);
    expect(find.textContaining('Mahalle Fırını'), findsOneWidget);
  });

  testWidgets('seçili paketin fiyatı yenilenince kart güncel fiyatı gösterir', (t) async {
    final repo = MockDiscover();
    var price = 5000;
    when(() => repo.nearby(any()))
        .thenAnswer((_) async => CursorPage(items: [pkg('p1', price: price)], nextCursor: null));
    await t.pumpWidget(ProviderScope(
      overrides: [
        discoverRepositoryProvider.overrideWithValue(repo),
        locationServiceProvider.overrideWithValue(FixedLocation()),
      ],
      child: const MaterialApp(home: Scaffold(body: PackageMapView())),
    ));
    for (var i = 0; i < 20 && find.byKey(const ValueKey('pin-p1')).evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.tap(find.byKey(const ValueKey('pin-p1')));
    await t.pump();
    final card = find.byKey(const Key('map_package_card'));
    expect(find.descendant(of: card, matching: find.textContaining('50')), findsOneWidget);

    price = 4000;
    ProviderScope.containerOf(t.element(find.byType(PackageMapView))).invalidate(nearbyProvider);
    for (var i = 0; i < 20 && find.descendant(of: card, matching: find.textContaining('40')).evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.descendant(of: card, matching: find.textContaining('40')), findsOneWidget);
  });
}
