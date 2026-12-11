import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/features/customer/discover/domain/nearby_package.dart';
import 'package:sonlokma/features/customer/discover/presentation/widgets/package_image.dart';

Future<void> pump(WidgetTester t, Widget w) =>
    t.pumpWidget(MaterialApp(home: SizedBox.square(dimension: 96, child: w)));

String? assetOf(WidgetTester t) {
  final img = t.widget<Image>(find.byKey(const Key('package_illustration')));
  final provider = img.image;
  if (provider is ResizeImage) return (provider.imageProvider as AssetImage).assetName;
  return (provider as AssetImage).assetName;
}

void main() {
  test('her işletme türünün kendi illüstrasyonu var', () {
    final paths = BusinessCategory.values.map(PackageImage.illustrationFor).toSet();
    expect(paths, hasLength(BusinessCategory.values.length));
  });

  testWidgets('illüstrasyon dosyaları uygulamaya paketlenmiş', (t) async {
    for (final c in BusinessCategory.values) {
      final data = await rootBundle.load(PackageImage.illustrationFor(c));
      expect(data.lengthInBytes, greaterThan(0), reason: c.name);
    }
  });

  testWidgets('fotoğraf yoksa türüne uygun illüstrasyon gösterilir', (t) async {
    await pump(t, const PackageImage(url: null, category: BusinessCategory.CAFE, cacheWidth: 192));
    expect(find.byKey(const Key('package_photo')), findsNothing);
    expect(assetOf(t), 'assets/illustrations/cafe.webp');
  });

  testWidgets('boş adres de fotoğraf yok sayılır', (t) async {
    await pump(t, const PackageImage(url: '', category: BusinessCategory.MARKET));
    expect(assetOf(t), 'assets/illustrations/market.webp');
  });

  testWidgets('fotoğraf varsa fotoğraf gösterilir', (t) async {
    await pump(t, const PackageImage(url: 'https://cdn.example/p.jpg', category: BusinessCategory.BAKERY));
    expect(find.byKey(const Key('package_photo')), findsOneWidget);
    expect(find.byKey(const Key('package_illustration')), findsNothing);
  });

  testWidgets('fotoğraf açılamazsa illüstrasyona düşer', (t) async {
    await pump(t, const PackageImage(url: 'https://cdn.example/p.jpg', category: BusinessCategory.RESTAURANT));
    await t.pumpAndSettle();
    expect(assetOf(t), 'assets/illustrations/restaurant.webp');
  });

  group('"Temsili görsel" etiketi gerçekte gösterilen görsele bağlı', () {
    const label = Key('photo_representative');

    testWidgets('adres yoksa illüstrasyonla birlikte etiket görünür', (t) async {
      await pump(t, const PackageImage(url: null, category: BusinessCategory.CAFE, showLabel: true));
      expect(find.byKey(label), findsOneWidget);
    });

    testWidgets('adres boşsa etiket görünür', (t) async {
      await pump(t, const PackageImage(url: '', category: BusinessCategory.CAFE, showLabel: true));
      expect(find.byKey(label), findsOneWidget);
    });

    testWidgets('fotoğraf açılamayınca illüstrasyona düşer ve etiket görünür', (t) async {
      await pump(t, const PackageImage(
          url: 'https://cdn.example/p.jpg', category: BusinessCategory.BAKERY, showLabel: true));
      expect(find.byKey(label), findsNothing); // henüz yükleniyor
      await t.pumpAndSettle();
      expect(find.byKey(const Key('package_illustration')), findsOneWidget);
      expect(find.byKey(label), findsOneWidget);
    });

    testWidgets('gerçek fotoğrafta etiket yok', (t) async {
      await pump(t, const PackageImage(
          url: 'https://cdn.example/p.jpg', category: BusinessCategory.BAKERY, showLabel: true));
      expect(find.byKey(const Key('package_photo')), findsOneWidget);
      expect(find.byKey(label), findsNothing);
    });

    testWidgets('işletme fotoğrafı temsili diye işaretlediyse etiket görünür', (t) async {
      await pump(t, const PackageImage(
          url: 'https://cdn.example/p.jpg',
          category: BusinessCategory.BAKERY,
          representative: true,
          showLabel: true));
      expect(find.byKey(const Key('package_photo')), findsOneWidget);
      expect(find.byKey(label), findsOneWidget);
    });

    testWidgets('showLabel kapalıysa hiçbir durumda etiket yok', (t) async {
      await pump(t, const PackageImage(url: null, category: BusinessCategory.CAFE));
      expect(find.byKey(label), findsNothing);
    });
  });
}
