import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/config/env.dart';
import '../../../core/network/api_error.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_tokens.dart';
import 'login_input.dart';

/// Giriş 1/2: telefon (SMS) ya da demo sürümünde e-posta ile kod iste.
/// Müşteri ve işletme aynı ekrandan girer; rolü ilk girişte [OtpScreen] sorar.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.useEmail = Env.emailLogin});

  final bool useEmail;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _input = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final identity =
        widget.useEmail ? LoginInput.toEmail(_input.text)! : LoginInput.toE164(_input.text)!;
    setState(() => _loading = true);
    try {
      await ref.read(authControllerProvider.notifier).sendOtp(identity);
      if (mounted) context.push(Routes.otp, extra: identity);
    } on ApiError catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.userMessage)));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final email = widget.useEmail;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSizes.space3),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(Icons.eco, size: 56, color: t.colorScheme.primary),
                    const SizedBox(height: AppSizes.space2),
                    Text('SonLokma', textAlign: TextAlign.center, style: t.textTheme.headlineMedium),
                    Text('Mahallenin gün sonu tezgâhı',
                        textAlign: TextAlign.center, style: t.textTheme.bodyMedium),
                    const SizedBox(height: AppSizes.space4),
                    TextFormField(
                      key: Key(email ? 'email_input' : 'phone_input'),
                      controller: _input,
                      keyboardType: email ? TextInputType.emailAddress : TextInputType.phone,
                      autocorrect: !email,
                      autofillHints: [
                        email ? AutofillHints.email : AutofillHints.telephoneNumber,
                      ],
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: email
                          ? const InputDecoration(labelText: 'E-posta', hintText: 'ad@ornek.com')
                          : const InputDecoration(
                              labelText: 'Cep telefonu',
                              prefixText: '+90 ',
                              hintText: '5XX XXX XX XX',
                            ),
                      validator: email ? LoginInput.validateEmail : LoginInput.validatePhone,
                    ),
                    const SizedBox(height: AppSizes.space3),
                    FilledButton(
                      key: const Key('login_submit'),
                      onPressed: _loading ? null : _submit,
                      child: _loading
                          ? const SizedBox.square(
                              dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : Text(email ? 'Kodu e-postama gönder' : 'SMS kodu gönder'),
                    ),
                    const SizedBox(height: AppSizes.space2),
                    Text(
                        '${email ? 'E-postana' : 'Numarana'} tek kullanımlık bir doğrulama kodu göndereceğiz.',
                        textAlign: TextAlign.center, style: t.textTheme.bodySmall),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
