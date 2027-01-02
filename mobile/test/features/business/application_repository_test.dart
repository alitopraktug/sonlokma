import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/api_client.dart';
import 'package:sonlokma/core/network/api_error.dart';
import 'package:sonlokma/features/business/application/application_models.dart';
import 'package:sonlokma/features/business/application/application_repository.dart';
import 'package:sonlokma/features/business/package_form/domain/package_options.dart';

class _Api extends Mock implements ApiClient {}

void main() {
  const profile = {'role': 'BUSINESS', 'phoneVerified': true};
  const area = ApplicationArea(
    '00000000-0000-4000-8000-000000000001',
    'Test',
    'İlçe',
    'Şehir',
  );
  const draft = BusinessApplication(
    name: ' Market ',
    address: ' Sokak ',
    category: PackageCategory.market,
    area: area,
    latitude: 37,
    longitude: 35,
  );

  test('email profile status belongs to the current business', () async {
    final api = _Api();
    final repository = ApplicationRepository(api);
    when(() => api.get<Map<String, dynamic>>('/users/me')).thenAnswer(
      (_) async => {
        'id': 'second',
        'role': 'BUSINESS',
        'loginEmail': 'shop@example.test',
        'businessStatus': 'APPROVED',
      },
    );
    await expectLater(repository.status(ownerId: 'first'), throwsFormatException);
    expect(await repository.status(ownerId: 'second'), ApplicationStatus.approved);
  });

  test('absence of a profile status is distinct from explicit null', () {
    expect(() => profileStatus(profile), throwsFormatException);
    expect(
      () => profileStatus({...profile, 'businessStatus': 'UNKNOWN'}),
      throwsFormatException,
    );
    expect(
      () => profileStatus({
        ...profile,
        'role': 'CUSTOMER',
        'businessStatus': 'APPROVED',
      }),
      throwsFormatException,
    );
    expect(
      profileStatus({...profile, 'businessStatus': null}),
      ApplicationStatus.fresh,
    );
    expect(
      profileStatus({...profile, 'businessStatus': 'REJECTED'}),
      ApplicationStatus.rejected,
    );
  });

  test('business identity accepts verified login email, not contact fields', () {
    const business = {
      'role': 'BUSINESS',
      'businessStatus': 'APPROVED',
      'phoneVerified': false,
      'phone': null,
    };
    expect(
      profileStatus({...business, 'loginEmail': 'business@example.test'}),
      ApplicationStatus.approved,
    );
    expect(
      () => profileStatus({
        ...business,
        'email': 'profile@example.test',
        'loginEmail': ' ',
        'contactPhone': '+905000000000',
      }),
      throwsFormatException,
    );
    expect(
      () => profileStatus({
        ...business,
        'role': 'CUSTOMER',
        'loginEmail': 'customer@example.test',
      }),
      throwsFormatException,
    );
    expect(
      profileStatus({...business, 'phoneVerified': true}),
      ApplicationStatus.approved,
    );
  });

  test('coordinates accept decimal comma but reject nonfinite and out of bounds values', () {
    expect(coordinate('37,50', 90), 37.5);
    for (final text in ['', '-90.1', '91', 'NaN', 'Infinity']) {
      expect(coordinate(text, 90), isNull);
    }
    expect(coordinate('-180', 180), -180);
  });

  test('reads the actual profile and neighborhood list; does not substitute centroid', () async {
    final api = _Api();
    final repository = ApplicationRepository(api);
    when(() => api.get<Map<String, dynamic>>('/users/me'))
        .thenAnswer((_) async => {...profile, 'businessStatus': 'PENDING'});
    when(() => api.get<List<dynamic>>('/neighborhoods')).thenAnswer(
      (_) async => [
        {
          'name': area.name,
          'district': area.district,
          'city': area.city,
          'id': area.id,
          'center': {'lat': 39, 'lng': 32},
        },
      ],
    );
    expect(await repository.status(), ApplicationStatus.pending);
    expect((await repository.areas()).single.id, area.id);
    expect(draft.toJson(), {
      'name': 'Market',
      'address': 'Sokak',
      'category': 'MARKET',
      'neighborhoodId': area.id,
      'lat': 37,
      'lng': 35,
    });
  });

  test(
    'empty accepted response, conflict and forbidden responses are distinct',
    () async {
      final api = _Api();
      final repository = ApplicationRepository(api);
      Future<void> send() =>
          api.post<void>('/business/apply', data: draft.toJson());
      when(send).thenAnswer((_) async {});
      expect(await repository.apply(draft), Submission.accepted);
      when(
        send,
      ).thenThrow(const ApiError(code: ApiErrorCode.unknown, statusCode: 409));
      expect(await repository.apply(draft), Submission.existing);
      when(send).thenThrow(
        const ApiError(code: ApiErrorCode.forbidden, statusCode: 403),
      );
      await expectLater(repository.apply(draft), throwsA(isA<ApiError>()));
    },
  );
}
