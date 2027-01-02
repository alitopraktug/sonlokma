import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/features/business/reads/read_models.dart';
import 'package:sonlokma/features/business/reads/read_repository.dart';
import 'package:sonlokma/features/business/reads/read_screens.dart';

class _Reads extends Mock implements BusinessReads {}

void main() {
  Future<void> mount(
    WidgetTester tester,
    BusinessReads reads,
    Widget screen,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [businessReadsProvider.overrideWith((ref) => reads)],
        child: MaterialApp(home: Scaffold(body: screen)),
      ),
    );
  }

  testWidgets('account change discards the previous order cursor', (tester) async {
    final first = _Reads();
    final second = _Reads();
    final current = StateProvider<BusinessReads>((ref) => first);
    when(() => first.orders(null)).thenAnswer(
      (_) async => (items: <PickupOrder>[], next: 'first-page'),
    );
    when(() => first.orders('first-page')).thenAnswer(
      (_) async => (items: <PickupOrder>[], next: null),
    );
    when(() => second.orders(null)).thenAnswer(
      (_) async => (items: <PickupOrder>[], next: null),
    );
    final container = ProviderContainer(
      overrides: [
        businessReadsProvider.overrideWith((ref) => ref.watch(current)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: LiveOrdersScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sonraki sayfa'));
    await tester.pumpAndSettle();
    verify(() => first.orders('first-page')).called(1);
    container.read(current.notifier).state = second;
    await tester.pumpAndSettle();
    verify(() => second.orders(null)).called(1);
    verifyNever(() => second.orders('first-page'));
  });

  testWidgets('orders wait, show empty state and refresh once on demand', (
    tester,
  ) async {
    final reads = _Reads();
    final waiting = Completer<PickupPage>();
    when(() => reads.orders(null)).thenAnswer((_) => waiting.future);
    await mount(tester, reads, const LiveOrdersScreen());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    waiting.complete((items: <PickupOrder>[], next: null));
    await tester.pumpAndSettle();
    expect(find.text('Sipariş yok'), findsOneWidget);
    final item = PickupOrder.fromJson({
      'id': 'order',
      'packageId': 'box',
      'type': 'CLAIM',
      'status': 'PAID',
      'quantity': 1,
      'pickupEnd': '2026-12-17T18:00:00Z',
    });
    when(() => reads.orders(null))
        .thenAnswer((_) async => (items: [item], next: null));
    await tester.tap(find.text('Listeyi yenile'));
    await tester.pumpAndSettle();
    expect(find.text('QR okut'), findsOneWidget);
    expect(find.text('Teslim bekliyor'), findsOneWidget);
    verify(() => reads.orders(null)).called(2);
  });

  testWidgets('pool retry distinguishes an error from actual zero counts', (
    tester,
  ) async {
    final reads = _Reads();
    when(reads.pool).thenAnswer((_) async => throw const FormatException());
    await mount(tester, reads, const OwnerPoolScreen());
    await tester.pumpAndSettle();
    expect(find.text('Askı bilgileri yüklenemedi'), findsOneWidget);
    when(reads.pool).thenAnswer(
      (_) async =>
          PoolSnapshot.fromJson({'total': 0, 'available': 0, 'claimed': 0}),
    );
    await tester.tap(find.text('Tekrar dene'));
    await tester.pumpAndSettle();
    expect(find.text('Henüz hareket yok'), findsOneWidget);
  });

  testWidgets('daily report shows all four counts even when empty', (
    tester,
  ) async {
    final reads = _Reads();
    when(() => reads.summary(any())).thenAnswer(
      (invocation) async => DaySnapshot.fromJson({
        'date': invocation.positionalArguments.first as String,
        'sold': 0,
        'delivered': 0,
        'claimed': 0,
        'carriedForward': 0,
      }),
    );
    await mount(tester, reads, const DailySummaryScreen());
    await tester.pumpAndSettle();
    expect(find.textContaining('Geç ödemeler'), findsOneWidget);
    expect(find.textContaining('teslim edildiği gün'), findsOneWidget);
    expect(find.text('Kullanılan askı hakkı'), findsOneWidget);
    expect(find.text('İşlem yok'), findsOneWidget);
    expect(find.text('0'), findsNWidgets(4));
    expect(find.text('Ertesi güne devreden askı'), findsOneWidget);
  });
}
