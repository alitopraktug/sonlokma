import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/features/business/application/application_models.dart';
import 'package:sonlokma/features/business/application/application_repository.dart';
import 'package:sonlokma/features/business/application/business_application_gate.dart';

void main() {
  Future<void> mount(
    WidgetTester tester,
    Future<ApplicationStatus> Function() read,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          applicationStatusProvider.overrideWith((ref) => read()),
          applicationAreasProvider.overrideWith(
            (ref) async => [
              const ApplicationArea('area-id', 'Test', 'İlçe', 'Şehir'),
            ],
          ),
        ],
        child: const MaterialApp(
          home: BusinessApplicationGate(child: Text('Panel')),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('pending owner can refresh, only approval reveals the panel', (
    tester,
  ) async {
    var status = ApplicationStatus.pending;
    await mount(tester, () async => status);
    expect(find.text('Başvurun inceleniyor'), findsOneWidget);
    expect(find.text('Panel'), findsNothing);
    status = ApplicationStatus.approved;
    await tester.tap(find.text('Durumu yenile'));
    await tester.pumpAndSettle();
    expect(find.text('Panel'), findsOneWidget);
  });

  testWidgets(
    'missing profile stays closed, retry and reapply show the blank form',
    (tester) async {
      var calls = 0;
      await mount(tester, () async {
        if (calls++ == 0) throw const FormatException();
        return ApplicationStatus.rejected;
      });
      expect(find.text('Panel'), findsNothing);
      await tester.tap(find.text('Tekrar dene'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yeniden başvur'));
      await tester.pumpAndSettle();
      expect(find.text('İşletme adı'), findsOneWidget);
      expect(find.text('Mahalle'), findsOneWidget);
      expect(find.text('Panel'), findsNothing);
    },
  );

  testWidgets('empty submission does not leave the form', (tester) async {
    await mount(tester, () async => ApplicationStatus.fresh);
    final send = find.text('Başvuruyu gönder');
    await tester.scrollUntilVisible(send, 130, scrollable: find.byType(Scrollable).first);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.text('Mahalle seçin.'), findsOneWidget);
    expect(find.text('Kategori seçin.'), findsOneWidget);
    expect(find.text('Panel'), findsNothing);
  });
}
