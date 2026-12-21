import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/api_client.dart';
import 'package:sonlokma/core/network/api_error.dart';
import 'package:sonlokma/features/business/presentation/package_edit_controller.dart';
import 'package:sonlokma/features/business/presentation/managed_package.dart';
import 'package:sonlokma/features/business/presentation/package_detail_screen.dart';

class _Api extends Mock implements ApiClient {}

void main() {
  final item = ManagedPackage({
    'id': '11111111-1111-4111-8111-111111111111',
    'title': 'Test',
    'category': 'CAFE',
    'originalPrice': 1500,
    'price': 1001,
    'quantity': 8,
    'available': 3,
    'pickupStart': '2099-12-20T08:00:00Z',
    'pickupEnd': '2099-12-20T12:00:00Z',
    'status': 'ACTIVE',
    'suspendable': true,
    'contentHints': ['Çorba'],
    'allergens': ['MILK'],
  });

  test('integer money and committed units stay within the PATCH contract', () {
    expect(ManagedPackage.lira(1001), '10,01');
    expect(item.quantityError('4'), isNotNull);
    expect(item.quantityError('5'), isNull);
    expect(item.priceError('0', '1'), isNotNull);
    expect(item.priceError('0,01', '0,01'), isNull);
    expect(item.priceError('1', '0,99'), isNotNull);
    expect(item.priceError('0,001', '1'), isNotNull);
  });

  test('rejects stock below reservations before sending PATCH', () async {
    final api = _Api();
    await expectLater(
      item.update(
        api,
        name: item.title,
        normal: '15',
        sale: '10,01',
        units: '4',
        acceptsDonations: false,
        kind: item.category,
        selected: item.allergens,
        content: item.hints,
        image: '',
        from: item.start,
        until: item.end,
      ),
      throwsFormatException,
    );
    verifyZeroInteractions(api);
  });

  test(
    'PATCH sends the complete editable input without ownership or computed stock',
    () async {
      final api = _Api();
      when(
        () => api.patch<Map<String, dynamic>>(
          item.path,
          data: any(named: 'data'),
        ),
      ).thenAnswer((_) async => {'id': item.id});
      await item.update(
        api,
        name: item.title,
        normal: '15',
        sale: '10,01',
        units: '6',
        acceptsDonations: false,
        kind: item.category,
        selected: item.allergens,
        content: item.hints,
        image: '',
        from: item.start,
        until: item.end,
      );
      final body =
          verify(
                () => api.patch<Map<String, dynamic>>(
                  item.path,
                  data: captureAny(named: 'data'),
                ),
              ).captured.single
              as Map<String, dynamic>;
      expect(body['price'], 1001);
      expect(body['quantity'], 6);
      expect(body['suspendable'], isFalse);
      expect(body['allergens'], ['MILK']);
      expect(body.containsKey('available'), isFalse);
      expect(body.containsKey('businessId'), isFalse);
    },
  );

  Future<void> mount(WidgetTester tester, _Api api) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(api)],
        child: MaterialApp(home: PackageDetailScreen(package: item)),
      ),
    );
  }

  testWidgets('editing prefills both prices and name', (tester) async {
    await mount(tester, _Api());
    await tester.tap(find.text('Düzenle'));
    await tester.pumpAndSettle();
    expect(find.text('10,01'), findsOneWidget);
    expect(find.text('15,00'), findsOneWidget);
    expect(find.text('Test'), findsOneWidget);
  });

  testWidgets(
    'removal requires confirmation and allows manual retry after timeout',
    (tester) async {
      final api = _Api();
      when(
        () => api.delete<void>(item.path),
      ).thenThrow(TimeoutException('offline'));
      await mount(tester, api);
      await tester.tap(find.text('Yayından kaldır'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      verifyNever(() => api.delete<void>(item.path));
      await tester.tap(find.text('Yayından kaldır'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Kaldır'));
      await tester.pumpAndSettle();
      verify(() => api.delete<void>(item.path)).called(1);
      expect(find.text('Yayından kaldır'), findsOneWidget);
    },
  );

  test('only stale package responses require a refresh', () {
    for (final status in [400, 404, 409, 500, 503, null]) {
      final error = ApiError(code: ApiErrorCode.unknown, statusCode: status);
      expect(
        PackageEditController.needsRefresh(error),
        status == 404 || status == 409,
      );
    }
  });
}
