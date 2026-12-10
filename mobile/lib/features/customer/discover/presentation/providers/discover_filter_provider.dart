import 'package:flutter/material.dart' show TimeOfDay;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/discover_repository.dart';
import '../../domain/geo_point.dart';
import '../../domain/nearby_package.dart';
import '../../domain/neighborhood.dart';

class DiscoverFilter {
  const DiscoverFilter({
    this.category,
    this.radiusKm = 3,
    this.maxPrice,
    this.pickupAfter,
    this.neighborhood,
    this.suspendedOnly = false,
  });

  static const radiusOptionsKm = [1, 3, 5];

  final BusinessCategory? category;
  final int radiusKm;
  final int? maxPrice; // kuruş
  final TimeOfDay? pickupAfter; // bugün, yerel saat

  /// Seçilirse keşif konum yerine bu mahalleyle yapılır (mesafe filtresi devre dışı).
  final Neighborhood? neighborhood;

  /// Yalnız askıda paketi olan işletmeler.
  final bool suspendedOnly;

  bool get isDefault =>
      category == null &&
      radiusKm == 3 &&
      maxPrice == null &&
      pickupAfter == null &&
      neighborhood == null &&
      !suspendedOnly;

  /// Filtre rozetindeki sayı. Mahalle ekranda ayrı bir çipte gösterildiği için sayılmaz.
  int get activeCount => [
        category != null,
        radiusKm != 3 && neighborhood == null,
        maxPrice != null,
        pickupAfter != null,
        suspendedOnly,
      ].where((b) => b).length;

  NearbyQuery toQuery(GeoPoint center, {int limit = 50}) {
    DateTime? after;
    if (pickupAfter != null) {
      final now = DateTime.now();
      after = DateTime(now.year, now.month, now.day, pickupAfter!.hour, pickupAfter!.minute);
    }
    return NearbyQuery(
      center: center,
      radiusMeters: radiusKm * 1000,
      category: category,
      maxPrice: maxPrice,
      pickupAfter: after, // repository UTC'ye çevirir
      neighborhoodId: neighborhood?.id,
      suspendedOnly: suspendedOnly,
      limit: limit,
    );
  }

  // copyWith yerine açık kurucu: nullable alanları "temizle" diyebilmek için.
  DiscoverFilter _with({
    Object? category = _keep,
    int? radiusKm,
    Object? maxPrice = _keep,
    Object? pickupAfter = _keep,
    Object? neighborhood = _keep,
    bool? suspendedOnly,
  }) =>
      DiscoverFilter(
        category: identical(category, _keep) ? this.category : category as BusinessCategory?,
        radiusKm: radiusKm ?? this.radiusKm,
        maxPrice: identical(maxPrice, _keep) ? this.maxPrice : maxPrice as int?,
        pickupAfter:
            identical(pickupAfter, _keep) ? this.pickupAfter : pickupAfter as TimeOfDay?,
        neighborhood:
            identical(neighborhood, _keep) ? this.neighborhood : neighborhood as Neighborhood?,
        suspendedOnly: suspendedOnly ?? this.suspendedOnly,
      );

  /// Filtre sayfasının taslağı için: tek alanı değiştir, gerisini koru.
  DiscoverFilter copyWith({
    Object? category = _keep,
    int? radiusKm,
    Object? maxPrice = _keep,
    Object? pickupAfter = _keep,
    bool? suspendedOnly,
  }) =>
      _with(
        category: category,
        radiusKm: radiusKm,
        maxPrice: maxPrice,
        pickupAfter: pickupAfter,
        suspendedOnly: suspendedOnly,
      );

  @override
  bool operator ==(Object other) =>
      other is DiscoverFilter &&
      other.category == category &&
      other.radiusKm == radiusKm &&
      other.maxPrice == maxPrice &&
      other.pickupAfter == pickupAfter &&
      other.neighborhood == neighborhood &&
      other.suspendedOnly == suspendedOnly;

  @override
  int get hashCode => Object.hash(category, radiusKm, maxPrice, pickupAfter, neighborhood, suspendedOnly);
}

const _keep = Object();

/// Filtre durumu Riverpod'da (rol dosyası gereği). Değişince nearbyProvider kendiliğinden
/// yeniden sorgular, çünkü build() içinde bunu watch ediyor.
class DiscoverFilterNotifier extends Notifier<DiscoverFilter> {
  @override
  DiscoverFilter build() => const DiscoverFilter();

  void setCategory(BusinessCategory? c) => state = state._with(category: c);
  void setRadiusKm(int km) => state = state._with(radiusKm: km);
  void setMaxPrice(int? kurus) => state = state._with(maxPrice: kurus);
  void setPickupAfter(TimeOfDay? t) => state = state._with(pickupAfter: t);
  void setNeighborhood(Neighborhood? n) => state = state._with(neighborhood: n);
  void setSuspendedOnly(bool v) => state = state._with(suspendedOnly: v);
  void apply(DiscoverFilter f) => state = f;

  /// Mahalle seçimi bir filtre değil, "nerede" sorusunun cevabı: temizlemede korunur.
  void reset() => state = DiscoverFilter(neighborhood: state.neighborhood);
}

final discoverFilterProvider =
    NotifierProvider<DiscoverFilterNotifier, DiscoverFilter>(DiscoverFilterNotifier.new);
