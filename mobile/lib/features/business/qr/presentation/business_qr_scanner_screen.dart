import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class BusinessQrScannerScreen extends StatefulWidget {
  const BusinessQrScannerScreen({super.key});

  @override
  State<BusinessQrScannerScreen> createState() =>
      _BusinessQrScannerScreenState();
}

class _BusinessQrScannerScreenState extends State<BusinessQrScannerScreen> {
  bool _handled = false;

  void _onDetect(BarcodeCapture capture) {
    if (_handled || !mounted) return;

    for (final barcode in capture.barcodes) {
      if (barcode.format != BarcodeFormat.qrCode) continue;
      final token = barcode.rawValue?.trim();

      if (token == null || token.isEmpty) continue;

      if (!RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(token)) {
        continue;
      }

      _handled = true;
      Navigator.of(context).pop(token);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('QR kodu tara')),
      body: Column(
        children: [
          Expanded(
            child: MobileScanner(
              onDetect: _onDetect,
              errorBuilder: (context, error) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    error.errorCode == MobileScannerErrorCode.permissionDenied
                        ? 'Kamera izni kapalı. Ayarlardan izin ver veya manuel kod gir.'
                        : 'Kamera başlatılamadı. Manuel kod girişini kullan.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Müşterinin teslimat QR kodunu kameraya göster.',
              textAlign: TextAlign.center,
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Manuel kod gir'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
