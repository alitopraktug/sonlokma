import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/features/business/presentation/business_suspended_screen.dart';

Future<void> mount(
  WidgetTester tester, {
  AsyncValue<BusinessSuspendedCounts>? counts,
  VoidCallback? onRetry,
}) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: BusinessSuspendedScreen(counts: counts, onRetry: onRetry),
    ),
  ),
);

void main() {
  testWidgets('unavailable data does not look like an empty pool', (tester) async {
    await mount(tester);

    expect(find.text('Askı bilgileri henüz kullanılabilir değil'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(3));
    expect(find.text('0'), findsNothing);
    expect(find.text('Henüz hareket yok'), findsNothing);
  });

  testWidgets('shows loading without counters', (tester) async {
    await mount(tester, counts: const AsyncLoading());

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Toplam askı'), findsNothing);
  });

  testWidgets('shows an explicitly empty pool', (tester) async {
    await mount(
      tester,
      counts: const AsyncData((total: 0, pending: 0, used: 0)),
    );

    expect(find.text('0'), findsNWidgets(3));
    expect(find.text('Henüz hareket yok'), findsOneWidget);
  });

  testWidgets('shows the three aggregate counters', (tester) async {
    await mount(
      tester,
      counts: const AsyncData((total: 9, pending: 4, used: 5)),
    );

    expect(find.text('Toplam askı'), findsOneWidget);
    expect(find.text('Havuzda bekleyen'), findsOneWidget);
    expect(find.text('Askıdan kullanılan'), findsOneWidget);
    for (final value in ['9', '4', '5']) {
      expect(find.text(value), findsOneWidget);
    }
  });

  testWidgets('offers retry without displaying private error details', (
    tester,
  ) async {
    var retries = 0;
    const privateDetail = 'bagisci@example.com';
    await mount(
      tester,
      counts: AsyncError(StateError(privateDetail), StackTrace.current),
      onRetry: () => retries++,
    );

    expect(find.text('Askı bilgileri yüklenemedi'), findsOneWidget);
    expect(find.textContaining(privateDetail), findsNothing);
    await tester.tap(find.text('Tekrar dene'));
    expect(retries, 1);
  });
}
