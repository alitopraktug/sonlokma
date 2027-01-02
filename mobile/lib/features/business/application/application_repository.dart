import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import 'application_models.dart';

enum Submission { accepted, existing }

class ApplicationRepository {
  const ApplicationRepository(this.api);
  final ApiClient api;

  Future<ApplicationStatus> status({String? ownerId}) async {
    final profile = await api.get<Map<String, dynamic>>('/users/me');
    if (ownerId != null && profile['id'] != ownerId) {
      throw const FormatException('Business account changed');
    }
    return profileStatus(profile);
  }

  Future<List<ApplicationArea>> areas() async {
    final rows = await api.get<List<dynamic>>('/neighborhoods');
    return rows
        .cast<Map<String, dynamic>>()
        .map(ApplicationArea.fromJson)
        .toList();
  }

  Future<Submission> apply(BusinessApplication input) async {
    try {
      await api.post<void>('/business/apply', data: input.toJson());
      return Submission.accepted;
    } on ApiError catch (error) {
      // #100 maps this route's only 409 to BUSINESS_APPLICATION_EXISTS.
      // Core currently maps unrecognized wire codes to unknown.
      if (error.statusCode == 409) return Submission.existing;
      rethrow;
    }
  }
}

final applicationRepositoryProvider = Provider<ApplicationRepository>(
  (ref) => ApplicationRepository(ref.watch(apiClientProvider)),
);

final applicationAreasProvider =
    FutureProvider.autoDispose<List<ApplicationArea>>(
      (ref) => ref.watch(applicationRepositoryProvider).areas(),
    );
