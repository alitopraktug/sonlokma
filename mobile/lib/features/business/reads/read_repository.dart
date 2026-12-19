import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/network/api_client.dart';
import 'read_models.dart';

// Draft #110. Only the server selects the authenticated owner's business.
class BusinessReads {
  const BusinessReads(this.api);
  final ApiClient api;

  Future<PickupPage> orders(String? cursor) async {
    final page = await api.get<BusinessJson>(
      '/business/orders',
      query: {if (cursor != null) 'cursor': cursor},
    );
    return (
      items: (page['items'] as List<dynamic>)
          .cast<BusinessJson>()
          .map(PickupOrder.fromJson)
          .toList(),
      next: page['nextCursor'] as String?,
    );
  }

  Future<PoolSnapshot> pool() async =>
      PoolSnapshot.fromJson(await api.get<BusinessJson>('/business/suspended'));

  Future<DaySnapshot> summary(String date) async {
    final result = DaySnapshot.fromJson(
      await api.get<BusinessJson>(
        '/business/daily-summary',
        query: {'date': date},
      ),
    );
    if (result.date != date) throw const FormatException('date');
    return result;
  }
}

final businessReadsProvider = Provider.autoDispose<BusinessReads>((ref) {
  final owner = ref.watch(authControllerProvider).valueOrNull;
  if (owner == null) throw StateError('No session');
  return BusinessReads(ref.watch(apiClientProvider));
});

final businessOrdersProvider = FutureProvider.autoDispose
    .family<PickupPage, String?>(
      (ref, cursor) => ref.watch(businessReadsProvider).orders(cursor),
    );

final businessPoolProvider = FutureProvider.autoDispose<PoolSnapshot>(
  (ref) => ref.watch(businessReadsProvider).pool(),
);

final businessDayProvider = FutureProvider.autoDispose
    .family<DaySnapshot, String>(
      (ref, date) => ref.watch(businessReadsProvider).summary(date),
    );
