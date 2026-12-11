import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/network/api_error.dart';
import '../../../../../core/router/app_router.dart';
import '../../../../../core/ui/skeleton.dart';
import '../providers/nearby_provider.dart';
import 'discover_home_sections.dart';
import 'filter_sheet.dart';
import 'package_card.dart';

class PackageListView extends ConsumerStatefulWidget {
  const PackageListView({super.key, this.clock = DateTime.now});

  /// Testte sabit saat verilebilir.
  final DateTime Function() clock;

  @override
  ConsumerState<PackageListView> createState() => _PackageListViewState();
}

class _PackageListViewState extends ConsumerState<PackageListView> {
  final _scroll = ScrollController();

  /// "N dk kaldı" ve "kapanmak üzere" ekran açıkken de güncel kalsın.
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
    _scroll.addListener(() {
      // Sona 600 px kala bir sonraki sayfayı iste; kullanıcı spinner görmeden veri gelsin.
      if (_scroll.position.extentAfter < 600) ref.read(nearbyProvider.notifier).loadMore();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(nearbyProvider);
    final data = async.valueOrNull;
    final now = widget.clock();

    // Yükleme, hata ve boş sonuçta da mahalle seçimi (selamlamadaki mahalle düğmesi) ve
    // filtreler erişilebilir kalır; kullanıcı başka mahalleye geçerek sonucu değiştirebilir.
    Widget withHeader(Widget body) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [DiscoverGreeting(now: now), Expanded(child: body)],
        );

    if (data == null) {
      return withHeader(async.hasError
          ? _Message(
              icon: Icons.cloud_off,
              text: (async.error is ApiError)
                  ? (async.error! as ApiError).userMessage
                  : 'Paketler yüklenemedi.',
              actionLabel: 'Tekrar dene',
              action: () => ref.invalidate(nearbyProvider),
            )
          : const SkeletonList());
    }

    if (data.items.isEmpty) {
      return withHeader(_Message(
        icon: Icons.search_off,
        text: 'Yakınında şu an paket yok.\nMahalleyi değiştirmeyi, mesafeyi artırmayı ya da filtreleri temizlemeyi dene.',
        actionLabel: 'Filtreler',
        actionKey: const Key('empty_filters'),
        action: () => FilterSheet.show(context),
      ));
    }

    final urgent = closingSoon(data.items, now);
    final urgentIds = {for (final p in urgent) p.id};
    final rest = data.items.where((p) => !urgentIds.contains(p.id)).toList();
    // Askı havuzu işletme başına: aynı işletmenin birden çok paketi tek sayılır.
    final pools = <String, int>{};
    for (final p in data.items) {
      if (p.suspendedAvailable > (pools[p.businessId] ?? 0)) pools[p.businessId] = p.suspendedAvailable;
    }
    final suspended = pools.values.fold(0, (a, b) => a + b);
    void open(String id) => context.push(Routes.packageDetail(id));

    return RefreshIndicator(
      onRefresh: () => ref.refresh(nearbyProvider.future),
      child: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            sliver: SliverList.list(children: [
              DiscoverGreeting(now: now),
              if (suspended > 0) SuspendedStrip(count: suspended),
              const CategoryStrip(),
              if (urgent.isNotEmpty)
                const SectionTitle('Kapanmak üzere', subtitle: 'Teslim saati bitmeden yetiş'),
            ]),
          ),
          if (urgent.isNotEmpty)
            SliverToBoxAdapter(
              child: SizedBox(
                height: 228,
                child: ListView.separated(
                  key: const Key('closing_soon'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: urgent.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, i) => PackageCardCompact(
                    key: ValueKey('urgent_${urgent[i].id}'),
                    package: urgent[i],
                    now: now,
                    onTap: () => open(urgent[i].id),
                  ),
                ),
              ),
            ),
          if (rest.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(
                child: SectionTitle('Bu akşam yakınında',
                    subtitle: '${rest.length} paket · fiyatlar işletmenin normal fiyatından indirimli'),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverList.builder(
              itemCount: rest.length + 1,
              itemBuilder: (_, i) {
                if (i < rest.length) {
                  final p = rest[i];
                  return PackageCard(key: ValueKey(p.id), package: p, now: now, onTap: () => open(p.id));
                }
                if (data.isLoadingMore) {
                  return const Padding(
                      padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
                }
                if (data.loadMoreError != null) {
                  return TextButton.icon(
                    onPressed: () => ref.read(nearbyProvider.notifier).loadMore(),
                    icon: const Icon(Icons.refresh),
                    label: Text('${data.loadMoreError!.userMessage} Tekrar dene'),
                  );
                }
                return const SizedBox(height: 16);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action, this.actionLabel = '', this.actionKey});
  final IconData icon;
  final String text;
  final VoidCallback? action;
  final String actionLabel;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 48),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
            if (action != null) ...[
              const SizedBox(height: 12),
              OutlinedButton(key: actionKey, onPressed: action, child: Text(actionLabel)),
            ],
          ]),
        ),
      );
}
