import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../domain/order.dart';

/// Teslim Fişi: müşterinin kasada gösterdiği "fırın fişi". İşletme QR'ı okutur ya da
/// kamera çalışmazsa kısa kodu elle girer (işletme ekranları 11–12).
///
/// QR ve kod her zaman açık fiş kâğıdında: koyu temada da okuyucu sorunsuz okusun.
class DeliveryReceipt extends StatelessWidget {
  const DeliveryReceipt({super.key, required this.order, required this.ticket});

  final Order order;
  final QrTicket ticket;

  /// "5b1f0c3e-…" → "5B1F0C3E": fişte okunabilir sipariş numarası.
  static String receiptNo(String orderId) {
    final s = orderId.replaceAll('-', '').toUpperCase();
    return s.length <= 8 ? s : s.substring(0, 8);
  }

  static String _hm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.light; // fiş kâğıdı temadan bağımsız
    const mono = TextStyle(fontFamily: AppFonts.mono);
    final ink = palette.olive;
    final muted = palette.oliveMuted;
    final free = order.type == OrderType.CLAIM;

    Widget row(String label, String value, {Key? key}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Text(label, style: mono.copyWith(color: muted, fontSize: 13)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(value,
                  key: key,
                  textAlign: TextAlign.right,
                  style: mono.copyWith(color: ink, fontSize: 13)),
            ),
          ]),
        );

    final pickup = order.pickupStart != null && order.pickupEnd != null
        ? Fmt.timeRange(order.pickupStart!, order.pickupEnd!)
        : null;

    return ClipPath(
      clipper: const _ZigzagClipper(),
      child: ColoredBox(
        key: const Key('delivery_receipt'),
        color: palette.receipt,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('TESLİM FİŞİ',
                  textAlign: TextAlign.center,
                  style: mono.copyWith(color: ink, fontSize: 16, letterSpacing: 3)),
              if (order.businessName != null)
                Text(order.businessName!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontFamily: AppFonts.display, color: ink, fontSize: 20)),
              const _Dashes(),
              row('Fiş no', receiptNo(order.id), key: const Key('receipt_no')),
              if (order.packageTitle != null) row('Paket', order.packageTitle!),
              row('Adet', '${order.quantity}'),
              if (pickup != null) row('Teslim', pickup),
              row('Tutar', free ? 'Ücretsiz · Askıdan' : Fmt.kurus(order.totalPrice),
                  key: const Key('receipt_total')),
              const _Dashes(),
              Center(
                child: QrImageView(
                  key: const Key('qr_image'),
                  data: ticket.token,
                  size: 220,
                  backgroundColor: palette.receipt,
                  eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: ink),
                  dataModuleStyle:
                      QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: ink),
                  errorCorrectionLevel: QrErrorCorrectLevel.M,
                ),
              ),
              const SizedBox(height: 8),
              Text('Kamera okumazsa kod:',
                  textAlign: TextAlign.center, style: mono.copyWith(color: muted, fontSize: 12)),
              SelectableText(ticket.shortCode,
                  key: const Key('qr_short_code'),
                  textAlign: TextAlign.center,
                  style: mono.copyWith(color: ink, fontSize: 28, letterSpacing: 6)),
              const SizedBox(height: 4),
              Text('Kod ${_hm(ticket.expiresAt)}\'e kadar geçerli, sonra kendiliğinden yenilenir.',
                  key: const Key('receipt_expiry'),
                  textAlign: TextAlign.center,
                  style: mono.copyWith(color: muted, fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fişteki kesik çizgi.
class _Dashes extends StatelessWidget {
  const _Dashes();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text('- ' * 40,
            maxLines: 1,
            overflow: TextOverflow.clip,
            style: TextStyle(fontFamily: AppFonts.mono, color: AppPalette.light.kraft)),
      );
}

/// Üst ve alt kenarı yırtılmış fiş gibi tırtıklı keser.
class _ZigzagClipper extends CustomClipper<Path> {
  const _ZigzagClipper();
  static const _tooth = 8.0;

  @override
  Path getClip(Size size) {
    final p = Path()..moveTo(0, _tooth);
    for (var x = 0.0; x < size.width; x += _tooth * 2) {
      p
        ..lineTo(x + _tooth, 0)
        ..lineTo(x + _tooth * 2, _tooth);
    }
    p.lineTo(size.width, size.height - _tooth);
    for (var x = size.width; x > 0; x -= _tooth * 2) {
      p
        ..lineTo(x - _tooth, size.height)
        ..lineTo(x - _tooth * 2, size.height - _tooth);
    }
    return p..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> old) => false;
}
