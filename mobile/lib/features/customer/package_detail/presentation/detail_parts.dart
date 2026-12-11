import 'package:flutter/material.dart';

import '../../../../core/theme/app_tokens.dart';

/// Paket detayının yapı taşları: bilgi kutucukları ve bölüm kartları.

/// Üç kısa bilgi: başlık üstte küçük, değer altta büyük.
class FactTile extends StatelessWidget {
  const FactTile({super.key, required this.icon, required this.label, required this.value, this.alert = false});
  final IconData icon;
  final String label;
  final String value;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    final color = alert ? t.colorScheme.error : palette.olive;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: palette.receipt,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.kraft.withValues(alpha: 0.6)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 14, color: palette.oliveMuted),
            const SizedBox(width: 4),
            Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.textTheme.labelSmall?.copyWith(color: palette.oliveMuted)),
            ),
          ]),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: TextStyle(
                    fontFamily: AppFonts.display, fontWeight: FontWeight.w700, fontSize: 16, color: color)),
          ),
        ]),
      ),
    );
  }
}

class FactRow extends StatelessWidget {
  const FactRow(this.tiles, {super.key});
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          tiles[i],
        ],
      ]);
}

/// Fiş kâğıdı görünümlü bölüm: başlık, kesikli çizgi, içerik.
class ReceiptSection extends StatelessWidget {
  const ReceiptSection({super.key, required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: palette.receipt,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.kraft.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: t.textTheme.titleMedium),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: CustomPaint(size: const Size(double.infinity, 1), painter: _Dashes(palette.kraft)),
        ),
        child,
      ]),
    );
  }
}

class _Dashes extends CustomPainter {
  _Dashes(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, 0), Offset(x + 3.5, 0), paint);
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color;
}

/// Görsel üstündeki yuvarlak düğme (geri).
class HeroCircleButton extends StatelessWidget {
  const HeroCircleButton({super.key, required this.icon, required this.tooltip, required this.onPressed});
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(Theme.of(context).brightness);
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Material(
        color: palette.receipt.withValues(alpha: 0.92),
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          icon: Icon(icon, color: palette.olive),
        ),
      ),
    );
  }
}
