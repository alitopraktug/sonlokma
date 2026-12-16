import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/geo_point.dart';
import '../../domain/nearby_package.dart';

/// OpenStreetMap karoları: API anahtarı ve ücret yok.
/// OSM karo politikası (operations.osmfoundation.org/policies/tiles): uygulamayı tanıtan
/// User-Agent, görünür "© OpenStreetMap contributors" atfı ve lisans adresi, karoların
/// önbelleğe alınması. flutter_map 8.2 karoları varsayılan olarak diskte önbellekler
/// (BuiltInMapCachingProvider, sunucunun Cache-Control süresine uyar).
/// Kullanıcı artarsa urlTemplate ücretli/kendi karo sunucusuyla değiştirilir.
TileLayer osmTileLayer() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.truncgil.sonlokma',
      maxNativeZoom: 19,
    );

/// Dar ekranda taşmasın diye alt satıra kayabilen, her zaman görünen atıf.
const osmAttribution = Align(
  alignment: Alignment.bottomRight,
  child: ColoredBox(
    color: Color(0xCCFFFFFF),
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Text(
        '© OpenStreetMap contributors · ODbL · openstreetmap.org/copyright',
        style: TextStyle(fontSize: 10, color: Colors.black87),
        textAlign: TextAlign.right,
      ),
    ),
  ),
);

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
