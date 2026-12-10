import 'package:flutter/material.dart';

import '../../../../core/theme/app_tokens.dart';

/// İşletme ekranlarının ortak, kaydırılabilir içerik düzeni.
class BusinessSection extends StatelessWidget {
  const BusinessSection({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(Theme.of(context).brightness);
    return SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.all(AppSizes.space2),
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: palette.olive,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: AppSizes.space2),
          ...children,
        ],
      ),
    );
  }
}

/// Bu kart gerçek verinin henüz sunulamadığını açıkça belirtir.
class BusinessNotice extends StatelessWidget {
  const BusinessNotice({
    super.key,
    required this.title,
    required this.message,
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(Theme.of(context).brightness);
    return Card(
      margin: EdgeInsets.zero,
      color: palette.receipt,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSizes.radius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.space2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: palette.olive,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: AppSizes.space1),
            Text(message, style: TextStyle(color: palette.oliveMuted)),
          ],
        ),
      ),
    );
  }
}

/// Sonraki aşamadaki işlemler için devre dışı bırakılabilir ana eylem.
class BusinessAction extends StatelessWidget {
  const BusinessAction({
    super.key,
    required this.label,
    this.onPressed,
    this.secondary = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(Theme.of(context).brightness);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSizes.radius),
    );
    const minimumSize = Size.fromHeight(AppSizes.buttonHeight);
    if (secondary) {
      return OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: minimumSize,
          foregroundColor: palette.brick,
          side: BorderSide(color: palette.brick),
          shape: shape,
        ),
        child: Text(label),
      );
    }
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: minimumSize,
        backgroundColor: palette.brick,
        foregroundColor: palette.receipt,
        shape: shape,
      ),
      child: Text(label),
    );
  }
}
