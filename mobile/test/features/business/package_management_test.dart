import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/features/business/package_form/domain/package_options.dart';
import 'package:sonlokma/features/business/package_form/presentation/package_preview_screen.dart';
import 'package:sonlokma/features/business/presentation/widgets/business_package_list.dart';

void main() {
  testWidgets('preview shows draft details and keeps publishing disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PackagePreviewScreen(
            title: 'Fırın paketi',
            category: PackageCategory.bakery,
            description: '',
            contentHints: const ['Ekmek'],
            allergens: const [PackageAllergen.gluten],
            photoUrl: '',
            originalPrice: 20000,
            price: 9000,
            quantity: 3,
            pickupDate: DateTime(2026, 12, 4),
            pickupStart: const TimeOfDay(hour: 18, minute: 0),
            pickupEnd: const TimeOfDay(hour: 20, minute: 0),
            suspendable: true,
          ),
        ),
      ),
    );
    expect(find.text('Fırın paketi'), findsOneWidget);
    expect(find.textContaining('%55 indirim'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Gluten'), 150);
    expect(find.text('Gluten'), findsOneWidget);
    final action = find.widgetWithText(FilledButton, 'Paketi yayınla');
    await tester.scrollUntilVisible(action, 200);
    expect(tester.widget<FilledButton>(action).onPressed, isNull);
  });

  testWidgets('package list distinguishes loading, empty and retryable error', (
    tester,
  ) async {
    Future<void> show(
      AsyncValue<List<BusinessPackageListItem>> packages, {
      VoidCallback? retry,
    }) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BusinessPackageList(packages: packages, onRetry: retry),
        ),
      ),
    );
    await show(const AsyncLoading());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await show(const AsyncData([]));
    expect(find.text('Henüz paketin yok'), findsOneWidget);
    var retries = 0;
    await show(
      AsyncError(StateError('offline'), StackTrace.empty),
      retry: () => retries++,
    );
    await tester.tap(find.text('Tekrar dene'));
    expect(retries, 1);
  });
}
