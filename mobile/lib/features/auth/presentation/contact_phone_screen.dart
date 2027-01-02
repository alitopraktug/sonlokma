import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_tokens.dart';
import 'login_input.dart';

/// E-postayla girenlerden istenen iletişim numarası. SMS ile doğrulanmaz; kullanıcı numarayı
/// okuyup doğru olduğunu kendisi onaylar.
///
/// İlk girişte zorunludur (router buraya yollar, kaydedince devam eder). [initial] verilirse
/// profildeki "numarayı değiştir" ekranıdır ve kaydedince `true` ile kapanır.
class ContactPhoneScreen extends ConsumerStatefulWidget {
  const ContactPhoneScreen({super.key, this.initial});

  /// Kayıtlı E.164 numara.
  final String? initial;

  @override
  ConsumerState<ContactPhoneScreen> createState() => _ContactPhoneScreenState();
}

class _ContactPhoneScreenState extends ConsumerState<ContactPhoneScreen> {
  final _form = GlobalKey<FormState>();
  late final _input = TextEditingController(text: widget.initial?.replaceFirst('+90', ''));
  bool _busy = false;
  String? _error;

  bool get _editing => widget.initial != null;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<bool> _confirm(String phone) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Numaran doğru mu?'),
          content: Text(LoginInput.pretty(phone),
              key: const Key('contact_phone_preview'), style: Theme.of(c).textTheme.headlineSmall),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Düzelt')),
            FilledButton(
              key: const Key('contact_phone_confirm'),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Evet, doğru'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final phone = LoginInput.toE164(_input.text)!;
    // Onay penceresi açıkken ikinci bir gönderim başlamasın.
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!await _confirm(phone) || !mounted) return;
      await ref.read(authControllerProvider.notifier).saveContactPhone(phone);
      if (mounted && _editing) Navigator.pop(context, true);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.userMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Telefon numaran')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSizes.space3),
          child: Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Siparişinle ilgili bir sorun olursa sana bu numaradan ulaşılır. '
                  'Kod göndermiyoruz, o yüzden numaranı dikkatli yaz.'),
              const SizedBox(height: AppSizes.space2),
              TextFormField(
                key: const Key('contact_phone_input'),
                controller: _input,
                enabled: !_busy,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumber],
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                    labelText: 'Cep telefonu', prefixText: '+90 ', hintText: '5XX XXX XX XX'),
                validator: LoginInput.validatePhone,
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSizes.space1),
                Semantics(
                  liveRegion: true,
                  child: Text(_error!,
                      key: const Key('contact_phone_error'),
                      style: TextStyle(color: t.colorScheme.error)),
                ),
              ],
              const SizedBox(height: AppSizes.space3),
              FilledButton(
                key: const Key('contact_phone_submit'),
                onPressed: _busy ? null : _submit,
                child: Text(_editing ? 'Kaydet' : 'Devam et'),
              ),
              if (!_editing)
                TextButton(
                  onPressed:
                      _busy ? null : () => ref.read(authControllerProvider.notifier).logout(),
                  child: const Text('Çıkış yap'),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
