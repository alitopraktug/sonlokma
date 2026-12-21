import 'dart:async';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_tokens.dart';

/// `reservationExpiresAt`'e kadar mm:ss. Kalan süre her saniye "şimdi"den yeniden hesaplanır
/// (sayaç düşürmek yerine) → uygulama arka plana gidip gelse de kaymaz.
/// Not: cihaz saati sunucudan saparsa birkaç saniye fark olabilir; backend TTL belirleyicidir.
class ReservationCountdown extends StatefulWidget {
  const ReservationCountdown({
    super.key,
    required this.expiresAt,
    required this.onExpired,
    this.now = DateTime.now,
    this.total = const Duration(minutes: 10),
  });

  final DateTime expiresAt;
  final VoidCallback onExpired;
  final DateTime Function() now;

  /// Rezervasyonun toplam süresi (kart 10 dk, havale 60 dk). Halkanın doluluğu için.
  final Duration total;

  @override
  State<ReservationCountdown> createState() => _ReservationCountdownState();
}

class _ReservationCountdownState extends State<ReservationCountdown> {
  Timer? _timer;
  late Duration _left = _compute();
  bool _fired = false;

  Duration _compute() {
    final d = widget.expiresAt.difference(widget.now());
    return d.isNegative ? Duration.zero : d;
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _tick());
  }

  void _tick() {
    if (!mounted) return;
    setState(() => _left = _compute());
    if (_left == Duration.zero && !_fired) {
      _fired = true;
      _timer?.cancel();
      widget.onExpired();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    final mm = _left.inMinutes.toString().padLeft(2, '0');
    final ss = (_left.inSeconds % 60).toString().padLeft(2, '0');
    final urgent = _left < const Duration(minutes: 1);
    final color = urgent ? t.colorScheme.error : palette.brick;
    final fraction = widget.total.inMilliseconds <= 0
        ? 0.0
        : (_left.inMilliseconds / widget.total.inMilliseconds).clamp(0.0, 1.0);
    return Semantics(
      label: 'Rezervasyonun bitmesine $mm dakika $ss saniye',
      child: Column(children: [
        Text('Paketin senin için ayrıldı', style: t.textTheme.titleMedium),
        const SizedBox(height: 14),
        SizedBox.square(
          dimension: 168,
          child: CustomPaint(
            painter: _Ring(fraction: fraction, color: color, track: palette.kraft.withValues(alpha: 0.55)),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(
                  '$mm:$ss',
                  key: const Key('countdown'),
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    fontWeight: FontWeight.w800,
                    fontSize: 40,
                    fontFeatures: const [FontFeature.tabularFigures()], // rakamlar zıplamasın
                    color: color,
                  ),
                ),
                Text('kaldı', style: t.textTheme.labelMedium?.copyWith(color: palette.oliveMuted)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text('içinde ödemeyi tamamla', style: t.textTheme.bodyMedium?.copyWith(color: palette.oliveMuted)),
      ]),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring({required this.fraction, required this.color, required this.track});
  final double fraction;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 10.0;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    canvas.drawArc(r, 0, math.pi * 2, false,
        Paint()..color = track..style = PaintingStyle.stroke..strokeWidth = stroke);
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * fraction, false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_Ring old) => old.fraction != fraction || old.color != color || old.track != track;
}
