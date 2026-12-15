import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/geo_point.dart';
import '../../domain/nearby_package.dart';

/// OpenStreetMap karoları: API anahtarı ve ücret yok.
/// OSM kullanım kuralı: uygulamayı tanıtan User-Agent ve görünür "© OpenStreetMap" yazısı.
/// Kullanıcı artarsa urlTemplate ücretli/kendi karo sunucusuyla değiştirilir.
TileLayer osmTileLayer() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.sonlokma.sonlokma',
      maxNativeZoom: 19,
    );

const osmAttribution = SimpleAttributionWidget(source: Text('© OpenStreetMap'));

LatLng toLatLng(GeoPoint p) => LatLng(p.lat, p.lng);

Color categoryColor(BusinessCategory c) => switch (c) {
      BusinessCategory.BAKERY => Colors.orange.shade700,
      BusinessCategory.CAFE => Colors.purple.shade400,
      BusinessCategory.RESTAURANT => Colors.red.shade600,
      BusinessCategory.MARKET => Colors.green.shade700,
    };

/// Harita iğnesi; ucu koordinata otursun diye alignment topCenter ile kullanılır.
class MapPin extends StatelessWidget {
  const MapPin({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Icon(Icons.location_on, color: color, size: 40, shadows: const [
        Shadow(blurRadius: 3, color: Colors.black38, offset: Offset(0, 1)),
      ]);
}
