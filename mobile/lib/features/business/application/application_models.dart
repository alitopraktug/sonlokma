import '../package_form/domain/package_options.dart';

enum ApplicationStatus { fresh, pending, approved, rejected }

ApplicationStatus profileStatus(Map<String, dynamic> json) {
  // The authenticated profile exposes loginEmail only for a verified identity.
  final loginEmail = json['loginEmail'];
  final hasVerifiedIdentity =
      json['phoneVerified'] == true ||
      (loginEmail is String && loginEmail.trim().isNotEmpty);
  if (json['role'] != 'BUSINESS' ||
      !hasVerifiedIdentity ||
      !json.containsKey('businessStatus')) {
    throw const FormatException('Missing business profile');
  }
  return switch (json['businessStatus']) {
    null => ApplicationStatus.fresh,
    'PENDING' => ApplicationStatus.pending,
    'APPROVED' => ApplicationStatus.approved,
    'REJECTED' => ApplicationStatus.rejected,
    _ => throw const FormatException('Unknown application state'),
  };
}

class ApplicationArea {
  const ApplicationArea(this.id, this.name, this.district, this.city);

  final String id, name, district, city;
  String get label => '$name · $district / $city';

  factory ApplicationArea.fromJson(Map<String, dynamic> row) => ApplicationArea(
    row['id'] as String,
    row['name'] as String,
    row['district'] as String,
    row['city'] as String,
  );
}

double? coordinate(String text, int max) {
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  if (value == null || !value.isFinite || value.abs() > max) return null;
  return value;
}

class BusinessApplication {
  const BusinessApplication({
    required this.name,
    required this.address,
    required this.category,
    required this.area,
    required this.latitude,
    required this.longitude,
  });

  final String name, address;
  final PackageCategory category;
  final ApplicationArea area;
  final double latitude, longitude;

  Map<String, dynamic> toJson() {
    if ([
          name,
          address,
          area.id,
        ].any((s) => s.trim().isEmpty || s.contains('\x00')) ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      throw const FormatException('Invalid application');
    }
    return {
      'name': name.trim(),
      'address': address.trim(),
      'category': category.code,
      'neighborhoodId': area.id,
      'lat': latitude,
      'lng': longitude,
    };
  }
}
