import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_tokens.dart';
import '../widgets/business_section.dart';
import 'business_auth_input.dart';

/// Business entry presentation. Its caller owns requests and navigation.
class BusinessPhoneScreen extends StatefulWidget {
  const BusinessPhoneScreen({
    super.key,
    required this.onSend,
    this.initialPhone = '',
    this.busy = false,
    this.error,
  });

  final ValueChanged<String> onSend;
  final String initialPhone;
  final bool busy;
  final String? error;

  @override
  State<BusinessPhoneScreen> createState() => _BusinessPhoneScreenState();
}

class _BusinessPhoneScreenState extends State<BusinessPhoneScreen> {
  final _form = GlobalKey<FormState>();
  late final _phone = TextEditingController(text: widget.initialPhone);

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  void _submit() {
    if (!widget.busy && _form.currentState!.validate()) {
      widget.onSend(businessPhone(_phone.text)!);
    }
  }

  @override
  Widget build(BuildContext context) => _BusinessAuthPage(
    title: 'İşletme girişi',
    busy: widget.busy,
    error: widget.error,
    form: _form,
    children: [
      const Text('Telefon numaranla işletme hesabına giriş yap.'),
      const SizedBox(height: AppSizes.space2),
      TextFormField(
        controller: _phone,
        enabled: !widget.busy,
        decoration: const InputDecoration(
          labelText: 'Cep telefonu',
          prefixText: '+90 ',
          hintText: '5XX XXX XX XX',
        ),
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.done,
        onFieldSubmitted: (_) => _submit(),
        validator: (value) => businessPhone(value ?? '') == null
            ? 'Örnek: 532 123 45 67'
            : null,
      ),
      const SizedBox(height: AppSizes.space2),
      BusinessAction(
        label: 'SMS kodu gönder',
        onPressed: widget.busy ? null : _submit,
      ),
    ],
  );
}

/// SMS presentation. The caller supplies the actual resend window.
class BusinessOtpScreen extends StatefulWidget {
  const BusinessOtpScreen({
    super.key,
    required this.maskedPhone,
    required this.resendSeconds,
    required this.onVerify,
    required this.onResend,
    required this.onChangePhone,
    this.busy = false,
    this.error,
  });

  final String maskedPhone;
  final int resendSeconds;
  final ValueChanged<String> onVerify;
  final VoidCallback onResend;
  final VoidCallback onChangePhone;
  final bool busy;
  final String? error;

  @override
  State<BusinessOtpScreen> createState() => _BusinessOtpScreenState();
}

class _BusinessOtpScreenState extends State<BusinessOtpScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() {
    if (!widget.busy && _form.currentState!.validate()) {
      widget.onVerify(_code.text);
    }
  }

  @override
  Widget build(BuildContext context) => _BusinessAuthPage(
    title: 'SMS kodunu gir',
    busy: widget.busy,
    error: widget.error,
    form: _form,
    children: [
      Text('${widget.maskedPhone} numarasına gelen altı haneli kodu gir.'),
      const SizedBox(height: AppSizes.space2),
      TextFormField(
        controller: _code,
        enabled: !widget.busy,
        decoration: const InputDecoration(labelText: 'Doğrulama kodu'),
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.oneTimeCode],
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(6),
        ],
        onFieldSubmitted: (_) => _submit(),
        validator: (value) => isBusinessOtp(value ?? '')
            ? null
            : 'Altı haneli doğrulama kodunu gir.',
      ),
      const SizedBox(height: AppSizes.space1),
      const Text('Kod 3 dakika geçerli.'),
      TextButton(
        onPressed: widget.busy || widget.resendSeconds > 0
            ? null
            : widget.onResend,
        child: Text(
          widget.resendSeconds > 0
              ? '${widget.resendSeconds} saniye sonra yeni kod isteyebilirsin.'
              : 'Kodu yeniden gönder',
        ),
      ),
      BusinessAction(
        label: 'Kodu doğrula',
        onPressed: widget.busy ? null : _submit,
      ),
      const SizedBox(height: AppSizes.space1),
      BusinessAction(
        label: 'Numarayı değiştir',
        secondary: true,
        onPressed: widget.busy ? null : widget.onChangePhone,
      ),
    ],
  );
}

class _BusinessAuthPage extends StatelessWidget {
  const _BusinessAuthPage({
    required this.title,
    required this.form,
    required this.busy,
    required this.error,
    required this.children,
  });

  final String title;
  final GlobalKey<FormState> form;
  final bool busy;
  final String? error;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('SonLokma')),
    body: Form(
      key: form,
      child: BusinessSection(
        title: title,
        children: [
          if (busy) ...[
            const Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'İşlem sürüyor',
              ),
            ),
            const SizedBox(height: AppSizes.space2),
          ],
          if (error case final message?) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
            const SizedBox(height: AppSizes.space2),
          ],
          ...children,
        ],
      ),
    ),
  );
}
