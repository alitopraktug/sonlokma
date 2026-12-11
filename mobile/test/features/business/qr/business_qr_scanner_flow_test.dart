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
  final token = List.filled(43, 'A').join();

  setUp(() {
    repository = MockQrRepository();
  });

  Future<void> openScreen(WidgetTester tester, String? scannedValue) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [businessQrRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          home: Scaffold(
            body: BusinessQrScreen(scanOverride: (_) async => scannedValue),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final button = find.text('Kamera ile QR okut');

    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('scanned token completes delivery', (tester) async {
    when(() => repository.verifyToken(token))
        .thenAnswer((_) async => {'status': 'PICKED_UP'});

    await openScreen(tester, token);

    expect(find.text('Teslimat başarılı'), findsOneWidget);

    verify(() => repository.verifyToken(token)).called(1);
  });

  testWidgets('ignores a second scan tap while a scan is pending', (
    tester,
  ) async {
    final scan = Completer<String?>();
    var scanCount = 0;
    when(() => repository.verifyToken(token))
        .thenAnswer((_) async => {'status': 'PICKED_UP'});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [businessQrRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          home: Scaffold(
            body: BusinessQrScreen(
              scanOverride: (_) {
                scanCount++;
                return scan.future;
              },
            ),
          ),
        ),
      ),
    );
    final button = find.text('Kamera ile QR okut');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pump();
    expect(scanCount, 1);

    scan.complete(token);
    await tester.pumpAndSettle();
    verify(() => repository.verifyToken(token)).called(1);
  });

  testWidgets('cancelled scan sends no API request', (tester) async {
    await openScreen(tester, null);

    verifyZeroInteractions(repository);

    expect(find.byKey(const Key('business_qr_short_code')), findsOneWidget);
  });

  testWidgets('expired scanned token displays error', (tester) async {
    const error = ApiError(code: ApiErrorCode.qrExpired);

    when(() => repository.verifyToken(token))
        .thenAnswer((_) async => throw error);

    await openScreen(tester, token);

    expect(find.text(error.userMessage), findsOneWidget);
    expect(find.text('Teslimat başarılı'), findsNothing);
  });

  testWidgets('unexpected response does not confirm delivery', (tester) async {
    when(() => repository.verifyToken(token))
        .thenAnswer((_) async => {'status': 'PAID'});

    await openScreen(tester, token);

    expect(find.text('Teslimat başarılı'), findsNothing);
    expect(find.byKey(const Key('business_qr_error')), findsOneWidget);
  });
}
