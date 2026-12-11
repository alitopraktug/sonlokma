import '../../../../core/auth/auth_repository.dart';

class Impact {
  const Impact({required this.packagesSaved, required this.moneySaved});
  final int packagesSaved;
  final int moneySaved; // kuruş

  // Yalnız gerçek veriden gelen değerler: ağırlık/CO₂ tahmini bilerek gösterilmiyor.
  factory Impact.fromJson(Map<String, dynamic> j) => Impact(
        packagesSaved: (j['packagesSaved'] as num?)?.toInt() ?? 0,
        moneySaved: (j['moneySaved'] as num?)?.toInt() ?? 0,
      );

}

class Profile {
  const Profile({required this.user, required this.impact});
  final AppUser user;
  final Impact impact;
}

abstract class ProfileRepository {
  Future<Profile> me();

  /// KVKK: DELETE /users/me (soft delete + anonimleştirme).
  Future<void> deleteAccount();
}
