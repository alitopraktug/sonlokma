import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/features/customer/discover/domain/geo_point.dart';
import 'package:sonlokma/features/customer/discover/domain/nearby_package.dart';
import 'package:sonlokma/features/customer/package_detail/domain/allergen_labels.dart';
import 'package:sonlokma/features/customer/package_detail/domain/package_detail.dart';
import 'package:sonlokma/features/customer/package_detail/presentation/package_info_section.dart';

PackageDetail detail({
  List<String> hints = const [],
  List<String> allergens = const [],
  bool suspendable = false,
  int suspendedAvailable = 0,
}) =>
    PackageDetail(
      id: 'p1',
      title: 'Akşam paketi',
      description: '',
      imageUrl: null,
      price: 8990,
      originalPrice: 25000,
      totalQuantity: 5,
      availableQuantity: 3,
      pickupStart: DateTime(2026, 12, 4, 18),
      pickupEnd: DateTime(2026, 12, 4, 20),
      status: PackageStatus.ACTIVE,
      business: const BusinessInfo(
        id: 'b1',
        name: 'Mahalle Fırını',
        category: BusinessCategory.BAKERY,
        address: 'Caferağa, Kadıköy',
        location: GeoPoint(40.98, 29.02),
      ),
      contentHints: hints,
      allergens: allergens,
      suspendable: suspendable,
      suspendedAvailable: suspendedAvailable,
    );

Future<void> pump(WidgetTester t, PackageDetail p) => t.pumpWidget(
      MaterialApp(home: Scaffold(body: SingleChildScrollView(child: PackageInfoSection(p)))),
    );

void main() {
  test('14 kontrat alerjeninin hepsinin Türkçe adı var, bilinmeyen kod gizlenmez', () {
    expect(allergenLabels, hasLength(14));
    expect(allergenLabel('MILK'), 'Süt');
    expect(allergenLabel('NEW_CODE'), 'NEW_CODE');
  });

  testWidgets('içerik ipuçları ve alerjenler Türkçe gösterilir', (t) async {
    await pump(t, detail(hints: ['Simit', 'Poğaça'], allergens: ['GLUTEN', 'SESAME']));
    expect(find.text('Simit'), findsOneWidget);
    expect(find.text('Poğaça'), findsOneWidget);
    expect(find.text('Gluten'), findsOneWidget);
    expect(find.text('Susam'), findsOneWidget);
    expect(find.textContaining('işletmeye mutlaka sor'), findsOneWidget);
    expect(find.byKey(const Key('suspended_info')), findsNothing);
  });

  testWidgets('bilgi yoksa boş bırakılmaz, açıkça söylenir', (t) async {
    await pump(t, detail());
    expect(find.byKey(const Key('content_hints_empty')), findsOneWidget);
    expect(find.byKey(const Key('allergens_empty')), findsOneWidget);
  });

  testWidgets('askı bilgisi: bekleyen paket sayısı ve askıya bırakılabilirlik', (t) async {
    await pump(t, detail(suspendable: true, suspendedAvailable: 4));
    expect(find.text('Bu işletmede askıda 4 paket bekliyor'), findsOneWidget);
    expect(find.text('Bu paketi başkası için askıya bırakabilirsin.'), findsOneWidget);

    await pump(t, detail(suspendable: true));
    expect(find.text('Bu işletmede askıda paket yok'), findsOneWidget);
  });
}
