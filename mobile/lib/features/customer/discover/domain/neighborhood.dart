import 'geo_point.dart';

/// `GET /neighborhoods` öğesi. Konum izni olmayan kullanıcı keşfi buradan seçtiği mahalleyle yapar.
class Neighborhood {
  const Neighborhood({
    required this.id,
    required this.name,
    required this.district,
    required this.city,
    required this.center,
  });

  factory Neighborhood.fromJson(Map<String, dynamic> j) {
    final c = j['center'] as Map<String, dynamic>;
    return Neighborhood(
      id: j['id'] as String,
      name: j['name'] as String,
      district: j['district'] as String,
      city: j['city'] as String,
      center: GeoPoint((c['lat'] as num).toDouble(), (c['lng'] as num).toDouble()),
    );
  }

  final String id;
  final String name;
  final String district;
  final String city;
  final GeoPoint center;

  /// "Caferağa, Kadıköy"
  String get label => '$name, $district';

  @override
  bool operator ==(Object other) => other is Neighborhood && other.id == id;
  @override
  int get hashCode => id.hashCode;
}
