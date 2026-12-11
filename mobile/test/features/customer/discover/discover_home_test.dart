import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/cursor_page.dart';
import 'package:sonlokma/features/customer/discover/data/discover_repository_impl.dart';
import 'package:sonlokma/features/customer/discover/domain/discover_repository.dart';
import 'package:sonlokma/features/customer/discover/domain/geo_point.dart';
import 'package:sonlokma/features/customer/discover/domain/nearby_package.dart';
import 'package:sonlokma/features/customer/discover/presentation/providers/discover_filter_provider.dart';
import 'package:sonlokma/features/customer/discover/presentation/providers/location_provider.dart';
import 'package:sonlokma/features/customer/discover/presentation/widgets/discover_home_sections.dart';
import 'package:sonlokma/features/customer/discover/presentation/widgets/package_list_view.dart';

class MockDiscover extends Mock implements DiscoverRepository {}

class FixedLocation implements LocationService {
  @override
  Future<LocationReading> read() async => const LocationReading.ok(GeoPoint(41, 29));
  @override
  Future<void> openSettings(LocationIssue issue) async {}
}

final _day = DateTime(2026, 12, 11);
DateTime at(int h, [int m = 0]) => _day.add(Duration(hours: h, minutes: m));

NearbyPackage pkg(String id, {String biz = 'b1', int start = 20, int end = 21, int endMin = 0, int aski = 0}) =>
    NearbyPackage(
      id: id, title: 'Paket $id', imageUrl: null, price: 5000, originalPrice: 10000,
      availableQuantity: 3, pickupStart: at(start), pickupEnd: at(end, endMin), distanceMeters: 500,
      businessId: biz, businessName: 'İşletme $biz', category: BusinessCategory.BAKERY,
      location: const GeoPoint(41, 29), suspendedAvailable: aski,
    );

