import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/core/auth/auth_repository.dart';
import 'package:sonlokma/core/router/app_router.dart';
import 'package:sonlokma/features/business/navigation/business_destination.dart';

AppUser user(UserRole role) => AppUser(
  id: '1',
  email: 'test@example.com',
  name: 'Test',
  role: role,
);

void main() {
  test('business destinations follow the mockup order and root', () {
    expect(BusinessDestination.values.map((d) => d.label), [
      'Paketler', 'Siparişler', 'QR okut', 'Özet',
    ]);
    expect(BusinessDestination.packages.path, Routes.business);
    final paths = [
      ...BusinessDestination.values.map((d) => d.path),
      businessSuspendedPath,
      businessPackageCreatePath,
    ];
    expect(paths.toSet(), hasLength(6));
    for (final path in paths) {
      expect(authRedirect(AsyncData(user(UserRole.BUSINESS)), path), isNull);
      expect(authRedirect(AsyncData(user(UserRole.CUSTOMER)), path), Routes.home);
      expect(authRedirect(AsyncData(user(UserRole.ADMIN)), path), Routes.home);
      expect(authRedirect(const AsyncData(null), path), Routes.login);
    }
  });
}
