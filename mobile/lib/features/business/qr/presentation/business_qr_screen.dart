import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../reads/read_repository.dart';
import '../../presentation/widgets/business_section.dart';
import '../data/business_qr_repository.dart';
import 'business_qr_scanner_screen.dart';

class BusinessQrScreen extends ConsumerStatefulWidget {
  const BusinessQrScreen({super.key, this.scanOverride});

  final Future<String?> Function(BuildContext)? scanOverride;

  @override
  ConsumerState<BusinessQrScreen> createState() => _BusinessQrScreenState();
}

class _BusinessQrScreenState extends ConsumerState<BusinessQrScreen> {
  final _controller = TextEditingController();

  bool _scanning = false;
  bool _loading = false;
  bool _success = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    if (_scanning || _loading || _success) return;
    setState(() => _scanning = true);
    String? token;
    try {
      token = widget.scanOverride != null
          ? await widget.scanOverride!(context)
          : await Navigator.of(context).push<String>(
              MaterialPageRoute<String>(
                builder: (_) => const BusinessQrScannerScreen(),
              ),
            );
    } finally {
      if (mounted) setState(() => _scanning = false);
    }

    if (!mounted || token == null) return;

    await _verify(token: token);
  }

  Future<void> _verify({String? token}) async {
    if (_scanning || _loading || _success) return;

    final code = _controller.text.trim().toUpperCase();

    if (token == null && !RegExp(r'^[A-Z0-9]{6}$').hasMatch(code)) {
      setState(() => _error = '6 karakterli geçerli bir kod gir.');
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
      _error = null;
      _success = false;
    });

    try {
      final repository = ref.read(businessQrRepositoryProvider);
      final result = token == null
          ? await repository.verifyShortCode(code)
          : await repository.verifyToken(token);

      if (!mounted) return;

      if (result['status'] != 'PICKED_UP') {
        setState(() {
          _error = 'Teslimat durumu doğrulanamadı. Siparişi kontrol et.';
        });
        return;
      }

      ref.invalidate(businessOrdersProvider);
      ref.invalidate(businessPoolProvider);
      setState(() {
        _success = true;
        _controller.clear();
      });
    } on ApiError catch (error) {
      if (!mounted) return;
      setState(() => _error = error.userMessage);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Teslimat sonucu alınamadı. Sipariş durumunu kontrol et.';
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return BusinessSection(
      title: 'QR okut',
      children: [
        if (_success) ...[
          const Icon(Icons.check_circle_outline, size: 72, color: Colors.green),
          const SizedBox(height: AppSizes.space2),
          const BusinessNotice(
            title: 'Teslimat başarılı',
            message: 'Sipariş başarıyla teslim edildi.',
          ),
          const SizedBox(height: AppSizes.space2),
          BusinessAction(
            label: 'Yeni teslimat',
            onPressed: () => setState(() {
              _success = false;
              _error = null;
            }),
          ),
        ] else ...[
          const Icon(Icons.qr_code_scanner, size: 72),
          const SizedBox(height: AppSizes.space2),
          const BusinessNotice(
            title: 'Manuel kod ile teslimat',
            message: 'Müşterinin gösterdiği 6 karakterli kodu gir.',
          ),
          const SizedBox(height: AppSizes.space2),
          if (!_loading) ...[
            BusinessAction(
              label: 'Kamera ile QR okut',
              secondary: true,
              onPressed: () async {
                await _scan();
              },
            ),
            const SizedBox(height: AppSizes.space2),
          ],
          TextField(
            key: const Key('business_qr_short_code'),
            controller: _controller,
            enabled: !_loading,
            maxLength: 6,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Teslimat kodu',
              hintText: 'ABC123',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) async {
              await _verify();
            },
            onChanged: (_) {
              if (_error != null) {
                setState(() => _error = null);
              }
            },
          ),
          if (_error != null) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                key: const Key('business_qr_error'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
            const SizedBox(height: AppSizes.space2),
          ],
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else
            BusinessAction(
              label: 'Teslimatı doğrula',
              onPressed: () async {
                await _verify();
              },
            ),
        ],
      ],
    );
  }
}
