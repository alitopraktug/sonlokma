import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/auth/auth_repository.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_tokens.dart';
import 'login_input.dart';

/// Giriş 2/2: SMS veya e-postayla gelen kod. Yeni kullanıcıysa backend `VALIDATION_ERROR` döner (kod harcanmaz);
/// o zaman ad + KVKK adımı açılır ve aynı kodla tekrar doğrulanır. Başarıda yönlendirmeyi
/// router yapar (role göre müşteri veya işletme alanı).
class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({super.key, required this.identity, this.resendAfter = const Duration(seconds: 60)});

  /// E.164 telefon ya da e-posta.
  final String identity;
  final Duration resendAfter;

  bool get isEmail => AppUser.isEmailIdentity(identity);

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _name = TextEditingController();
  bool _loading = false;
  bool _needsProfile = false;
  bool _kvkk = false;
  UserRole _role = UserRole.CUSTOMER;
  String? _error;
  late int _resendLeft = widget.resendAfter.inSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _resendLeft = widget.resendAfter.inSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_resendLeft <= 1) t.cancel();
      if (mounted) setState(() => _resendLeft--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_loading || !_form.currentState!.validate()) return;
    if (_needsProfile && !_kvkk) {
      setState(() => _error = 'Devam etmek için KVKK metnini onaylaman gerekiyor.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).verifyOtp(
            identity: widget.identity,
            code: _code.text,
            name: _needsProfile ? _name.text.trim() : null,
            kvkkAccepted: _needsProfile ? true : null,
            role: _needsProfile ? _role : null,
          );
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.code == ApiErrorCode.validationError && !_needsProfile) {
        setState(() => _needsProfile = true);
      } else {
        setState(() => _error = e.userMessage);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _error = null);
    try {
      await ref.read(authControllerProvider.notifier).sendOtp(widget.identity);
      _code.clear();
      _startTimer();
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(_needsProfile
              ? 'Hoş geldin'
              : widget.isEmail
                  ? 'E-posta kodu'
                  : 'SMS kodu')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSizes.space3),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_needsProfile) ...[
                  Text(widget.isEmail
                      ? '${widget.identity} adresine gelen 6 haneli kodu gir.'
                      : '${LoginInput.mask(widget.identity)} numarasına gelen 6 haneli kodu gir.'),
                  const SizedBox(height: AppSizes.space2),
                  TextFormField(
                    key: const Key('otp_input'),
                    controller: _code,
                    enabled: !_loading,
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _verify(),
                    decoration: const InputDecoration(labelText: 'Doğrulama kodu'),
                    validator: (v) => LoginInput.isOtp(v ?? '') ? null : '6 haneli kodu gir',
                  ),
                  const SizedBox(height: AppSizes.space1),
                  Text(
                      widget.isEmail
                          ? 'Kod 3 dakika geçerli. Gelmediyse spam klasörüne bak.'
                          : 'Kod 3 dakika geçerli.',
                      style: t.textTheme.bodySmall),
                  TextButton(
                    key: const Key('otp_resend'),
                    onPressed: _loading || _resendLeft > 0 ? null : _resend,
                    child: Text(_resendLeft > 0
                        ? '$_resendLeft sn sonra yeni kod isteyebilirsin'
                        : 'Kodu yeniden gönder'),
                  ),
                ] else ...[
                  Text('İlk girişin! Sana nasıl hitap edelim?', style: t.textTheme.titleMedium),
                  const SizedBox(height: AppSizes.space2),
                  TextFormField(
                    key: const Key('otp_name'),
                    controller: _name,
                    enabled: !_loading,
                    textCapitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.givenName],
                    decoration: const InputDecoration(labelText: 'Adın'),
                    validator: LoginInput.validateName,
                  ),
                  const SizedBox(height: AppSizes.space2),
                  SegmentedButton<UserRole>(
                    key: const Key('otp_role'),
                    segments: const [
                      ButtonSegment(
                          value: UserRole.CUSTOMER,
                          icon: Icon(Icons.shopping_bag_outlined),
                          label: Text('Müşteriyim', key: Key('otp_role_customer'))),
                      ButtonSegment(
                          value: UserRole.BUSINESS,
                          icon: Icon(Icons.storefront_outlined),
                          label: Text('İşletmeyim', key: Key('otp_role_business'))),
                    ],
                    selected: {_role},
                    onSelectionChanged:
                        _loading ? null : (s) => setState(() => _role = s.first),
                  ),
                  if (_role == UserRole.BUSINESS) ...[
                    const SizedBox(height: AppSizes.space1),
                    Text('İşletme hesabın, başvurun onaylanınca satışa açılır.',
                        style: t.textTheme.bodySmall),
                  ],
                  const SizedBox(height: AppSizes.space1),
                  CheckboxListTile(
                    key: const Key('otp_kvkk'),
                    value: _kvkk,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: _loading ? null : (v) => setState(() => _kvkk = v ?? false),
                    title: const Text('KVKK Aydınlatma Metni\'ni okudum ve kişisel verilerimin '
                        'işlenmesini kabul ediyorum.'),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: AppSizes.space1),
                  Semantics(
                    liveRegion: true,
                    child: Text(_error!,
                        key: const Key('otp_error'), style: TextStyle(color: t.colorScheme.error)),
                  ),
                ],
                const SizedBox(height: AppSizes.space2),
                FilledButton(
                  key: const Key('otp_submit'),
                  onPressed: _loading ? null : _verify,
                  child: _loading
                      ? const SizedBox.square(
                          dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(_needsProfile ? 'Devam et' : 'Doğrula'),
                ),
                if (!_needsProfile)
                  TextButton(
                    onPressed: _loading ? null : () => context.pop(),
                    child: Text(widget.isEmail ? 'E-postayı değiştir' : 'Numarayı değiştir'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
