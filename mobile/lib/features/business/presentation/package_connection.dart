import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../navigation/business_destination.dart';
import 'managed_package.dart';
import 'package_detail_screen.dart';
import 'widgets/business_package_list.dart';
import 'widgets/business_section.dart';

const _path = '/business/packages';

typedef PackagePage = ({
  List<BusinessPackageListItem> items,
  List<ManagedPackage> details,
  String? next,
});

BusinessPackageListItem readPackage(Map<String, dynamic> row) {
  final photo = Uri.tryParse(row['photoUrl'] as String? ?? '');
  return (
    title: row['title'] as String,
    price: row['price'] as int,
    available: row['available'] as int,
    pickupStart: DateTime.parse(row['pickupStart'] as String).toLocal(),
    pickupEnd: DateTime.parse(row['pickupEnd'] as String).toLocal(),
    status: BusinessPackageStatus.values.firstWhere(
      (s) => s.code == row['status'],
    ),
    photoUrl: photo?.scheme == 'https' ? photo : null,
  );
}

final _pages = FutureProvider.autoDispose.family<PackagePage, String?>((
  ref,
  cursor,
) async {
  final owner = ref.watch(authControllerProvider).valueOrNull;
  if (owner == null) throw StateError('Session required');
  final page = await ref
      .watch(apiClientProvider)
      .get<Map<String, dynamic>>(
        _path,
        query: {if (cursor != null) 'cursor': cursor},
      );
  return (
    items: (page['items'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(readPackage)
        .toList(),
    details: (page['items'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(ManagedPackage.new)
        .toList(),
    next: page['nextCursor'] as String?,
  );
});

class OwnerPackages extends ConsumerStatefulWidget {
  const OwnerPackages({super.key});

  @override
  ConsumerState<OwnerPackages> createState() => _OwnerPackagesState();
}

class _OwnerPackagesState extends ConsumerState<OwnerPackages> {
  String? cursor;

  @override
  Widget build(BuildContext context) {
    final page = ref.watch(_pages(cursor));
    final next = page.asData?.value.next;
    void reload() {
      setState(() => cursor = null);
      ref.invalidate(_pages);
    }

    return Column(
      children: [
        BusinessPackageList(
          packages: page.whenData((value) => value.items),
          onRetry: reload,
          onOpen: (index) async {
            final details = page.asData?.value.details;
            if (details == null) return;
            final changed = await Navigator.of(context).push<bool>(
              MaterialPageRoute(
                builder: (_) => PackageDetailScreen(package: details[index]),
              ),
            );
            if (mounted && changed == true) reload();
          },
        ),
        if (next != null && next != cursor)
          BusinessAction(
            label: 'Sonraki sayfa',
            secondary: true,
            onPressed: () => setState(() => cursor = next),
          ),
        if (!page.isLoading && !page.hasError)
          BusinessAction(
            label: cursor == null ? 'Listeyi yenile' : 'İlk sayfaya dön',
            secondary: true,
            onPressed: reload,
          ),
      ],
    );
  }
}

class PublishPackage extends ConsumerStatefulWidget {
  const PublishPackage({super.key, required this.payload});
  final Map<String, dynamic> payload;

  @override
  ConsumerState<PublishPackage> createState() => _PublishPackageState();
}

class _PublishPackageState extends ConsumerState<PublishPackage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  bool busy = false;
  bool uncertain = false;
  String? message;

  Future<void> publish() async {
    if (busy || uncertain) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final result = await ref
          .read(apiClientProvider)
          .post<Map<String, dynamic>>(_path, data: widget.payload);
      if (result['id'] is! String) throw const FormatException();
      if (!mounted) return;
      ref.invalidate(_pages);
      context.go(BusinessDestination.packages.path);
      return;
    } catch (error) {
      if (!mounted) return;
      if (error is ApiError &&
          [400, 401, 403, 422].contains(error.statusCode)) {
        message = error.userMessage;
      } else {
        uncertain = true;
        ref.invalidate(_pages);
        message = 'Sonuç doğrulanamadı. Tekrar oluşturmadan önce paket listesini kontrol et.';
      }
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return PopScope(
      canPop: !busy && !uncertain,
      child: Column(
        children: [
          if (message != null) Text(message!, semanticsLabel: message),
          if (uncertain)
            BusinessAction(
              label: 'Paket listesini kontrol et',
              onPressed: () => context.go(BusinessDestination.packages.path),
            )
          else ...[
            BusinessAction(
              label: busy ? 'Yayınlanıyor…' : 'Paketi yayınla',
              onPressed: busy ? null : publish,
            ),
            BusinessAction(
              label: 'Düzenle',
              secondary: true,
              onPressed: busy ? null : () => Navigator.of(context).pop(),
            ),
          ],
        ],
      ),
    );
  }
}