void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
    registerFallbackValue(const NearbyQuery(center: GeoPoint(0, 0), radiusMeters: 1000));
  });

  group('saf kurallar', () {
    test('selamlama saate göre', () {
      expect(DiscoverGreeting.greetingFor(8), 'Günaydın');
      expect(DiscoverGreeting.greetingFor(14), 'İyi günler');
      expect(DiscoverGreeting.greetingFor(19), 'İyi akşamlar');
      expect(DiscoverGreeting.greetingFor(23), 'İyi geceler');
      expect(DiscoverGreeting.greetingFor(3), 'İyi geceler');
    });

    test('kapanmak üzere: teslim başlamış ve 60 dk içinde bitecekler, en acil önde', () {
      final now = at(19, 30);
      final list = closingSoon([
        pkg('later', start: 20, end: 21), // başlamadı
        pkg('far', start: 19, end: 21), // 90 dk var
        pkg('b', start: 19, end: 20, endMin: 10), // 40 dk
        pkg('a', start: 19, end: 19, endMin: 50), // 20 dk
        pkg('over', start: 18, end: 19), // bitti
      ], now);
      expect(list.map((p) => p.id), ['a', 'b']);
    });
  });

  group('vitrin', () {
    late MockDiscover repo;
    late ProviderContainer container;

    Future<void> pump(WidgetTester t, List<NearbyPackage> items) async {
      repo = MockDiscover();
      when(() => repo.nearby(any()))
          .thenAnswer((_) async => CursorPage(items: items, nextCursor: null));
      container = ProviderContainer(overrides: [
        discoverRepositoryProvider.overrideWithValue(repo),
        locationServiceProvider.overrideWithValue(FixedLocation()),
      ]);
      addTearDown(container.dispose);
      await t.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: Scaffold(body: PackageListView(clock: () => at(19, 30)))),
      ));
      await t.pumpAndSettle();
    }

    testWidgets('askı sayısı işletme başına bir kez sayılır', (t) async {
      await pump(t, [
        pkg('1', biz: 'a', aski: 3),
        pkg('2', biz: 'a', aski: 3), // aynı işletmenin havuzu
        pkg('3', biz: 'b', aski: 2),
      ]);
      expect(find.text('Listedeki işletmelerde askıda 5 paket'), findsOneWidget);
    });

    testWidgets('askı yoksa şerit gösterilmez', (t) async {
      await pump(t, [pkg('1')]);
      expect(find.byKey(const Key('suspended_strip')), findsNothing);
    });

    testWidgets('askı şeridine dokununca askı filtresi açılıp kapanır', (t) async {
      await pump(t, [pkg('1', aski: 1)]);
      await t.tap(find.byKey(const Key('suspended_strip')));
      await t.pump();
      expect(container.read(discoverFilterProvider).suspendedOnly, isTrue);
      await t.tap(find.byKey(const Key('suspended_strip')));
      await t.pump();
      expect(container.read(discoverFilterProvider).suspendedOnly, isFalse);
    });

    testWidgets('kategoriye dokununca filtre seçilir, tekrar dokununca kalkar', (t) async {
      await pump(t, [pkg('1')]);
      await t.tap(find.byKey(const Key('category_CAFE')));
      await t.pump();
      expect(container.read(discoverFilterProvider).category, BusinessCategory.CAFE);
      await t.tap(find.byKey(const Key('category_CAFE')));
      await t.pump();
      expect(container.read(discoverFilterProvider).category, isNull);
    });

    testWidgets('kapanmak üzere olan paket şeritte bir kez, listede tekrar etmeden görünür', (t) async {
      await pump(t, [pkg('acil', start: 19, end: 19, endMin: 50), pkg('normal')]);
      expect(find.byKey(const Key('closing_soon')), findsOneWidget);
      expect(find.text('Kapanışa 20 dk'), findsOneWidget);
      expect(find.text('Paket acil'), findsOneWidget);
      expect(find.text('Paket normal'), findsOneWidget);
    });
  });

  group('her durumda mahalle ve filtre erişimi, canlı saat', () {
    Future<ProviderContainer> pumpWith(WidgetTester t, Future<CursorPage<NearbyPackage>> Function() answer,
        {DateTime Function()? clock}) async {
      final repo = MockDiscover();
      when(() => repo.nearby(any())).thenAnswer((_) => answer());
      final c = ProviderContainer(overrides: [
        discoverRepositoryProvider.overrideWithValue(repo),
        locationServiceProvider.overrideWithValue(FixedLocation()),
      ]);
      addTearDown(c.dispose);
      await t.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp(home: Scaffold(body: PackageListView(clock: clock ?? () => at(19, 30)))),
      ));
      return c;
    }

    testWidgets('boş sonuçta mahalle seçimi ve filtre düğmesi görünür', (t) async {
      await pumpWith(t, () async => const CursorPage<NearbyPackage>(items: [], nextCursor: null));
      await t.pumpAndSettle();
      expect(find.textContaining('Yakınında şu an paket yok'), findsOneWidget);
      expect(find.byKey(const Key('home_neighborhood')), findsOneWidget);
      expect(find.byKey(const Key('empty_filters')), findsOneWidget);
    });

    testWidgets('ağ hatasında mahalle seçimi ve tekrar dene görünür', (t) async {
      await pumpWith(t, () async => throw Exception('ağ yok'));
      await t.pumpAndSettle();
      expect(find.text('Paketler yüklenemedi.'), findsOneWidget);
      expect(find.byKey(const Key('home_neighborhood')), findsOneWidget);
      expect(find.text('Tekrar dene'), findsOneWidget);
    });

    testWidgets('yüklenirken de mahalle seçimi görünür', (t) async {
      final never = Completer<CursorPage<NearbyPackage>>();
      await pumpWith(t, () => never.future);
      await t.pump();
      expect(find.byKey(const Key('home_neighborhood')), findsOneWidget);
    });

    testWidgets('kalan dakika ekran açıkken her dakika güncellenir', (t) async {
      var now = at(19, 30);
      await pumpWith(t, () async => CursorPage(items: [pkg('a', start: 19, end: 20)], nextCursor: null),
          clock: () => now);
      await t.pumpAndSettle();
      expect(find.text('Kapanışa 30 dk'), findsWidgets);
      now = at(19, 31);
      await t.pump(const Duration(minutes: 1));
      expect(find.text('Kapanışa 29 dk'), findsWidgets);
      expect(find.text('Kapanışa 30 dk'), findsNothing);
    });
  });
}
