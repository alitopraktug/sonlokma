import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../presentation/package_connection.dart';
import '../domain/package_form_validation.dart';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../presentation/widgets/business_section.dart';
import '../domain/package_options.dart';

class PackagePreviewScreen extends StatelessWidget {
  const PackagePreviewScreen({
    super.key,
    required this.title,
    required this.category,
    required this.description,
    required this.contentHints,
    required this.allergens,
    required this.photoUrl,
    required this.originalPrice,
    required this.price,
    required this.quantity,
    required this.pickupDate,
    required this.pickupStart,
    required this.pickupEnd,
    required this.suspendable,
  });

  final String title;
  final PackageCategory category;
  final String description;
  final List<String> contentHints;
  final List<PackageAllergen> allergens;
  final String photoUrl;
  final int originalPrice;
  final int price;
  final int quantity;
  final DateTime pickupDate;
  final TimeOfDay pickupStart;
  final TimeOfDay pickupEnd;
  final bool suspendable;

  @override
  Widget build(BuildContext context) {
    final localization = MaterialLocalizations.of(context);
    final start = localization.formatTimeOfDay(
      pickupStart,
      alwaysUse24HourFormat: true,
    );
    final end = localization.formatTimeOfDay(
      pickupEnd,
      alwaysUse24HourFormat: true,
    );
    final discount = (originalPrice - price) * 100 ~/ originalPrice;
    return BusinessSection(
      title: 'Önizle ve yayınla',
      children: [
        _card([
          _photo(context),
          const SizedBox(height: AppSizes.space2),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          Text('${category.label} · $quantity paket'),
          Text(
            '${localization.formatMediumDate(pickupDate)} · $start–$end (Türkiye)',
          ),
          const SizedBox(height: AppSizes.space1),
          Text(
            Fmt.kurus(originalPrice),
            style: const TextStyle(decoration: TextDecoration.lineThrough),
          ),
          Text('${Fmt.kurus(price)} · %$discount indirim'),
          if (description.isNotEmpty) ...[
            const SizedBox(height: AppSizes.space1),
            Text('Önizleme notu (yayınlanmaz) · $description'),
          ],
        ]),
        const SizedBox(height: AppSizes.space2),
        _card([
          const Text('Genellikle içinde'),
          Text(
            contentHints.isEmpty
                ? 'İçerik ipucu eklenmedi.'
                : contentHints.join(', '),
          ),
          const Divider(),
          const Text('Olası alerjenler'),
          Text(
            allergens.isEmpty
                ? 'Alerjen bilgisi eklenmedi.'
                : allergens.map((item) => item.label).join(', '),
          ),
          const Divider(),
          Text(suspendable ? 'Askıya açık' : 'Askıya kapalı'),
        ]),
        const SizedBox(height: AppSizes.space2),
        if (context
                .dependOnInheritedWidgetOfExactType<
                  UncontrolledProviderScope
                >() !=
            null)
          PublishPackage(
            payload: {
              'title': title,
              'category': category.code,
              'contentHints': contentHints,
              'allergens': allergens.map((value) => value.code).toList(),
              'originalPrice': originalPrice,
              'price': price,
              'quantity': quantity,
              'pickupStart': PackageFormValidation.pickupUtc(
                pickupDate,
                pickupStart.hour,
                pickupStart.minute,
              ).toIso8601String(),
              'pickupEnd': PackageFormValidation.pickupUtc(
                pickupDate,
                pickupEnd.hour,
                pickupEnd.minute,
              ).toIso8601String(),
              'suspendable': suspendable,
              if (photoUrl.isNotEmpty) 'photoUrl': photoUrl,
            },
          )
        else ...[
          const BusinessAction(label: 'Paketi yayınla'),
          const SizedBox(height: AppSizes.space1),
          BusinessAction(
            label: 'Düzenle',
            secondary: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ],
    );
  }

  Widget _photo(BuildContext context) {
    final palette = AppPalette.of(Theme.of(context).brightness);
    final placeholder = ColoredBox(
      color: palette.kraft,
      child: const Center(
        child: Icon(
          Icons.inventory_2_outlined,
          semanticLabel: 'Paket görseli yok',
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppSizes.radius),
      child: AspectRatio(
        aspectRatio: 2,
        child: photoUrl.isEmpty
            ? placeholder
            : Image.network(
                photoUrl,
                fit: BoxFit.cover,
                semanticLabel: 'Paket görseli',
                errorBuilder: (_, __, ___) => placeholder,
              ),
      ),
    );
  }

  Widget _card(List<Widget> children) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(AppSizes.space2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    ),
  );
}
