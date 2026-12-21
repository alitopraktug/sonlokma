import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/api_error.dart';
import 'package:sonlokma/features/business/qr/data/business_qr_repository.dart';
import 'package:sonlokma/features/business/qr/presentation/business_qr_screen.dart';

class MockQrRepository extends Mock implements BusinessQrRepository {}

void main() {
  late MockQrRepository repository;

  final field = find.byKey(const Key('business_qr_short_code'));
  final submit = find.text('Teslimatı doğrula');

  setUp(() {
    repository = MockQrRepository();
  });

  Future<void> openScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [businessQrRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: Scaffold(body: BusinessQrScreen())),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> submitCode(WidgetTester tester, String code) async {
    await tester.enterText(field, code);
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump();
  }

  testWidgets('renders manual verification form', (tester) async {
    await openScreen(tester);

    expect(field, findsOneWidget);
    expect(submit, findsOneWidget);
  });

  testWidgets('invalid input does not call API', (tester) async {
    await openScreen(tester);
    await submitCode(tester, '123');

    expect(find.text('6 karakterli geçerli bir kod gir.'), findsOneWidget);

    verifyZeroInteractions(repository);
  });

  testWidgets('successful delivery and reset', (tester) async {
    when(
      () => repository.verifyShortCode('ABC123'),
    ).thenAnswer((_) async => {'status': 'PICKED_UP'});

    await openScreen(tester);
    await submitCode(tester, 'abc123');
    await tester.pumpAndSettle();

    expect(find.text('Teslimat başarılı'), findsOneWidget);

    verify(() => repository.verifyShortCode('ABC123')).called(1);

    await tester.tap(find.text('Yeni teslimat'));
    await tester.pumpAndSettle();

    expect(field, findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
  });

  for (final code in [
    ApiErrorCode.qrInvalid,
    ApiErrorCode.qrExpired,
    ApiErrorCode.qrAlreadyUsed,
    ApiErrorCode.rateLimited,
    ApiErrorCode.forbidden,
    ApiErrorCode.network,
  ]) {
    testWidgets('shows ${code.wire} message', (tester) async {
      final error = ApiError(code: code);

      when(
        () => repository.verifyShortCode('ABC123'),
      ).thenAnswer((_) async => throw error);

      await openScreen(tester);
      await submitCode(tester, 'ABC123');
      await tester.pumpAndSettle();

      expect(find.text(error.userMessage), findsOneWidget);
      expect(find.text('Teslimat başarılı'), findsNothing);
      expect(submit, findsOneWidget);
    });
  }

  testWidgets('blocks additional submission while loading', (tester) async {
    final pending = Completer<Map<String, dynamic>>();

    when(
      () => repository.verifyShortCode('ABC123'),
    ).thenAnswer((_) => pending.future);

    await openScreen(tester);
    await submitCode(tester, 'ABC123');

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(submit, findsNothing);
    expect(tester.widget<TextField>(field).enabled, isFalse);

    pending.complete({'status': 'PICKED_UP'});

    await tester.pumpAndSettle();

    expect(find.text('Teslimat başarılı'), findsOneWidget);

    verify(() => repository.verifyShortCode('ABC123')).called(1);
  });

  testWidgets('unexpected status does not display success', (tester) async {
    when(
      () => repository.verifyShortCode('ABC123'),
    ).thenAnswer((_) async => {'status': 'PAID'});

    await openScreen(tester);
    await submitCode(tester, 'ABC123');
    await tester.pumpAndSettle();

    expect(find.text('Teslimat başarılı'), findsNothing);
    expect(find.byKey(const Key('business_qr_error')), findsOneWidget);
  });
}
