import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import 'business_section.dart';

enum BusinessPackageStatus {
  active('ACTIVE', 'Yayında'),
  soldOut('SOLD_OUT', 'Tükendi'),
  expired('EXPIRED', 'Süresi doldu');

  const BusinessPackageStatus(this.code, this.label);

  final String code;
  final String label;
}

typedef BusinessPackageListItem = ({
  String title,
  Uri? photoUrl,
  int price,
  int available,
  DateTime pickupStart,
  DateTime pickupEnd,
  BusinessPackageStatus status,
});

class BusinessPackageList extends StatelessWidget {
  const BusinessPackageList({
    super.key,
    this.packages,
    this.onRetry,
    this.onOpen,
  });

  final AsyncValue<List<BusinessPackageListItem>>? packages;
  final VoidCallback? onRetry;
  final ValueChanged<int>? onOpen;

  @override
  Widget build(BuildContext context) {
    final result = packages;
    if (result == null) {
      return const BusinessNotice(
        title: 'Paket bilgileri henüz kullanılabilir değil',
        message:
            'Paket listesi backend entegrasyonu tamamlandığında gösterilecek.',
      );
    }
    return result.when(
      loading: () => const Center(
        child: CircularProgressIndicator(semanticsLabel: 'Paketler yükleniyor'),
      ),
      error: (_, __) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const BusinessNotice(
            title: 'Paketler yüklenemedi',
            message: 'Paket listesini yeniden yükleyebilirsin.',
          ),
          const SizedBox(height: AppSizes.space1),
          BusinessAction(label: 'Tekrar dene', onPressed: onRetry),
        ],
      ),
      data: (items) => items.isEmpty
          ? const BusinessNotice(
              title: 'Henüz paketin yok',
              message: 'İlk paketini oluşturmak için aşağıdaki düğmeyi kullan.',
            )
          : Column(
              children: [
                for (final (index, item) in items.indexed)
                  Card(
                    child: ListTile(
                      onTap: onOpen == null ? null : () => onOpen!(index),
                      leading: SizedBox(
                        width: AppSizes.space4,
                        height: AppSizes.space4,
                        child: item.photoUrl == null
                            ? const Icon(Icons.inventory_2_outlined)
                            : Image.network(
                                item.photoUrl.toString(),
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    const Icon(Icons.inventory_2_outlined),
                              ),
                      ),
                      title: Text(item.title),
                      subtitle: Text(
                        '${Fmt.kurus(item.price)} · ${item.available} kaldı\n'
                        '${Fmt.timeRange(item.pickupStart, item.pickupEnd)} · ${item.status.label}',
                      ),
                      isThreeLine: true,
                    ),
                  ),
              ],
            ),
    );
  }
}
