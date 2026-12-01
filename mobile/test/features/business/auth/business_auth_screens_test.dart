import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/features/business/presentation/auth/business_auth_screens.dart';

void main() {
  testWidgets('phone form validates input and submits an E.164 number', (
    tester,
  ) async {
    String? phone;
    await tester.pumpWidget(
      MaterialApp(home: BusinessPhoneScreen(onSend: (value) => phone = value)),
    );

    await tester.tap(find.text('SMS kodu gönder'));
    await tester.pump();
    expect(find.text('Örnek: 532 123 45 67'), findsOneWidget);
    expect(phone, isNull);

    for (final input in ['0532 123-45-67', '+90 532-123-45-67']) {
      phone = null;
      await tester.enterText(find.byType(TextFormField), input);
      await tester.tap(find.text('SMS kodu gönder'));
      expect(phone, '+905321234567', reason: input);
    }
  });

  testWidgets('SMS screen gates resend and verification by request state', (
    tester,
  ) async {
    var resends = 0;
    String? code;

    Future<void> show(int seconds, {bool busy = false, String? error}) =>
        tester.pumpWidget(
          MaterialApp(
            home: BusinessOtpScreen(
              maskedPhone: '+90 5•• ••• •• 42',
              resendSeconds: seconds,
              busy: busy,
              error: error,
              onVerify: (value) => code = value,
              onResend: () => resends++,
              onChangePhone: () {},
            ),
          ),
        );

    FilledButton verify() => tester.widget(find.byType(FilledButton));
    TextButton resend() => tester.widget(find.byType(TextButton));

    await show(60);
    expect(resend().onPressed, isNull);
    expect(find.textContaining('60'), findsOneWidget);
    expect(find.textContaining('+90 5•• ••• •• 42'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '012345');
    await show(0, busy: true);
    expect(verify().onPressed, isNull);
    expect(resend().onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await show(0, error: 'Kodun süresi doldu.');
    expect(find.text('Kodun süresi doldu.'), findsOneWidget);
    await tester.tap(find.text('Kodu doğrula'));
    expect(code, '012345');
    await tester.tap(find.text('Kodu yeniden gönder'));
    expect(resends, 1);
  });
}
