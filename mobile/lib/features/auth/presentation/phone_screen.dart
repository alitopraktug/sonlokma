import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/network/api_error.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_tokens.dart';
import 'phone_input.dart';

/// Giriş 1/2: telefon numarası → SMS kodu gönder.
class PhoneScreen extends ConsumerStatefulWidget {
  const PhoneScreen({super.key});

  @override
  ConsumerState<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends ConsumerState<PhoneScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final phone = PhoneInput.toE164(_phone.text)!;
    setState(() => _loading = true);
    try {
      await ref.read(authControllerProvider.notifier).sendOtp(phone);
      if (mounted) context.push(Routes.otp, extra: phone);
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
                      key: const Key('phone_input'),
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      autofillHints: const [AutofillHints.telephoneNumber],
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Cep telefonu',
                        prefixText: '+90 ',
                        hintText: '5XX XXX XX XX',
                      ),
                      validator: PhoneInput.validatePhone,
                    ),
                    const SizedBox(height: AppSizes.space3),
                    FilledButton(
                      key: const Key('phone_submit'),
                      onPressed: _loading ? null : _submit,
                      child: _loading
                          ? const SizedBox.square(
                              dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('SMS kodu gönder'),
                    ),
                    const SizedBox(height: AppSizes.space2),
                    Text('Numarana tek kullanımlık bir doğrulama kodu göndereceğiz.',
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
