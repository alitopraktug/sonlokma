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
  bool incomplete,
});

BusinessPackageListItem readPackage(ManagedPackage row) {
  final photo = Uri.tryParse(row.photo ?? '');
  return (
    title: row.title,
    price: row.price,
    available: row.available,
    pickupStart: row.start.toLocal(),
    pickupEnd: row.end.toLocal(),
    status: BusinessPackageStatus.values.firstWhere(
      (s) => s.code == row.status,
    ),
    photoUrl: photo?.scheme == 'https' ? photo : null,
  );
}

PackagePage parsePackagePage(Map<String, dynamic> page) {
  final rows = page['items'];
  if (rows is! List ||
      (page['nextCursor'] != null && page['nextCursor'] is! String)) {
    throw const FormatException();
  }
  final details = <ManagedPackage>[];
  for (final row in rows) {
    if (row is! Map<String, dynamic>) continue;
    try {
      details.add(ManagedPackage(row));
    } on FormatException {
      // Never edit incomplete rows or silently strip unknown allergens.
      continue;
    }
  }
  return (
    items: details.map(readPackage).toList(),
    details: details,
    incomplete: details.length != rows.length,
    next: page['nextCursor'] as String?,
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
  return parsePackagePage(page);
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
        if (page.asData?.value.incomplete == true)
          const Text(
            'Bazı paketler eksik veya uyumsuz veri nedeniyle gösterilemiyor.',
          ),
        BusinessPackageList(
          packages: page.whenData((value) => value.items),
          onRetry: reload,
          onOpen: (index) async {
            final details = page.asData?.value.details;
            if (details == null || index < 0 || index >= details.length) return;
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
        message =
            'Sonuç doğrulanamadı. Tekrar oluşturmadan önce paket listesini kontrol et.';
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
