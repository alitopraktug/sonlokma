import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/api_client.dart';
import 'package:sonlokma/core/network/cursor_page.dart';
import 'package:sonlokma/features/customer/discover/data/discover_repository_impl.dart';
import 'package:sonlokma/features/customer/discover/domain/discover_repository.dart';
import 'package:sonlokma/features/customer/discover/domain/geo_point.dart';
import 'package:sonlokma/features/customer/discover/domain/nearby_package.dart';
import 'package:sonlokma/features/customer/discover/domain/neighborhood.dart';
import 'package:sonlokma/features/customer/discover/presentation/providers/discover_filter_provider.dart';
import 'package:sonlokma/features/customer/discover/presentation/providers/location_provider.dart';
import 'package:sonlokma/features/customer/discover/presentation/providers/nearby_provider.dart';
import 'package:sonlokma/features/customer/discover/presentation/widgets/neighborhood_sheet.dart';

class MockApiClient extends Mock implements ApiClient {}

const caferaga = Neighborhood(
  id: 'n1',
  name: 'Caferağa',
  district: 'Kadıköy',
  city: 'İstanbul',
  center: GeoPoint(40.9876, 29.0261),
);

class FakeRepo implements DiscoverRepository {
  final queries = <NearbyQuery>[];
  final searches = <String>[];

  @override
  Future<CursorPage<NearbyPackage>> nearby(NearbyQuery q) async {
    queries.add(q);
    return const CursorPage(items: [], nextCursor: null);
  }

  @override
  Future<List<Neighborhood>> neighborhoods(String q) async {
    searches.add(q);
    return q.isEmpty || 'caferağa'.contains(q.toLowerCase()) ? const [caferaga] : const [];
  }
}

class NoLocation implements LocationService {
  @override
  Future<LocationReading> read() async => const LocationReading.failed(LocationIssue.denied);
  @override
  Future<void> openSettings(LocationIssue issue) async {}
}

void main() {
  test('mahalle JSON\'u kontrattaki center {lat,lng} ile okunur', () {
    final n = Neighborhood.fromJson({
      'id': 'n1',
      'name': 'Caferağa',
      'district': 'Kadıköy',
      'city': 'İstanbul',
      'center': {'lat': 40.9876, 'lng': 29},
    });
    expect(n.label, 'Caferağa, Kadıköy');
    expect(n.center, const GeoPoint(40.9876, 29));
  });

  test('mahalle seçiliyse lat/lng/radius yerine neighborhoodId gönderilir', () {
    final q = const DiscoverFilter(neighborhood: caferaga, suspendedOnly: true)
        .toQuery(caferaga.center);
    final map = DiscoverRepositoryImpl.toQuery(q);
    expect(map['neighborhoodId'], 'n1');
    expect(map['suspendedOnly'], 'true');
    expect(map.containsKey('lat'), isFalse);
    expect(map.containsKey('lng'), isFalse);
    expect(map.containsKey('radius'), isFalse);
  });

  test('askıda filtresi kapalıyken parametre hiç gönderilmez', () {
    final map = DiscoverRepositoryImpl.toQuery(
        const NearbyQuery(center: GeoPoint(41, 29), radiusMeters: 1000));
    expect(map.containsKey('suspendedOnly'), isFalse);
    expect(map['lat'], '41.00000');
  });

  test('neighborhoods() GET /neighborhoods?q= çağırır, boş aramada q gönderilmez', () async {
    final api = MockApiClient();
    when(() => api.get<List<dynamic>>('/neighborhoods', query: any(named: 'query')))
        .thenAnswer((_) async => [
              {
                'id': 'n1',
                'name': 'Caferağa',
                'district': 'Kadıköy',
                'city': 'İstanbul',
                'center': {'lat': 40.9876, 'lng': 29.0261},
              }
            ]);
    final repo = DiscoverRepositoryImpl(api);
    expect((await repo.neighborhoods('Cafer')).single.id, 'n1');
    verify(() => api.get<List<dynamic>>('/neighborhoods', query: {'q': 'Cafer'})).called(1);
    await repo.neighborhoods('');
    verify(() => api.get<List<dynamic>>('/neighborhoods', query: <String, dynamic>{})).called(1);
  });

  test('filtre temizlenince mahalle korunur; askıda filtresi rozete sayılır', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final n = c.read(discoverFilterProvider.notifier);
    n.setNeighborhood(caferaga);
    n.setSuspendedOnly(true);
    n.setRadiusKm(5);
    // Mahalle seçiliyken mesafe kullanılmadığı için sayılmaz.
    expect(c.read(discoverFilterProvider).activeCount, 1);
    n.reset();
    expect(c.read(discoverFilterProvider).neighborhood, caferaga);
    expect(c.read(discoverFilterProvider).suspendedOnly, isFalse);
  });

  test('konum izni yokken mahalle seçilince keşif o mahalleyle yeniden sorgulanır', () async {
    final repo = FakeRepo();
    final c = ProviderContainer(overrides: [
      discoverRepositoryProvider.overrideWithValue(repo),
      locationServiceProvider.overrideWithValue(NoLocation()),
    ]);
    addTearDown(c.dispose);
    c.listen(nearbyProvider, (_, __) {});
    await c.read(nearbyProvider.future);
    expect(repo.queries.last.neighborhoodId, isNull);

    c.read(discoverFilterProvider.notifier).setNeighborhood(caferaga);
    await c.read(nearbyProvider.future);
    expect(repo.queries.last.neighborhoodId, 'n1');
    expect(repo.queries.last.center, caferaga.center);
  });

  testWidgets('arama sayfasında yazıp seçilen mahalle filtreye yazılır', (t) async {
    final repo = FakeRepo();
    final c = ProviderContainer(overrides: [discoverRepositoryProvider.overrideWithValue(repo)]);
    addTearDown(c.dispose);
    await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: ctx,
                isScrollControlled: true,
                builder: (_) => const NeighborhoodSheet(debounce: Duration.zero),
              ),
              child: const Text('aç'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('aç'));
    await t.pumpAndSettle();
    expect(repo.searches, ['']);

    await t.enterText(find.byKey(const Key('neighborhood_search')), 'xyz');
    await t.pumpAndSettle();
    expect(find.text('Mahalle bulunamadı.'), findsOneWidget);

    await t.enterText(find.byKey(const Key('neighborhood_search')), 'Cafer');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('neighborhood_n1')));
    await t.pumpAndSettle();
    expect(c.read(discoverFilterProvider).neighborhood, caferaga);
    expect(find.byType(NeighborhoodSheet), findsNothing);
  });
}
