import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/api_client.dart';
import 'package:sonlokma/features/business/package_form/domain/package_options.dart';
import 'package:sonlokma/features/business/package_form/presentation/package_preview_screen.dart';
import 'package:sonlokma/features/business/presentation/package_connection.dart';
import 'package:sonlokma/features/business/presentation/widgets/business_package_list.dart';

class _Api extends Mock implements ApiClient {}

void main() {
  test('package response keeps integer prices and inventory status', () {
    final valid = {
      'id': '11111111-1111-4111-8111-111111111111',
      'category': 'CAFE',
      'quantity': 3,
      'originalPrice': 1500,
      'suspendable': false,
      'allergens': null,
      'title': 'Test',
      'price': 1250,
      'available': 0,
      'status': 'SOLD_OUT',
      'pickupStart': '2026-12-16T06:00:00Z',
      'pickupEnd': '2026-12-16T09:00:00Z',
    };
    final page = parsePackagePage({
      'items': [
        null,
        {...valid, 'category': 'UNKNOWN'},
        {
          ...valid,
          'allergens': ['UNKNOWN'],
        },
        {...valid, 'price': 'bad'},
        {...valid, 'id': null},
        valid,
      ],
    });
    expect(page.incomplete, isTrue);
    expect(page.details.single.hints, isEmpty);
    expect(page.details.single.allergens, isEmpty);
    final row = page.items.single;
    expect(row.price, 1250);
    expect(row.status, BusinessPackageStatus.soldOut);
    expect(row.available, 0);
  });

  testWidgets(
    'morning donation listing sends once and blocks blind timeout retry',
    (tester) async {
      final api = _Api();
      final response = Completer<Map<String, dynamic>>();
      when(
        () => api.post<Map<String, dynamic>>(
          '/business/packages',
          data: any(named: 'data'),
        ),
      ).thenAnswer((_) => response.future);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [apiClientProvider.overrideWithValue(api)],
          child: MaterialApp(
            home: Scaffold(
              body: PackagePreviewScreen(
                title: 'Test',
                category: PackageCategory.cafe,
                description: '',
                contentHints: const ['Çorba'],
                allergens: const [PackageAllergen.milk],
                photoUrl: '',
                originalPrice: 2500,
                price: 1250,
                quantity: 2,
                pickupDate: DateTime(2030, 1, 1),
                pickupStart: const TimeOfDay(hour: 9, minute: 0),
                pickupEnd: const TimeOfDay(hour: 12, minute: 0),
                suspendable: true,
              ),
            ),
          ),
        ),
      );
      final button = find.text('Paketi yayınla');
      await tester.scrollUntilVisible(button, 150);
      await tester.tap(button);
      await tester.tap(button);
      await tester.pump();
      final sent =
          verify(
                () => api.post<Map<String, dynamic>>(
                  '/business/packages',
                  data: captureAny(named: 'data'),
                ),
              ).captured.single
              as Map<String, dynamic>;
      expect(sent['pickupStart'], '2030-01-01T06:00:00.000Z');
      expect(sent['suspendable'], isTrue);
      expect(sent['allergens'], ['MILK']);
      expect(sent['price'], 1250);
      response.completeError(TimeoutException('test'));
      await tester.pumpAndSettle();
      expect(find.text('Paket listesini kontrol et'), findsOneWidget);
      expect(button, findsNothing);
    },
  );
}
