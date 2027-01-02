import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/api_client.dart';
import 'package:sonlokma/features/business/reads/read_models.dart';
import 'package:sonlokma/features/business/reads/read_repository.dart';

class _Api extends Mock implements ApiClient {}

void main() {
  test('closed day switches at Istanbul midnight, including leap and year boundaries', () {
    String key(String utc) => calendarKey(lastClosedDay(DateTime.parse(utc)));
    expect(key('2026-12-31T20:59:59.999Z'), '2026-12-30');
    expect(key('2026-12-31T21:00:00Z'), '2026-12-31');
    expect(key('2027-01-01T21:00:00Z'), '2027-01-01');
    expect(key('2028-02-29T21:00:00Z'), '2028-02-29');
  });

  test('daily summary refuses a stale date or a negative count', () async {
    final api = _Api();
    final repo = BusinessReads(api);
    final data = {
      'date': '2026-12-14',
      'sold': 2,
      'delivered': 1,
      'claimed': 1,
      'carriedForward': 3,
    };
    when(
      () => api.get<BusinessJson>(
        '/business/daily-summary',
        query: {'date': '2026-12-15'},
      ),
    ).thenAnswer((_) async => data);
    await expectLater(repo.summary('2026-12-15'), throwsFormatException);
    expect(
      () => DaySnapshot.fromJson({...data, 'sold': -1}),
      throwsFormatException,
    );
  });

  test('pool separates redeemed rights and available units', () async {
    final api = _Api();
    when(() => api.get<BusinessJson>('/business/suspended'))
        .thenAnswer((_) async => {'total': 5, 'available': 2, 'claimed': 3});
    final snapshot = await BusinessReads(api).pool();
    expect(snapshot.available, 2);
    expect(snapshot.claimed, 3);
    expect(
      () => PoolSnapshot.fromJson({'total': 1, 'available': 1, 'claimed': 1}),
      throwsFormatException,
    );
  });

  test(
    'cursor is passed without owner identity and unpaid rows are rejected',
    () async {
      final api = _Api();
      final row = {
        'id': 'order',
        'packageId': 'package',
        'quantity': 1,
        'pickupEnd': '2026-12-17T18:00:00Z',
        'type': 'CLAIM',
        'status': 'PAID',
      };
      when(
        () => api.get<BusinessJson>(
          '/business/orders',
          query: {'cursor': 'after'},
        ),
      ).thenAnswer(
        (_) async => {
          'items': [row],
          'nextCursor': null,
        },
      );
      final page = await BusinessReads(api).orders('after');
      expect(page.items.single.claimed, isTrue);
      expect(
        () => PickupOrder.fromJson({...row, 'status': 'PICKED_UP'}),
        throwsFormatException,
      );
      expect(
        () => PickupOrder.fromJson({...row, 'type': 'DONATION'}),
        throwsFormatException,
      );
      expect(
        () => PickupOrder.fromJson({...row, 'status': 'PENDING_PAYMENT'}),
        throwsFormatException,
      );
    },
  );
}
